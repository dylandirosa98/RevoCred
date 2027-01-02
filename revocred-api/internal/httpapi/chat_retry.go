package httpapi

import (
	"context"
	"net/http"
	"slices"
	"strings"
	"sync"
	"time"

	"github.com/revocred/revocred-api/internal/domain"
)

const (
	// chatRetryWait is how long a retry waits for the first attempt, which may
	// still be running after the member's connection dropped. It stays below
	// chatRequestTimeout, so the member still gets a proper answer.
	chatRetryWait = 40 * time.Second
	// chatRetryWindow is how old a saved answer may be to count as the answer
	// to the message being sent again.
	chatRetryWindow = 15 * time.Minute
)

// chatFlights knows the questions each member is waiting on, oldest first.
// There is more than one when a connection broke and the member went on.
type chatFlights struct {
	mu     sync.Mutex
	byUser map[string][]*chatFlight
}

type chatFlight struct {
	userID  string
	content string
	stop    context.CancelFunc
	done    chan struct{}
}

func (f *chatFlights) begin(userID, content string, stop context.CancelFunc) *chatFlight {
	flight := &chatFlight{userID: userID, content: content, stop: stop, done: make(chan struct{})}
	f.mu.Lock()
	defer f.mu.Unlock()
	if f.byUser == nil {
		f.byUser = map[string][]*chatFlight{}
	}
	f.byUser[userID] = append(f.byUser[userID], flight)
	return flight
}

func (f *chatFlights) finish(flight *chatFlight) {
	f.mu.Lock()
	running := slices.DeleteFunc(slices.Clone(f.byUser[flight.userID]), func(other *chatFlight) bool { return other == flight })
	if len(running) == 0 {
		delete(f.byUser, flight.userID)
	} else {
		f.byUser[flight.userID] = running
	}
	f.mu.Unlock()
	close(flight.done)
}

// stop ends every answer the member is waiting on, and returns once nothing
// more will be saved for them.
func (f *chatFlights) stop(ctx context.Context, userID string) {
	f.mu.Lock()
	running := slices.Clone(f.byUser[userID])
	// All under the lock: finish needs it too, so a retry never sees the first
	// attempt end before it has been stopped itself.
	for _, flight := range running {
		flight.stop()
	}
	f.mu.Unlock()
	timer := time.NewTimer(5 * time.Second)
	defer timer.Stop()
	for _, flight := range running {
		select {
		case <-flight.done:
		case <-timer.C:
			return
		case <-ctx.Done():
			return
		}
	}
}

// stopMessage is the Stop button. Closing the connection is not enough: that
// also happens when a phone is locked, and then the answer should be kept.
func (a *API) stopMessage(w http.ResponseWriter, r *http.Request) {
	a.flights.stop(r.Context(), authenticatedUser(r.Context()).ID)
	w.WriteHeader(http.StatusNoContent)
}

// wait returns once an earlier attempt at the same question is done. An
// attempt that takes too long is an error, never a second paid answer.
func (f *chatFlights) wait(ctx context.Context, mine *chatFlight) error {
	f.mu.Lock()
	var first *chatFlight
	for _, flight := range f.byUser[mine.userID] {
		if flight == mine {
			break
		}
		if flight.content == mine.content {
			first = flight
		}
	}
	f.mu.Unlock()
	if first == nil {
		return nil
	}
	timer := time.NewTimer(chatRetryWait)
	defer timer.Stop()
	select {
	case <-first.done:
	case <-timer.C:
		return context.DeadlineExceeded
	case <-ctx.Done():
	}
	// Stop ends the attempt being waited for and this one together.
	return ctx.Err()
}

// answeredBefore finds the saved answer to a message the member sends again
// because the connection broke. lastSeen is the newest message their app has;
// an answer they already saw is not returned, so asking the same question
// twice on purpose still gets a new answer.
func (a *API) answeredBefore(ctx context.Context, flight *chatFlight, lastSeen string) ([]domain.ChatMessage, error) {
	if err := a.flights.wait(ctx, flight); err != nil {
		return nil, err
	}
	recent, err := a.repository.ListMessages(ctx, flight.userID, 2)
	if err != nil || len(recent) != 2 {
		return nil, err
	}
	question, answer := recent[0], recent[1]
	if question.Role != "user" || question.Content != flight.content || answer.Role != "assistant" || answer.ID == lastSeen ||
		time.Since(answer.CreatedAt) > chatRetryWindow {
		return nil, nil
	}
	return recent, nil
}

func writeChatMessages(w http.ResponseWriter, r *http.Request, messages []domain.ChatMessage) {
	if !strings.Contains(r.Header.Get("Accept"), "text/event-stream") {
		writeData(w, http.StatusCreated, messages)
		return
	}
	stream := newChatStream(w)
	defer stream.close()
	stream.send("done", map[string]any{"data": messages})
}
