package httpapi

import (
	"context"
	"encoding/json"
	"io"
	"log/slog"
	"net/http"
	"net/http/httptest"
	"strconv"
	"strings"
	"sync"
	"testing"
	"time"

	"github.com/revocred/revocred-api/internal/auth"
	"github.com/revocred/revocred-api/internal/chat"
	"github.com/revocred/revocred-api/internal/domain"
	"github.com/revocred/revocred-api/internal/store"
)

// savingRepository keeps what was saved, as the database does.
type savingRepository struct {
	*fakeRepository
	mu       sync.Mutex
	messages []domain.ChatMessage
}

func (r *savingRepository) ListMessages(_ context.Context, _ string, limit int) ([]domain.ChatMessage, error) {
	r.mu.Lock()
	defer r.mu.Unlock()
	return append([]domain.ChatMessage{}, r.messages[max(0, len(r.messages)-limit):]...), nil
}

func (r *savingRepository) AppendChatExchange(_ context.Context, _ string, prompt, reply string, blocks json.RawMessage, mode string) ([]domain.ChatMessage, error) {
	r.mu.Lock()
	defer r.mu.Unlock()
	n := strconv.Itoa(len(r.messages))
	exchange := []domain.ChatMessage{
		{ID: "q" + n, Role: "user", Content: prompt, CreatedAt: time.Now()},
		{ID: "a" + n, Role: "assistant", Content: reply, Blocks: blocks, Mode: mode, CreatedAt: time.Now()},
	}
	r.messages = append(r.messages, exchange...)
	return exchange, nil
}

func (r *savingRepository) ReserveAIUse(ctx context.Context, userID string, free, paid int) (store.AIUse, error) {
	r.mu.Lock()
	defer r.mu.Unlock()
	return r.fakeRepository.ReserveAIUse(ctx, userID, free, paid)
}

func (r *savingRepository) ReleaseAIUse(ctx context.Context, userID, useID string) error {
	r.mu.Lock()
	defer r.mu.Unlock()
	return r.fakeRepository.ReleaseAIUse(ctx, userID, useID)
}

func (r *savingRepository) saved() int {
	r.mu.Lock()
	defer r.mu.Unlock()
	return len(r.messages)
}

// startedSpy says when the AI has been asked. It may be asked twice at once.
type startedSpy struct {
	*progressSpy
	started chan struct{}
	mu      sync.Mutex
	asked   int
}

func (p *startedSpy) Reply(ctx context.Context, prompt string, grounded chat.Context) (chat.Reply, error) {
	p.mu.Lock()
	p.asked++
	p.mu.Unlock()
	p.started <- struct{}{}
	own := progressSpy{consentSpy: consentSpy{version: p.version}, block: p.block}
	return own.Reply(ctx, prompt, grounded)
}

func TestSendingAgainAfterALostConnectionReturnsTheSavedAnswer(t *testing.T) {
	provider := &startedSpy{
		progressSpy: &progressSpy{consentSpy: consentSpy{version: strings.Repeat("a", 64)}, block: make(chan struct{})},
		started:     make(chan struct{}, 10),
	}
	free := 60
	repo := &savingRepository{fakeRepository: &fakeRepository{chatConsent: provider.version}}
	handler := New(repo, &fakeAuthenticator{user: auth.User{ID: testUser}}, fakeRecommender{}, provider,
		slog.New(slog.NewTextHandler(io.Discard, nil)), nil, 30*time.Second, Options{ChatDailyAILimit: 60, ChatFreeDailyAILimit: &free})
	send := func(body string) *httptest.ResponseRecorder {
		response := httptest.NewRecorder()
		handler.ServeHTTP(response, chatRequest(http.MethodPost, "/v1/chat/messages", body))
		return response
	}

	// The first attempt is still running when the app sends it again.
	first := make(chan struct{})
	go func() { defer close(first); send(`{"content":"Explain"}`) }()
	<-provider.started
	again := make(chan *httptest.ResponseRecorder)
	go func() { again <- send(`{"content":"Explain","retry_after":""}`) }()
	time.Sleep(20 * time.Millisecond)
	close(provider.block)
	<-first
	response := <-again
	if response.Code != http.StatusCreated || !strings.Contains(response.Body.String(), `"id":"a0"`) || provider.asked != 1 || len(repo.messages) != 2 || repo.aiUsed != 1 {
		t.Fatalf("answered twice: %d %s calls=%d saved=%d used=%d", response.Code, response.Body, provider.asked, len(repo.messages), repo.aiUsed)
	}

	// A stream gets the same answer as its only event.
	streamed := httptest.NewRecorder()
	request := chatRequest(http.MethodPost, "/v1/chat/messages", `{"content":"Explain","retry_after":"older"}`)
	request.Header.Set("Accept", "text/event-stream")
	handler.ServeHTTP(streamed, request)
	if !strings.Contains(streamed.Body.String(), "event: done") || !strings.Contains(streamed.Body.String(), `"id":"a0"`) || len(repo.messages) != 2 {
		t.Fatalf("stream = %s", streamed.Body)
	}

	// The member has seen that answer, asks something else, or waited long:
	// each is a new question.
	for index, body := range []string{`{"content":"Explain","retry_after":"a0"}`, `{"content":"Something else","retry_after":""}`, `{"content":"Something else"}`} {
		send(body)
		if want := 2 * (index + 2); len(repo.messages) != want {
			t.Fatalf("%s: saved %d messages, want %d", body, len(repo.messages), want)
		}
	}
	repo.messages[len(repo.messages)-1].CreatedAt = time.Now().Add(-time.Hour)
	before := len(repo.messages)
	send(`{"content":"Something else","retry_after":""}`)
	if len(repo.messages) != before+2 {
		t.Fatal("an hour-old answer was returned as the answer to a new message")
	}
}

// Two questions can be running: the connection broke on the first and the
// member went on. Stop, Clear and turning AI off end all of them, including a
// "Try again" that is still waiting for the first attempt.
func TestStopClearAndTurningAIOffEndEveryRunningAnswer(t *testing.T) {
	for _, end := range []struct{ method, target string }{
		{http.MethodDelete, "/v1/chat/messages/pending"},
		{http.MethodDelete, "/v1/chat/messages"},
		{http.MethodDelete, "/v1/chat/consent"},
	} {
		for _, second := range []string{`{"content":"Explain","retry_after":"","keep_answer":true}`, `{"content":"Something else","keep_answer":true}`} {
			provider := &startedSpy{
				progressSpy: &progressSpy{consentSpy: consentSpy{version: strings.Repeat("a", 64)}, block: make(chan struct{})},
				started:     make(chan struct{}, 10),
			}
			repo := &savingRepository{fakeRepository: &fakeRepository{chatConsent: provider.version}}
			handler := chatFlowHandler(repo, provider, 60)
			var running sync.WaitGroup
			codes := make(chan int, 2)
			for _, body := range []string{`{"content":"Explain","keep_answer":true}`, second} {
				running.Add(1)
				go func() {
					defer running.Done()
					response := httptest.NewRecorder()
					handler.ServeHTTP(response, chatRequest(http.MethodPost, "/v1/chat/messages", body))
					codes <- response.Code
				}()
				select {
				case <-provider.started:
				case <-time.After(50 * time.Millisecond): // the retry waits
				}
			}
			response := httptest.NewRecorder()
			handler.ServeHTTP(response, chatRequest(end.method, end.target, ""))
			if response.Code != http.StatusNoContent {
				t.Fatalf("%s: %d %s", end.target, response.Code, response.Body)
			}
			if repo.saved() != 0 {
				t.Fatalf("%s: answered when it returned", end.target)
			}
			close(provider.block)
			running.Wait()
			for range 2 {
				if code := <-codes; code != http.StatusConflict {
					t.Errorf("%s with %s: status %d, want 409", end.target, second, code)
				}
			}
			want := 2
			if strings.Contains(second, "retry_after") {
				want = 1
			}
			if len(repo.messages) != 0 || provider.asked != want || repo.aiUsed != want {
				t.Errorf("%s with %s: saved=%d calls=%d used=%d, want 0, %d and %d", end.target, second, len(repo.messages), provider.asked, repo.aiUsed, want, want)
			}
		}
	}
}
