package httpapi

import (
	"bytes"
	"context"
	"encoding/json"
	"errors"
	"io"
	"log/slog"
	"net/http"
	"strconv"
	"strings"
	"time"

	"github.com/revocred/revocred-api/internal/auth"
	"github.com/revocred/revocred-api/internal/chat"
	"github.com/revocred/revocred-api/internal/domain"
	"github.com/revocred/revocred-api/internal/legal"
	"github.com/revocred/revocred-api/internal/purchaseguide"
	"github.com/revocred/revocred-api/internal/reminders"
	"github.com/revocred/revocred-api/internal/revenuecat"
	"github.com/revocred/revocred-api/internal/store"
	"github.com/revocred/revocred-api/internal/strategy"
)

const maxRequestBodyBytes = 1 << 20

type Recommender interface {
	Recommend(input domain.RecommendationInput, cards []domain.CatalogCard) domain.RecommendationResult
}

type API struct {
	repository        store.Repository
	authenticator     auth.Authenticator
	recommender       Recommender
	chatProvider      chat.Provider
	logger            *slog.Logger
	allowedOrigins    map[string]struct{}
	requestTimeout    time.Duration
	limits            RateLimiter
	rateLimitFailOpen bool
	stats             counters
	metricsToken      string
	clientIPHeader    string
	// chatDailyAILimit caps external-AI replies per subscriber per rolling
	// day; chatFreeDailyAILimit is the allowance without a subscription.
	chatDailyAILimit     int
	chatFreeDailyAILimit int
	// RevenueCat: the webhook is disabled while revenueCatAuth is empty;
	// subscribers is nil without a RevenueCat secret API key.
	revenueCatAuth         string
	revenueCatEntitlement  string
	revenueCatAllowSandbox bool
	subscribers            SubscriberLookup
	moderationNotifier     ModerationNotifier
	flights                chatFlights
}

func New(
	repository store.Repository,
	authenticator auth.Authenticator,
	recommender Recommender,
	chatProvider chat.Provider,
	logger *slog.Logger,
	allowedOrigins []string,
	requestTimeout time.Duration,
	options ...Options,
) http.Handler {
	api := &API{
		repository: repository, authenticator: authenticator, recommender: recommender,
		chatProvider: chatProvider, logger: logger, requestTimeout: requestTimeout,
		allowedOrigins:    make(map[string]struct{}, len(allowedOrigins)),
		limits:            NewMemoryRateLimiter(),
		rateLimitFailOpen: true,
	}
	if len(options) > 0 {
		api.metricsToken = options[0].MetricsToken
		api.clientIPHeader = options[0].ClientIPHeader
		if options[0].RateLimiter != nil {
			api.limits = options[0].RateLimiter
		}
		if options[0].RateLimitFailOpen != nil {
			api.rateLimitFailOpen = *options[0].RateLimitFailOpen
		}
		api.chatDailyAILimit = options[0].ChatDailyAILimit
		api.revenueCatAuth = options[0].RevenueCatWebhookAuth
		api.revenueCatEntitlement = options[0].RevenueCatEntitlementID
		api.revenueCatAllowSandbox = options[0].RevenueCatAllowSandbox
		api.subscribers = options[0].RevenueCatSubscribers
		api.moderationNotifier = options[0].ModerationNotifier
	}
	if api.revenueCatEntitlement == "" {
		api.revenueCatEntitlement = revenuecat.DefaultEntitlementID
	}
	if api.chatDailyAILimit <= 0 {
		api.chatDailyAILimit = defaultChatDailyAILimit
	}
	api.chatFreeDailyAILimit = defaultChatFreeDailyAILimit
	if len(options) > 0 && options[0].ChatFreeDailyAILimit != nil && *options[0].ChatFreeDailyAILimit >= 0 {
		api.chatFreeDailyAILimit = *options[0].ChatFreeDailyAILimit
	}
	for _, origin := range allowedOrigins {
		api.allowedOrigins[strings.TrimRight(origin, "/")] = struct{}{}
	}

	mux := http.NewServeMux()
	mux.HandleFunc("GET /healthz", api.health)
	mux.HandleFunc("GET /readyz", api.ready)
	mux.HandleFunc("GET /metrics", api.metrics)
	mux.HandleFunc("OPTIONS /", api.options)
	// Public privacy, terms and support pages (App Store URLs): no auth.
	legal.Register(mux)
	mux.HandleFunc("POST /v1/public/explain", api.publicExplain)
	mux.HandleFunc("GET /v1/public/chat-disclosure", api.chatDisclosure)
	mux.HandleFunc("GET /v1/public/cards", api.cards)
	mux.HandleFunc("GET /v1/public/card-index", api.cardIndex)
	mux.HandleFunc("GET /v1/public/explore-rewards", api.exploreRewards)
	mux.HandleFunc("POST /v1/public/plan", api.previewPlan)
	api.protected(mux, "POST /v1/onboarding", api.saveOnboarding)
	mux.HandleFunc("GET /v1/offers", api.offers)
	mux.HandleFunc("GET /v1/offers/{id}/apply", api.applyOffer)
	api.protected(mux, "GET /v1/bootstrap", api.bootstrap)
	api.protected(mux, "GET /v1/reminders", api.getReminders)
	api.protected(mux, "PUT /v1/reminders/{key}", api.putReminderState)
	api.protected(mux, "POST /v1/reminders/{key}/dismiss", api.dismissReminder)
	api.protected(mux, "GET /v1/purchase-guide", api.purchaseGuide)
	api.protected(mux, "POST /v1/client-errors", api.clientError)
	api.protected(mux, "GET /v1/account/export", api.exportAccount)
	api.protected(mux, "DELETE /v1/account", api.deleteAccount)
	api.protected(mux, "GET /v1/cards", api.cards)
	api.protected(mux, "GET /v1/profile", api.getProfile)
	api.protected(mux, "PUT /v1/profile/display-name", api.putDisplayName)
	api.protected(mux, "PUT /v1/profile", api.putProfile)
	api.protected(mux, "GET /v1/wallet", api.getWallet)
	api.protected(mux, "POST /v1/wallet", api.postWallet)
	api.protected(mux, "POST /v1/wallet/custom", api.postCustomWallet)
	api.protected(mux, "PUT /v1/wallet/{id}/renewal-month", api.putWalletRenewalMonth)
	api.protected(mux, "DELETE /v1/wallet", api.deleteWallet)
	api.protected(mux, "POST /v1/recommendations", api.postRecommendations)
	api.protected(mux, "PUT /v1/strategy", api.putStrategy)
	api.protected(mux, "GET /v1/chat/messages", api.getMessages)
	api.protected(mux, "POST /v1/chat/messages", api.postMessage)
	api.protected(mux, "GET /v1/chat/consent", api.chatConsent)
	api.protected(mux, "PUT /v1/chat/consent", api.chatConsent)
	api.protected(mux, "DELETE /v1/chat/consent", api.chatConsent)
	api.protected(mux, "DELETE /v1/chat/messages", api.clearChat)
	api.protected(mux, "DELETE /v1/chat/messages/pending", api.stopMessage)
	api.protected(mux, "POST /v1/chat/messages/{id}/feedback", api.chatFeedback)
	api.protected(mux, "GET /v1/ai-plan", api.aiPlan)
	api.protected(mux, "POST /v1/ai-plan/refresh", api.refreshAIPlan)
	mux.HandleFunc("POST /v1/webhooks/revenuecat", api.revenueCatWebhook)

	return api.requestID(api.logging(api.recoverPanic(api.cors(api.rateLimit(api.deadline(mux))))))
}

func (a *API) protected(mux *http.ServeMux, pattern string, handler http.HandlerFunc) {
	mux.Handle(pattern, a.requireAuthentication(handler))
}

func (a *API) health(w http.ResponseWriter, _ *http.Request) {
	writeJSON(w, http.StatusOK, map[string]any{"status": "ok"})
}

func (a *API) options(w http.ResponseWriter, _ *http.Request) { w.WriteHeader(http.StatusNoContent) }

func (a *API) exportAccount(w http.ResponseWriter, r *http.Request) {
	user := authenticatedUser(r.Context())
	data, err := a.repository.ExportAccount(r.Context(), user.ID)
	if err != nil {
		a.internalError(w, r, err)
		return
	}
	writeData(w, http.StatusOK, map[string]any{"user": user, "records": data, "exported_at": time.Now().UTC()})
}

func (a *API) deleteAccount(w http.ResponseWriter, r *http.Request) {
	user := authenticatedUser(r.Context())
	if user.PasswordAuthenticatedAt == nil || time.Since(*user.PasswordAuthenticatedAt) > 5*time.Minute || user.PasswordAuthenticatedAt.After(time.Now().Add(time.Minute)) {
		writeError(w, r, http.StatusForbidden, "reauthentication_required", "Sign in again before deleting your account.", nil)
		return
	}
	if err := a.repository.DeleteAccount(r.Context(), user.ID); err != nil {
		a.internalError(w, r, err)
		return
	}
	w.WriteHeader(http.StatusNoContent)
}

func (a *API) bootstrap(w http.ResponseWriter, r *http.Request) {
	userID := authenticatedUser(r.Context()).ID
	value, err := a.repository.Bootstrap(r.Context(), userID)
	if err != nil {
		a.internalError(w, r, err)
		return
	}
	reminderStates, err := a.repository.ListReminderStates(r.Context(), userID)
	if err != nil {
		a.internalError(w, r, err)
		return
	}
	if value.LatestQuestionnaire != nil && value.LatestRecommendations != nil {
		value.LatestRecommendations.StrategyCode = strategyCode(*value.LatestQuestionnaire)
		if value.Profile != nil {
			value.LatestRecommendations.StrategyCode = value.Profile.CreditCardStrategy
		}
	}
	value.ChatMode = a.chatProvider.Mode()
	writeData(w, http.StatusOK, struct {
		domain.Bootstrap
		PurchaseGuide purchaseguide.Guide `json:"purchase_guide"`
		Reminders     reminders.Feed      `json:"reminders"`
	}{
		value,
		purchaseguide.NewGuide(value.Wallet, purchaseguide.DefaultOptions()),
		reminders.Build(time.Now().UTC(), value.Wallet, value.Playbook, reminderStates),
	})
}

func (a *API) cards(w http.ResponseWriter, r *http.Request) {
	cards, err := a.repository.ListCatalog(r.Context())
	if err != nil {
		a.internalError(w, r, err)
		return
	}
	writeData(w, http.StatusOK, cards)
}

func (a *API) getProfile(w http.ResponseWriter, r *http.Request) {
	current, err := a.repository.Bootstrap(r.Context(), authenticatedUser(r.Context()).ID)
	if err != nil {
		a.internalError(w, r, err)
		return
	}
	writeData(w, http.StatusOK, current.Profile)
}

func (a *API) putProfile(w http.ResponseWriter, r *http.Request) {
	var profile domain.Profile
	if !a.decodeJSON(w, r, &profile) {
		return
	}
	if fields := validateProfile(profile); len(fields) > 0 {
		writeError(w, r, http.StatusUnprocessableEntity, "validation_error", "request validation failed", fields)
		return
	}
	profile, err := a.repository.UpsertProfile(r.Context(), authenticatedUser(r.Context()).ID, profile)
	if err != nil {
		a.internalError(w, r, err)
		return
	}
	writeData(w, http.StatusOK, profile)
}

func (a *API) getWallet(w http.ResponseWriter, r *http.Request) {
	wallet, err := a.repository.ListWallet(r.Context(), authenticatedUser(r.Context()).ID)
	if err != nil {
		a.internalError(w, r, err)
		return
	}
	writeData(w, http.StatusOK, wallet)
}

func (a *API) postWallet(w http.ResponseWriter, r *http.Request) {
	var input domain.CreateWalletCard
	if !a.decodeJSON(w, r, &input) {
		return
	}
	if fields := validateWalletCard(input); len(fields) > 0 {
		writeError(w, r, http.StatusUnprocessableEntity, "validation_error", "request validation failed", fields)
		return
	}
	item, err := a.repository.CreateWalletCard(r.Context(), authenticatedUser(r.Context()).ID, input)
	if errors.Is(err, store.ErrNotFound) {
		writeError(w, r, http.StatusNotFound, "catalog_card_not_found", "catalog card not found", nil)
		return
	}
	if errors.Is(err, store.ErrConflict) {
		writeError(w, r, http.StatusConflict, "wallet_card_exists", "card is already in the wallet", nil)
		return
	}
	if err != nil {
		a.internalError(w, r, err)
		return
	}
	writeData(w, http.StatusCreated, item)
}

func (a *API) postCustomWallet(w http.ResponseWriter, r *http.Request) {
	var input domain.CreateCustomCard
	if !a.decodeJSON(w, r, &input) {
		return
	}
	if input.Network == "" {
		input.Network = "Other"
	}
	if input.TravelScope == "" {
		input.TravelScope = "none"
	}
	if input.RewardsType == "" {
		input.RewardsType = "cash_back"
	}
	if input.MinimumCreditTier == "" {
		input.MinimumCreditTier = "good"
	}
	if fields := validateCustomCard(input); len(fields) > 0 {
		writeError(w, r, http.StatusUnprocessableEntity, "validation_error", "request validation failed", fields)
		return
	}
	item, err := a.repository.CreateCustomCard(r.Context(), authenticatedUser(r.Context()).ID, input)
	if errors.Is(err, store.ErrConflict) {
		writeError(w, r, http.StatusConflict, "wallet_card_exists", "this card is already in the wallet", nil)
		return
	}
	if err != nil {
		a.internalError(w, r, err)
		return
	}
	writeData(w, http.StatusCreated, item)
}

func (a *API) deleteWallet(w http.ResponseWriter, r *http.Request) {
	var input struct {
		WalletCardID string `json:"wallet_card_id"`
	}
	if !a.decodeJSON(w, r, &input) {
		return
	}
	if !validUUID(input.WalletCardID) {
		writeError(w, r, http.StatusUnprocessableEntity, "validation_error", "request validation failed", map[string]string{"wallet_card_id": "must be a UUID"})
		return
	}
	err := a.repository.DeleteWalletCard(r.Context(), authenticatedUser(r.Context()).ID, input.WalletCardID)
	if errors.Is(err, store.ErrNotFound) {
		writeError(w, r, http.StatusNotFound, "wallet_card_not_found", "wallet card not found", nil)
		return
	}
	if err != nil {
		a.internalError(w, r, err)
		return
	}
	w.WriteHeader(http.StatusNoContent)
}

func (a *API) postRecommendations(w http.ResponseWriter, r *http.Request) {
	var input domain.RecommendationInput
	if !a.decodeJSON(w, r, &input) {
		return
	}
	if fields := validateRecommendation(input); len(fields) > 0 {
		writeError(w, r, http.StatusUnprocessableEntity, "validation_error", "request validation failed", fields)
		return
	}
	userID := authenticatedUser(r.Context()).ID
	wallet, err := a.repository.ListWallet(r.Context(), userID)
	if err != nil {
		a.internalError(w, r, err)
		return
	}
	input.ExistingCardIDs = input.ExistingCardIDs[:0]
	for _, item := range wallet {
		if item.Status == "active" {
			input.ExistingCardIDs = append(input.ExistingCardIDs, item.CatalogCardID)
			if item.Card != nil {
				input.OwnedCards = append(input.OwnedCards, *item.Card)
			}
		}
	}
	cards, err := a.repository.ListCatalog(r.Context())
	if err != nil {
		a.internalError(w, r, err)
		return
	}
	result := a.recommender.Recommend(input, cards)
	result.StrategyCode = strategyCode(input)
	result, err = a.repository.SaveRecommendation(r.Context(), userID, input, result)
	if err != nil {
		a.internalError(w, r, err)
		return
	}
	writeData(w, http.StatusCreated, result)
}

func (a *API) putStrategy(w http.ResponseWriter, r *http.Request) {
	var input struct {
		StrategyCode string `json:"strategy_code"`
	}
	if !a.decodeJSON(w, r, &input) {
		return
	}
	if _, ok := strategy.DefinitionFor(strategy.Code(input.StrategyCode)); !ok {
		writeError(w, r, http.StatusUnprocessableEntity, "validation_error", "request validation failed", map[string]string{"strategy_code": "must be S10 through S17"})
		return
	}
	userID := authenticatedUser(r.Context()).ID
	profile, err := a.repository.GetProfile(r.Context(), userID)
	if err != nil {
		a.internalError(w, r, err)
		return
	}
	if profile == nil {
		profile = &domain.Profile{}
	}
	wallet, err := a.repository.ListWallet(r.Context(), userID)
	if err != nil {
		a.internalError(w, r, err)
		return
	}
	names := make([]string, 0, len(wallet))
	for _, item := range wallet {
		if item.Status == "active" && item.Card != nil {
			names = append(names, strategy.HeldName(item.Card.Issuer, item.Card.Name))
		}
	}
	playbook := strategy.Build(input.StrategyCode, names, nil)
	profile.CreditCardStrategy = input.StrategyCode
	profile.NextApplicationTarget = playbook.NextCard
	saved, err := a.repository.UpsertProfile(r.Context(), userID, *profile)
	if err != nil {
		a.internalError(w, r, err)
		return
	}
	current, err := a.repository.Bootstrap(r.Context(), userID)
	if err != nil {
		a.internalError(w, r, err)
		return
	}
	if current.Playbook != nil {
		playbook = *current.Playbook
	}
	if current.Profile != nil {
		saved = *current.Profile
	}
	writeData(w, http.StatusOK, map[string]any{"profile": saved, "playbook": playbook})
}

// strategyCode picks the ladder from the factoring answers only; spending
// amounts never change it.
func strategyCode(input domain.RecommendationInput) string {
	code, err := strategy.SelectFromQuestionnaire(input.CreditTier, input.RewardsGoal, input.TravelFocus, input.TravelScope)
	if err != nil {
		return ""
	}
	return string(code)
}

func (a *API) getMessages(w http.ResponseWriter, r *http.Request) {
	limit := 100
	if raw := r.URL.Query().Get("limit"); raw != "" {
		parsed, err := strconv.Atoi(raw)
		if err != nil || parsed < 1 || parsed > 200 {
			writeError(w, r, http.StatusUnprocessableEntity, "validation_error", "request validation failed", map[string]string{"limit": "must be between 1 and 200"})
			return
		}
		limit = parsed
	}
	messages, err := a.repository.ListMessages(r.Context(), authenticatedUser(r.Context()).ID, limit)
	if err != nil {
		a.internalError(w, r, err)
		return
	}
	writeData(w, http.StatusOK, messages)
}

func (a *API) decodeJSON(w http.ResponseWriter, r *http.Request, target any) bool {
	body, err := io.ReadAll(http.MaxBytesReader(w, r.Body, maxRequestBodyBytes))
	if err != nil {
		var maxBytesError *http.MaxBytesError
		if errors.As(err, &maxBytesError) {
			writeError(w, r, http.StatusRequestEntityTooLarge, "request_too_large", "request body exceeds 1 MiB", nil)
			return false
		}
		writeError(w, r, http.StatusBadRequest, "invalid_json", "request body must be one valid JSON object with known fields", nil)
		return false
	}
	// PostgreSQL text cannot hold a NUL character, so refuse it here instead of
	// failing after the work (and any paid AI call) is done.
	if hasEscapedNUL(body) {
		writeError(w, r, http.StatusUnprocessableEntity, "validation_error", "text contains an unsupported character", nil)
		return false
	}
	decoder := json.NewDecoder(bytes.NewReader(body))
	decoder.DisallowUnknownFields()
	if err := decoder.Decode(target); err != nil {
		writeError(w, r, http.StatusBadRequest, "invalid_json", "request body must be one valid JSON object with known fields", nil)
		return false
	}
	if err := decoder.Decode(&struct{}{}); !errors.Is(err, io.EOF) {
		writeError(w, r, http.StatusBadRequest, "invalid_json", "request body must contain one JSON object", nil)
		return false
	}
	return true
}

// hasEscapedNUL finds a \u0000 escape in JSON text. An escaped backslash
// followed by "u0000" is ordinary text and stays allowed.
func hasEscapedNUL(body []byte) bool {
	for i := 0; i+5 < len(body); i++ {
		if body[i] != '\\' {
			continue
		}
		if string(body[i+1:i+6]) == "u0000" {
			return true
		}
		i++
	}
	return false
}

func (a *API) internalError(w http.ResponseWriter, r *http.Request, err error) {
	if errors.Is(err, store.ErrQuota) {
		writeError(w, r, http.StatusConflict, "account_limit", "Your account has reached the 100-card limit. Remove a card first.", nil)
		return
	}
	a.logger.ErrorContext(r.Context(), "request failed", "request_id", requestIDFromContext(r.Context()), "error", err)
	if errors.Is(err, context.DeadlineExceeded) {
		writeError(w, r, http.StatusGatewayTimeout, "request_timeout", "request processing timed out", nil)
		return
	}
	writeError(w, r, http.StatusInternalServerError, "internal_error", "an internal error occurred", nil)
}

func writeData(w http.ResponseWriter, status int, data any) {
	writeJSON(w, status, map[string]any{"data": data})
}

func writeJSON(w http.ResponseWriter, status int, value any) {
	w.Header().Set("Cache-Control", "no-store")
	w.Header().Set("X-Content-Type-Options", "nosniff")
	w.Header().Set("Content-Type", "application/json; charset=utf-8")
	w.WriteHeader(status)
	_ = json.NewEncoder(w).Encode(value)
}

func writeError(w http.ResponseWriter, r *http.Request, status int, code, message string, details map[string]string) {
	payload := map[string]any{
		"code":       code,
		"message":    message,
		"request_id": requestIDFromContext(r.Context()),
	}
	if len(details) > 0 {
		payload["details"] = details
	}
	writeJSON(w, status, map[string]any{"error": payload})
}

// replyBlocks serialises the resolved blocks for storage. Storage keeps exactly
// what was drawn, so history never re-derives numbers against newer terms.
func replyBlocks(reply chat.Reply) json.RawMessage {
	if len(reply.Blocks) == 0 {
		return nil
	}
	encoded, err := json.Marshal(reply.Blocks)
	if err != nil {
		return nil
	}
	return encoded
}
