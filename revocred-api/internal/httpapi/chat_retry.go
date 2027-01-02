package httpapi

import (
	"context"
	"net/http"
	"strings"
	"sync"
	"time"

	"github.com/revocred/revocred-api/internal/domain"
)

const (
	// chatRetryWait is how long a retry waits for the first attempt, which may
	// still be running after the member's connection dropped.
	chatRetryWait = 25 * time.Second
	// chatRetryWindow is how old a saved answer may be to count as the answer
	// to the message being sent again.
	chatRetryWindow = 15 * time.Minute
)

// chatFlights knows the question each member is waiting on.
type chatFlights struct {
	mu     sync.Mutex
	byUser map[string]*chatFlight
}

type chatFlight struct {
	content string
	done    chan struct{}
}

func (f *chatFlights) begin(userID, content string) (finish func()) {
	flight := &chatFlight{content: content, done: make(chan struct{})}
	f.mu.Lock()
	if f.byUser == nil {
		f.byUser = map[string]*chatFlight{}
	}
	f.byUser[userID] = flight
	f.mu.Unlock()
	return func() {
		close(flight.done)
		f.mu.Lock()
		if f.byUser[userID] == flight {
			delete(f.byUser, userID)
		}
		f.mu.Unlock()
	}
}

func (f *chatFlights) wait(ctx context.Context, userID, content string) {
	f.mu.Lock()
	flight := f.byUser[userID]
	f.mu.Unlock()
	if flight == nil || flight.content != content {
		return
	}
	timer := time.NewTimer(chatRetryWait)
	defer timer.Stop()
	select {
	case <-flight.done:
	case <-timer.C:
	case <-ctx.Done():
	}
}

// answeredBefore finds the saved answer to a message the member sends again
// because the connection broke. lastSeen is the newest message their app has;
// an answer they already saw is not returned, so asking the same question
// twice on purpose still gets a new answer.
func (a *API) answeredBefore(ctx context.Context, userID, content, lastSeen string) ([]domain.ChatMessage, error) {
	a.flights.wait(ctx, userID, content)
	recent, err := a.repository.ListMessages(ctx, userID, 2)
	if err != nil || len(recent) != 2 {
		return nil, err
	}
	question, answer := recent[0], recent[1]
	if question.Role != "user" || question.Content != content || answer.Role != "assistant" || answer.ID == lastSeen ||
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
