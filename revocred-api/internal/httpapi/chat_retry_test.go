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

// startedSpy says when the AI has been asked.
type startedSpy struct {
	*progressSpy
	started chan struct{}
}

func (p *startedSpy) Reply(ctx context.Context, prompt string, grounded chat.Context) (chat.Reply, error) {
	p.started <- struct{}{}
	return p.progressSpy.Reply(ctx, prompt, grounded)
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
	if response.Code != http.StatusCreated || !strings.Contains(response.Body.String(), `"id":"a0"`) || provider.calls != 1 || len(repo.messages) != 2 || repo.aiUsed != 1 {
		t.Fatalf("answered twice: %d %s calls=%d saved=%d used=%d", response.Code, response.Body, provider.calls, len(repo.messages), repo.aiUsed)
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
