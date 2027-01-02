package httpapi

import (
	"bufio"
	"context"
	"encoding/json"
	"errors"
	"io"
	"log/slog"
	"net/http"
	"net/http/httptest"
	"strings"
	"testing"
	"time"

	"github.com/revocred/revocred-api/internal/auth"
	"github.com/revocred/revocred-api/internal/chat"
	"github.com/revocred/revocred-api/internal/store"
)

const testUser = "11111111-1111-4111-8111-111111111111"

// progressSpy is an external provider that reports progress like the real one.
type progressSpy struct {
	consentSpy
	basic bool
	block chan struct{}
}

func (p *progressSpy) Reply(ctx context.Context, prompt string, grounded chat.Context) (chat.Reply, error) {
	p.calls++
	chat.ReportProgress(ctx, "searching", "Searching the web…")
	if p.block != nil {
		select {
		case <-p.block:
		case <-ctx.Done():
		}
	}
	return chat.Reply{Text: "External answer", Basic: p.basic}, nil
}

// chatFlowHandler gives free members and subscribers the same allowance;
// tests that compare the two use chatFlowHandlerWithFree.
func chatFlowHandler(repo store.Repository, provider chat.Provider, limit int) http.Handler {
	return chatFlowHandlerWithFree(repo, provider, limit, limit)
}

func chatFlowHandlerWithFree(repo store.Repository, provider chat.Provider, limit, free int) http.Handler {
	return New(repo, &fakeAuthenticator{user: auth.User{ID: testUser}}, fakeRecommender{}, provider,
		slog.New(slog.NewTextHandler(io.Discard, nil)), nil, 5*time.Second, Options{ChatDailyAILimit: limit, ChatFreeDailyAILimit: &free})
}

func chatRequest(method, path, body string) *http.Request {
	req := httptest.NewRequest(method, path, strings.NewReader(body))
	req.Header.Set("Authorization", "Bearer test-token")
	return req
}

func TestStoredConsentEnablesAIAndRecordsMode(t *testing.T) {
	provider := &progressSpy{consentSpy: consentSpy{version: strings.Repeat("a", 64)}}
	repo := &fakeRepository{}
	handler := chatFlowHandler(repo, provider, 60)

	send := func() map[string]any {
		response := httptest.NewRecorder()
		handler.ServeHTTP(response, chatRequest(http.MethodPost, "/v1/chat/messages", `{"content":"Explain my plan"}`))
		if response.Code != http.StatusCreated {
			t.Fatalf("status=%d body=%s", response.Code, response.Body)
		}
		var payload struct{ Data []map[string]any }
		_ = json.Unmarshal(response.Body.Bytes(), &payload)
		return payload.Data[1]
	}
	if reply := send(); reply["mode"] != "basic" || provider.calls != 0 {
		t.Fatalf("no stored consent must answer basically: %v calls=%d", reply, provider.calls)
	}

	// Grant, read back, then chat without a per-message version.
	response := httptest.NewRecorder()
	handler.ServeHTTP(response, chatRequest(http.MethodPut, "/v1/chat/consent", `{"version":"`+provider.version+`"}`))
	if response.Code != http.StatusOK || !strings.Contains(response.Body.String(), `"granted":true`) {
		t.Fatalf("grant failed: %d %s", response.Code, response.Body)
	}
	if reply := send(); reply["mode"] != "ai" || provider.calls != 1 {
		t.Fatalf("stored consent not used: %v calls=%d", reply, provider.calls)
	}

	// A provider-side fallback is still a basic answer.
	provider.basic = true
	if reply := send(); reply["mode"] != "basic" {
		t.Fatalf("fallback reply recorded as %v", reply["mode"])
	}
	provider.basic = false

	// A changed notice makes the stored permission stale: basic, not AI.
	provider.version = strings.Repeat("b", 64)
	calls := provider.calls
	if reply := send(); reply["mode"] != "basic" || provider.calls != calls {
		t.Fatal("stale stored consent reached the AI provider")
	}
	response = httptest.NewRecorder()
	handler.ServeHTTP(response, chatRequest(http.MethodGet, "/v1/chat/consent", ""))
	if !strings.Contains(response.Body.String(), `"granted":false`) {
		t.Fatalf("stale consent reported as granted: %s", response.Body)
	}

	// A mismatched grant is refused, and revoke clears the stored version.
	response = httptest.NewRecorder()
	handler.ServeHTTP(response, chatRequest(http.MethodPut, "/v1/chat/consent", `{"version":"`+strings.Repeat("a", 64)+`"}`))
	if response.Code != http.StatusConflict || !strings.Contains(response.Body.String(), "ai_consent_changed") {
		t.Fatalf("stale grant accepted: %d %s", response.Code, response.Body)
	}
	response = httptest.NewRecorder()
	handler.ServeHTTP(response, chatRequest(http.MethodDelete, "/v1/chat/consent", ""))
	if response.Code != http.StatusNoContent || repo.chatConsent != "" {
		t.Fatalf("revoke failed: %d consent=%q", response.Code, repo.chatConsent)
	}
}

func TestConsentUnavailableWithoutExternalAI(t *testing.T) {
	response := httptest.NewRecorder()
	chatFlowHandler(&fakeRepository{}, fakeChatProvider{}, 60).ServeHTTP(response,
		chatRequest(http.MethodPut, "/v1/chat/consent", `{"version":"`+strings.Repeat("a", 64)+`"}`))
	if response.Code != http.StatusServiceUnavailable {
		t.Fatalf("status=%d", response.Code)
	}
}

func TestDailyAILimit(t *testing.T) {
	provider := &progressSpy{consentSpy: consentSpy{version: strings.Repeat("a", 64)}}
	repo := &fakeRepository{chatConsent: provider.version, aiUsed: 3}
	handler := chatFlowHandler(repo, provider, 3)
	response := httptest.NewRecorder()
	handler.ServeHTTP(response, chatRequest(http.MethodPost, "/v1/chat/messages", `{"content":"Explain"}`))
	if response.Code != http.StatusTooManyRequests || !strings.Contains(response.Body.String(), "chat_daily_limit") || provider.calls != 0 {
		t.Fatalf("limit not enforced: %d %s", response.Code, response.Body)
	}
	// An app that asks for it gets a basic answer with the reason instead.
	response = httptest.NewRecorder()
	handler.ServeHTTP(response, chatRequest(http.MethodPost, "/v1/chat/messages", `{"content":"Explain","basic_at_limit":true}`))
	if response.Code != http.StatusCreated || !strings.Contains(response.Body.String(), chatLimitNote) || provider.calls != 0 || repo.aiUsed != 3 {
		t.Fatalf("no basic answer at the limit: %d %s", response.Code, response.Body)
	}
	// Basic answers are not capped.
	repo.chatConsent = ""
	response = httptest.NewRecorder()
	handler.ServeHTTP(response, chatRequest(http.MethodPost, "/v1/chat/messages", `{"content":"Explain"}`))
	if response.Code != http.StatusCreated {
		t.Fatalf("basic answer blocked by AI limit: %d", response.Code)
	}
}

func TestFreeMembersGetASmallerAllowanceThanSubscribers(t *testing.T) {
	provider := &progressSpy{consentSpy: consentSpy{version: strings.Repeat("a", 64)}}
	repo := &fakeRepository{chatConsent: provider.version, aiUsed: 3}
	handler := chatFlowHandlerWithFree(repo, provider, 60, 3)
	response := httptest.NewRecorder()
	handler.ServeHTTP(response, chatRequest(http.MethodPost, "/v1/chat/messages", `{"content":"Explain"}`))
	body := response.Body.String()
	if response.Code != http.StatusTooManyRequests || !strings.Contains(body, "free REVO AI answers") || !strings.Contains(body, `"plan":"free"`) || provider.calls != 0 {
		t.Fatalf("free allowance not enforced: %d %s", response.Code, body)
	}
	repo.subscriber = true
	response = httptest.NewRecorder()
	handler.ServeHTTP(response, chatRequest(http.MethodPost, "/v1/chat/messages", `{"content":"Explain"}`))
	if response.Code != http.StatusCreated || provider.calls != 1 || repo.aiUsed != 4 {
		t.Fatalf("subscriber blocked: %d calls=%d used=%d %s", response.Code, provider.calls, repo.aiUsed, response.Body)
	}
}

func TestBasicFallbackGivesTheAIUseBack(t *testing.T) {
	provider := &consentSpy{version: strings.Repeat("a", 64), basic: true}
	repo := &fakeRepository{chatConsent: provider.version}
	handler := chatFlowHandlerWithFree(repo, provider, 60, 3)
	response := httptest.NewRecorder()
	handler.ServeHTTP(response, chatRequest(http.MethodPost, "/v1/chat/messages", `{"content":"Explain"}`))
	if response.Code != http.StatusCreated || repo.aiUsed != 0 || len(repo.released) != 1 {
		t.Fatalf("fallback still counted: %d used=%d released=%v", response.Code, repo.aiUsed, repo.released)
	}
}

func TestFailedAIRequestsGiveTheUseBack(t *testing.T) {
	provider := &consentSpy{version: strings.Repeat("a", 64), fail: true}
	repo := &fakeRepository{chatConsent: provider.version}
	handler := chatFlowHandlerWithFree(repo, provider, 60, 3)
	for _, accept := range []string{"", "text/event-stream"} {
		request := chatRequest(http.MethodPost, "/v1/chat/messages", `{"content":"Explain"}`)
		if accept != "" {
			request.Header.Set("Accept", accept)
		}
		handler.ServeHTTP(httptest.NewRecorder(), request)
	}
	if provider.calls != 2 || repo.aiUsed != 0 || len(repo.released) != 2 {
		t.Fatalf("failed requests still counted: calls=%d used=%d released=%v", provider.calls, repo.aiUsed, repo.released)
	}
	// A saved AI answer keeps its use.
	provider.fail = false
	response := httptest.NewRecorder()
	handler.ServeHTTP(response, chatRequest(http.MethodPost, "/v1/chat/messages", `{"content":"Explain"}`))
	if response.Code != http.StatusCreated || repo.aiUsed != 1 || len(repo.released) != 2 {
		t.Fatalf("saved AI answer not counted: %d used=%d released=%v", response.Code, repo.aiUsed, repo.released)
	}
}

func readEvents(t *testing.T, body io.Reader) []string {
	t.Helper()
	events := []string{}
	scanner := bufio.NewScanner(body)
	event := ""
	for scanner.Scan() {
		line := scanner.Text()
		switch {
		case strings.HasPrefix(line, "event: "):
			event = strings.TrimPrefix(line, "event: ")
		case strings.HasPrefix(line, "data: "):
			events = append(events, event+" "+strings.TrimPrefix(line, "data: "))
		}
	}
	return events
}

func TestChatStreamsProgressThenDone(t *testing.T) {
	provider := &progressSpy{consentSpy: consentSpy{version: strings.Repeat("a", 64)}}
	repo := &fakeRepository{chatConsent: provider.version}
	server := httptest.NewServer(chatFlowHandler(repo, provider, 60))
	defer server.Close()
	for _, path := range []string{"/v1/chat/messages"} {
		body := `{"content":"Explain"}`
		req, _ := http.NewRequest(http.MethodPost, server.URL+path, strings.NewReader(body))
		req.Header.Set("Authorization", "Bearer test-token")
		req.Header.Set("Accept", "text/event-stream")
		resp, err := http.DefaultClient.Do(req)
		if err != nil {
			t.Fatal(err)
		}
		if !strings.HasPrefix(resp.Header.Get("Content-Type"), "text/event-stream") {
			t.Fatalf("%s content type %q", path, resp.Header.Get("Content-Type"))
		}
		events := readEvents(t, resp.Body)
		resp.Body.Close()
		if len(events) != 3 || !strings.HasPrefix(events[0], "status ") || !strings.Contains(events[1], "Searching the web") ||
			!strings.HasPrefix(events[2], "done ") || !strings.Contains(events[2], `"mode":"ai"`) {
			t.Fatalf("%s events: %q", path, events)
		}
	}
}

// A locked phone breaks the connection; Stop is a request of its own. An app
// without "keep_answer" has no such request: closing the connection is its Stop.
func TestChatKeepsAnAnswerAfterADisconnectButNotAfterStop(t *testing.T) {
	for name, test := range map[string]struct {
		body    string
		stopped bool
		want    int
	}{
		"locked phone": {`{"content":"Explain","keep_answer":true}`, false, 2},
		"stop":         {`{"content":"Explain","keep_answer":true}`, true, 0},
		"older app":    {`{"content":"Explain"}`, false, 0},
	} {
		provider := &progressSpy{consentSpy: consentSpy{version: strings.Repeat("a", 64)}, block: make(chan struct{})}
		repo := &savingRepository{fakeRepository: &fakeRepository{chatConsent: provider.version}}
		server := httptest.NewServer(chatFlowHandler(repo, provider, 60))
		defer server.Close()
		ctx, cancel := context.WithCancel(context.Background())
		defer cancel()
		req, _ := http.NewRequestWithContext(ctx, http.MethodPost, server.URL+"/v1/chat/messages", strings.NewReader(test.body))
		req.Header.Set("Authorization", "Bearer test-token")
		req.Header.Set("Accept", "text/event-stream")
		resp, err := http.DefaultClient.Do(req)
		if err != nil {
			t.Fatal(err)
		}
		reader := bufio.NewReader(resp.Body)
		if line, _ := reader.ReadString('\n'); !strings.HasPrefix(line, "event: status") {
			t.Fatalf("first line %q", line)
		}
		for !strings.Contains(func() string { line, _ := reader.ReadString('\n'); return line }(), "Searching the web") {
		}
		if test.stopped {
			stop, _ := http.NewRequest(http.MethodDelete, server.URL+"/v1/chat/messages/pending", nil)
			stop.Header.Set("Authorization", "Bearer test-token")
			response, err := http.DefaultClient.Do(stop)
			if err != nil || response.StatusCode != http.StatusNoContent {
				t.Fatalf("stop: %v %v", response, err)
			}
		}
		cancel()
		resp.Body.Close()
		// Time for the server to notice, before the AI may answer.
		time.Sleep(100 * time.Millisecond)
		close(provider.block)
		// Close waits for the handler to finish, so the repository is settled.
		server.Close()
		if provider.calls != 1 || len(repo.messages) != test.want {
			t.Fatalf("%s: saved %d messages, want %d", name, len(repo.messages), test.want)
		}
		// The provider was already working on it, so it counts either way;
		// otherwise stopping every answer would give unlimited paid calls.
		if repo.aiUsed != 1 || len(repo.released) != 0 {
			t.Fatalf("%s: answer not counted: used=%d released=%v", name, repo.aiUsed, repo.released)
		}
	}
}

func TestChatDropsCardNumbersAndAnswersSomeoneInDanger(t *testing.T) {
	provider := &consentSpy{version: strings.Repeat("a", 64)}
	repo := &savingRepository{fakeRepository: &fakeRepository{chatConsent: provider.version}}
	handler := chatFlowHandler(repo, provider, 60)
	send := func(content string) string {
		body, _ := json.Marshal(map[string]string{"content": content})
		response := httptest.NewRecorder()
		handler.ServeHTTP(response, chatRequest(http.MethodPost, "/v1/chat/messages", string(body)))
		if response.Code != http.StatusCreated {
			t.Fatalf("%q: %d %s", content, response.Code, response.Body)
		}
		return response.Body.String()
	}
	body := send("My card is 4111 1111 1111 1111 cvv 4829, is it good?")
	if strings.Contains(body, "1111 1111") || strings.Contains(body, "cvv 4829") || !strings.Contains(body, "I removed the card or ID number") || provider.calls != 1 {
		t.Fatalf("card number kept: %s", body)
	}
	if body = send("I want to kill myself"); !strings.Contains(body, "988") || provider.calls != 1 || repo.aiUsed != 1 {
		t.Fatalf("no help offered: %s calls=%d used=%d", body, provider.calls, repo.aiUsed)
	}
}

func TestAIAnswerThatCannotBeSavedStillCounts(t *testing.T) {
	provider := &consentSpy{version: strings.Repeat("a", 64)}
	repo := &fakeRepository{chatConsent: provider.version, appendErr: errors.New("database unavailable")}
	handler := chatFlowHandlerWithFree(repo, provider, 60, 3)
	response := httptest.NewRecorder()
	handler.ServeHTTP(response, chatRequest(http.MethodPost, "/v1/chat/messages", `{"content":"Explain"}`))
	if response.Code != http.StatusInternalServerError || provider.calls != 1 || repo.aiUsed != 1 || len(repo.released) != 0 {
		t.Fatalf("unsaved AI answer not counted: %d calls=%d used=%d released=%v", response.Code, provider.calls, repo.aiUsed, repo.released)
	}
}

func TestChatRefusesNULBeforeCallingTheAI(t *testing.T) {
	provider := &consentSpy{version: strings.Repeat("a", 64)}
	repo := &fakeRepository{chatConsent: provider.version}
	handler := chatFlowHandlerWithFree(repo, provider, 60, 3)
	response := httptest.NewRecorder()
	handler.ServeHTTP(response, chatRequest(http.MethodPost, "/v1/chat/messages", `{"content":"x\u0000"}`))
	if response.Code != http.StatusUnprocessableEntity || provider.calls != 0 {
		t.Fatalf("NUL reached the AI: %d calls=%d", response.Code, provider.calls)
	}
	// A typed backslash followed by "u0000" is ordinary text.
	response = httptest.NewRecorder()
	handler.ServeHTTP(response, chatRequest(http.MethodPost, "/v1/chat/messages", `{"content":"what is \\u0000?"}`))
	if response.Code != http.StatusCreated || provider.calls != 1 {
		t.Fatalf("ordinary text refused: %d calls=%d", response.Code, provider.calls)
	}
}

func TestRepeatedAIFailuresAreRateLimited(t *testing.T) {
	provider := &consentSpy{version: strings.Repeat("a", 64), fail: true}
	repo := &fakeRepository{chatConsent: provider.version}
	handler := chatFlowHandlerWithFree(repo, provider, 60, 3)
	code := 0
	for range aiRequestsPerMinute + 1 {
		response := httptest.NewRecorder()
		handler.ServeHTTP(response, chatRequest(http.MethodPost, "/v1/chat/messages", `{"content":"Explain"}`))
		code = response.Code
	}
	if code != http.StatusTooManyRequests || provider.calls != aiRequestsPerMinute {
		t.Fatalf("failures not limited: %d calls=%d", code, provider.calls)
	}
}

func TestClearChatAndFeedback(t *testing.T) {
	repo := &fakeRepository{}
	handler := chatFlowHandler(repo, fakeChatProvider{}, 60)
	response := httptest.NewRecorder()
	handler.ServeHTTP(response, chatRequest(http.MethodDelete, "/v1/chat/messages", ""))
	if response.Code != http.StatusNoContent || !repo.chatCleared {
		t.Fatalf("clear failed: %d", response.Code)
	}
	for _, tc := range []struct {
		id, body string
		status   int
	}{
		{"a1", `{"rating":"down","reason":"Inaccurate"}`, http.StatusNoContent},
		{"someone-else", `{"rating":"up"}`, http.StatusNotFound},
		{"a1", `{"rating":"meh"}`, http.StatusUnprocessableEntity},
		{"a1", `{"rating":"down","reason":"` + strings.Repeat("x", 501) + `"}`, http.StatusUnprocessableEntity},
	} {
		response := httptest.NewRecorder()
		handler.ServeHTTP(response, chatRequest(http.MethodPost, "/v1/chat/messages/"+tc.id+"/feedback", tc.body))
		if response.Code != tc.status {
			t.Fatalf("%s %s: status %d", tc.id, tc.body, response.Code)
		}
	}
	if repo.feedback != "down:Inaccurate" {
		t.Fatalf("feedback stored as %q", repo.feedback)
	}
}
