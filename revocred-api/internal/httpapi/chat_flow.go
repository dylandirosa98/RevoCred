package httpapi

import (
	"context"
	"encoding/json"
	"errors"
	"fmt"
	"net/http"
	"strconv"
	"strings"
	"sync"
	"time"
	"unicode/utf8"

	"github.com/revocred/revocred-api/internal/chat"
	"github.com/revocred/revocred-api/internal/domain"
	"github.com/revocred/revocred-api/internal/store"
)

const (
	defaultChatDailyAILimit     = 60
	defaultChatFreeDailyAILimit = 3
	aiRequestsPerMinute         = 10
	chatKeepAlive               = 10 * time.Second
	chatDailyLimitMessage       = "You've reached today's REVO AI limit. Basic answers are still available."
	chatLimitNote               = "You have used today's AI answers, so this is a basic answer. AI answers reset within 24 hours."
	chatFreeLimitMessage        = "You've used today's free REVO AI answers. Basic answers are still available, and AI answers reset within 24 hours."
)

type chatInput struct {
	Content          string `json:"content"`
	AIConsentVersion string `json:"ai_consent_version"`
	// BasicAtLimit asks for a basic answer, instead of an error, once the
	// member's AI answers for the day are used up.
	BasicAtLimit bool `json:"basic_at_limit"`
	// RetryAfter is set when the same message is sent again after the
	// connection broke. It is the newest message the app has, or empty.
	RetryAfter *string `json:"retry_after"`
	// KeepAnswer says the app has a Stop button that tells the server. Only
	// then does a broken connection leave the answer running; an older app
	// stops by closing the connection.
	KeepAnswer bool `json:"keep_answer"`

	// privateRemoved says that Content no longer has a number the member typed.
	privateRemoved bool
}

func (a *API) decodeChatInput(w http.ResponseWriter, r *http.Request) (chatInput, bool) {
	var input chatInput
	if !a.decodeJSON(w, r, &input) {
		return input, false
	}
	input.Content, input.privateRemoved = chat.WithoutCardNumbers(strings.TrimSpace(input.Content))
	if input.Content == "" || utf8.RuneCountInString(input.Content) > 4000 {
		writeError(w, r, http.StatusUnprocessableEntity, "validation_error", "request validation failed", map[string]string{"content": "must contain 1 to 4000 characters"})
		return input, false
	}
	return input, true
}

// publicExplain answers guests from demo context with basic answers only.
// External AI costs money per message, so it needs a signed-in account (and
// its daily allowance); a consent version sent by an older client is ignored.
func (a *API) publicExplain(w http.ResponseWriter, r *http.Request) {
	if !a.checkRateLimit(w, r, "explain:"+a.clientIP(r), 20) {
		return
	}
	input, ok := a.decodeChatInput(w, r)
	if !ok {
		return
	}
	var provider chat.Provider = chat.NewDeterministicProvider()
	if a.chatProvider.Mode() == "deterministic" {
		provider = a.chatProvider
	}
	a.runChat(w, r, provider, input.Content, chat.DemoBrowseContext(), func(_ context.Context, reply chat.Reply, mode string) ([]domain.ChatMessage, error) {
		if a.chatProvider.Mode() != "deterministic" && a.chatFreeDailyAILimit > 0 {
			note := chat.Block{Type: "note", Text: "Create a free account to get AI answers about your own cards."}
			reply.Blocks = append(reply.Blocks, note)
			reply.Text = chat.RenderText(reply.Blocks)
		}
		return []domain.ChatMessage{
			{ID: "demo-user", Role: "user", Content: input.Content},
			{ID: "demo-assistant", Role: "assistant", Content: reply.Text, Blocks: replyBlocks(reply), Mode: mode},
		}, nil
	})
}

func (a *API) postMessage(w http.ResponseWriter, r *http.Request) {
	input, ok := a.decodeChatInput(w, r)
	if !ok {
		return
	}
	userID := authenticatedUser(r.Context()).ID
	deadline, limited := r.Context().Deadline()
	if !limited {
		deadline = time.Now().Add(chatRequestTimeout)
	}
	// The answer is finished and saved even if the connection breaks, for
	// example because the phone was locked. Only Stop ends it early.
	parent := r.Context()
	if input.KeepAnswer {
		parent = context.WithoutCancel(parent)
	}
	flightContext, stop := context.WithDeadline(parent, deadline)
	defer stop()
	r = r.WithContext(flightContext)
	flight := a.flights.begin(userID, input.Content, stop)
	defer a.flights.finish(flight)
	if input.RetryAfter != nil {
		// The first attempt may have been answered after the connection broke.
		// Showing that answer costs nothing and keeps the chat free of doubles.
		messages, err := a.answeredBefore(r.Context(), flight, *input.RetryAfter)
		if errors.Is(r.Context().Err(), context.Canceled) {
			writeChatStopped(w, r)
			return
		}
		if err != nil {
			a.internalError(w, r, err)
			return
		}
		if messages != nil {
			writeChatMessages(w, r, messages)
			return
		}
	}
	var provider chat.Provider
	if input.AIConsentVersion != "" {
		// An explicit version must match exactly; a stale one never authorises
		// a new recipient.
		var permitted bool
		if provider, permitted = a.consentedChatProvider(w, r, input.AIConsentVersion); !permitted {
			return
		}
		// The member may have turned AI off on another device. The saved
		// permission decides, and this device asks again.
		stored, err := a.repository.ChatConsent(r.Context(), userID)
		if err != nil {
			a.internalError(w, r, err)
			return
		}
		if stored != input.AIConsentVersion {
			writeError(w, r, http.StatusConflict, "ai_consent_changed", "AI answers are off for your account. Review the sharing notice and send again.", nil)
			return
		}
	} else {
		stored, err := a.repository.ChatConsent(r.Context(), userID)
		if err != nil {
			a.internalError(w, r, err)
			return
		}
		// A stored permission for an older notice silently falls back to basic
		// answers; the client asks again when it sees the new version.
		provider = a.storedConsentProvider(stored)
	}
	if chat.NeedsSupport(input.Content) {
		provider = chat.NewDeterministicProvider()
	}
	var reservation store.AIUse
	notes := []string{}
	if input.privateRemoved {
		notes = append(notes, "I removed the card or ID number from your message. Nobody needs it to answer a question, so never type it in a chat.")
	}
	if provider.Mode() != "deterministic" {
		// Uses given back below never cost the member an answer, so this keeps
		// repeated failures from reaching the provider without bound.
		if !a.checkRateLimit(w, r, "ai:"+userID, aiRequestsPerMinute) {
			return
		}
		use, err := a.repository.ReserveAIUse(r.Context(), userID, a.chatFreeDailyAILimit, a.chatDailyAILimit)
		if err != nil {
			a.internalError(w, r, err)
			return
		}
		if !use.Allowed && input.BasicAtLimit {
			provider = chat.NewDeterministicProvider()
			notes = append(notes, chatLimitNote)
		} else if !use.Allowed {
			message := chatDailyLimitMessage
			if !use.Subscriber {
				message = chatFreeLimitMessage
			}
			writeError(w, r, http.StatusTooManyRequests, "chat_daily_limit", message, map[string]string{
				"limit": strconv.Itoa(use.Limit), "plan": map[bool]string{true: "subscriber", false: "free"}[use.Subscriber],
			})
			return
		}
		reservation = use
	}
	// The reserved use is given back only when the AI produced no answer:
	// failed loads, provider errors and basic fallbacks must not cost the
	// member. An answer that was generated, or that the member stopped while it
	// was being generated, counts even if it was never saved; otherwise one
	// account could call the paid provider all day without using its allowance.
	aiUsed := false
	if reservation.Allowed {
		provider = meteredProvider{Provider: provider, used: &aiUsed}
		defer func() {
			if aiUsed {
				return
			}
			ctx, cancel := context.WithTimeout(context.WithoutCancel(r.Context()), 5*time.Second)
			defer cancel()
			if err := a.repository.ReleaseAIUse(ctx, userID, reservation.ID); err != nil {
				a.logger.Warn("release ai use failed", "error", err)
			}
		}()
	}
	bootstrap, err := a.repository.Bootstrap(r.Context(), userID)
	if err != nil {
		a.internalError(w, r, err)
		return
	}
	recent, err := a.repository.ListMessages(r.Context(), userID, 8)
	if err != nil {
		a.internalError(w, r, err)
		return
	}
	history := make([]chat.Turn, 0, len(recent))
	for _, message := range recent {
		// Messages saved by an older version may still hold a card number.
		content, _ := chat.WithoutCardNumbers(message.Content)
		history = append(history, chat.Turn{Role: message.Role, Content: content})
	}
	grounded := chat.Context{
		SessionID:       userID,
		History:         history,
		Catalog:         bootstrap.Catalog,
		Wallet:          bootstrap.Wallet,
		Recommendations: bootstrap.LatestRecommendations,
		Profile:         bootstrap.Profile,
		Questionnaire:   bootstrap.LatestQuestionnaire,
		Metrics:         bootstrap.WalletMetrics,
		Playbook:        bootstrap.Playbook,
	}
	a.runChat(w, r, provider, input.Content, grounded, func(ctx context.Context, reply chat.Reply, mode string) ([]domain.ChatMessage, error) {
		for _, note := range notes {
			if len(reply.Blocks) == 0 {
				reply.Blocks = []chat.Block{{Type: "paragraph", Text: reply.Text}}
			}
			reply.Blocks = append(reply.Blocks, chat.Block{Type: "note", Text: note})
			reply.Text = chat.RenderText(reply.Blocks)
		}
		return a.repository.AppendChatExchange(ctx, userID, input.Content, reply.Text, replyBlocks(reply), mode)
	})
}

// meteredProvider records whether a call to the paid provider has to count
// against the member's allowance.
type meteredProvider struct {
	chat.Provider
	used *bool
}

func (p meteredProvider) Reply(ctx context.Context, prompt string, grounded chat.Context) (chat.Reply, error) {
	reply, err := p.Provider.Reply(ctx, prompt, grounded)
	*p.used = (err == nil && !reply.Basic) || errors.Is(ctx.Err(), context.Canceled)
	return reply, err
}

type saveChatFunc func(context.Context, chat.Reply, string) ([]domain.ChatMessage, error)

// chatMode reports whether a reply came from external AI. A provider that fell
// back to its deterministic summary marks the reply Basic.
func chatMode(provider chat.Provider, reply chat.Reply) string {
	if provider.Mode() == "deterministic" || reply.Basic {
		return "basic"
	}
	return "ai"
}

// runChat answers as JSON, or as server-sent events when the client asks for
// them, so it can show progress while the model and web tools work.
func (a *API) runChat(w http.ResponseWriter, r *http.Request, provider chat.Provider, prompt string, grounded chat.Context, save saveChatFunc) {
	if !strings.Contains(r.Header.Get("Accept"), "text/event-stream") {
		reply, err := provider.Reply(r.Context(), prompt, grounded)
		if err != nil {
			a.internalError(w, r, err)
			return
		}
		if errors.Is(r.Context().Err(), context.Canceled) {
			writeChatStopped(w, r)
			return
		}
		messages, err := save(r.Context(), reply, chatMode(provider, reply))
		if err != nil {
			a.internalError(w, r, err)
			return
		}
		writeData(w, http.StatusCreated, messages)
		return
	}

	stream := newChatStream(w)
	defer stream.close()
	stream.send("status", map[string]string{"stage": "thinking", "label": "Thinking…"})
	ctx := chat.WithProgress(r.Context(), func(stage, label string) {
		stream.send("status", map[string]string{"stage": stage, "label": label})
	})
	reply, err := provider.Reply(ctx, prompt, grounded)
	if errors.Is(r.Context().Err(), context.Canceled) {
		// The member stopped the request; nothing is saved.
		return
	}
	if err != nil {
		a.streamError(stream, r, err)
		return
	}
	messages, err := save(r.Context(), reply, chatMode(provider, reply))
	if err != nil {
		a.streamError(stream, r, err)
		return
	}
	stream.send("done", map[string]any{"data": messages})
}

func (a *API) streamError(stream *chatStream, r *http.Request, err error) {
	a.logger.ErrorContext(r.Context(), "chat stream failed", "request_id", requestIDFromContext(r.Context()), "error", err)
	code, message := "internal_error", "an internal error occurred"
	if errors.Is(err, context.DeadlineExceeded) {
		code, message = "request_timeout", "request processing timed out"
	}
	stream.send("error", map[string]any{"error": map[string]string{
		"code": code, "message": message, "request_id": requestIDFromContext(r.Context()),
	}})
}

func writeChatStopped(w http.ResponseWriter, r *http.Request) {
	writeError(w, r, http.StatusConflict, "chat_stopped", "The answer was stopped.", nil)
}

// chatStream serialises event writes from the handler, the provider's
// progress callback and the keep-alive ticker.
type chatStream struct {
	mu         sync.Mutex
	w          http.ResponseWriter
	controller *http.ResponseController
	closed     bool
	stop       chan struct{}
	wait       sync.WaitGroup
}

func newChatStream(w http.ResponseWriter) *chatStream {
	header := w.Header()
	header.Set("Content-Type", "text/event-stream; charset=utf-8")
	header.Set("Cache-Control", "no-store")
	header.Set("X-Content-Type-Options", "nosniff")
	header.Set("X-Accel-Buffering", "no")
	w.WriteHeader(http.StatusOK)
	stream := &chatStream{w: w, controller: http.NewResponseController(w), stop: make(chan struct{})}
	stream.wait.Add(1)
	go func() {
		defer stream.wait.Done()
		ticker := time.NewTicker(chatKeepAlive)
		defer ticker.Stop()
		for {
			select {
			case <-stream.stop:
				return
			case <-ticker.C:
				stream.write(": keep-alive\n\n")
			}
		}
	}()
	return stream
}

func (s *chatStream) send(event string, data any) {
	encoded, err := json.Marshal(data)
	if err != nil {
		return
	}
	s.write(fmt.Sprintf("event: %s\ndata: %s\n\n", event, encoded))
}

func (s *chatStream) write(chunk string) {
	s.mu.Lock()
	defer s.mu.Unlock()
	if s.closed {
		return
	}
	if _, err := s.w.Write([]byte(chunk)); err != nil {
		return
	}
	_ = s.controller.Flush()
}

// close stops the keep-alive and blocks later writes; the handler must not
// write after it returns.
func (s *chatStream) close() {
	close(s.stop)
	s.wait.Wait()
	s.mu.Lock()
	s.closed = true
	s.mu.Unlock()
}
