package httpapi

import (
	"errors"
	"net/http"
	"strconv"
	"strings"
	"unicode/utf8"

	"github.com/revocred/revocred-api/internal/domain"
	"github.com/revocred/revocred-api/internal/store"
)

func (a *API) onboardingInput(w http.ResponseWriter, r *http.Request) (domain.RecommendationInput, bool) {
	var input domain.RecommendationInput
	if !a.decodeJSON(w, r, &input) {
		return input, false
	}
	fields := validateRecommendation(input)
	if input.LifeStage == "" {
		fields["life_stage"] = "choose an adult life stage"
	}
	for _, id := range input.ExistingCardIDs {
		if !validUUID(id) {
			fields["existing_card_ids"] = "select catalog card IDs"
		}
	}
	if len(fields) > 0 {
		writeError(w, r, 422, "validation_error", "Check your questionnaire answers.", fields)
		return input, false
	}
	return input, true
}
func (a *API) previewPlan(w http.ResponseWriter, r *http.Request) {
	if !a.checkRateLimit(w, r, "plan:"+a.clientIP(r), 30) {
		return
	}
	input, ok := a.onboardingInput(w, r)
	if !ok {
		return
	}
	value, err := a.repository.PreviewPlan(r.Context(), input)
	if a.onboardingError(w, r, err) {
		return
	}
	writeData(w, http.StatusOK, value)
}
func (a *API) saveOnboarding(w http.ResponseWriter, r *http.Request) {
	input, ok := a.onboardingInput(w, r)
	if !ok {
		return
	}
	value, err := a.repository.SaveOnboarding(r.Context(), authenticatedUser(r.Context()).ID, input)
	if a.onboardingError(w, r, err) {
		return
	}
	writeData(w, http.StatusCreated, value)
}
func (a *API) onboardingError(w http.ResponseWriter, r *http.Request, err error) bool {
	if errors.Is(err, store.ErrNotFound) {
		writeError(w, r, 422, "card_unavailable", "A selected card is no longer available. Review your wallet selection.", nil)
		return true
	}
	if err != nil {
		a.internalError(w, r, err)
		return true
	}
	return false
}

// cardIndex serves the search-only card list used during onboarding. It is
// rate limited per IP because it is unauthenticated, and it never exposes
// anything a user cannot see in the public catalog.
func (a *API) cardIndex(w http.ResponseWriter, r *http.Request) {
	if !a.checkRateLimit(w, r, "index:"+a.clientIP(r), 60) {
		return
	}
	query := strings.TrimSpace(r.URL.Query().Get("q"))
	if len(query) > 100 {
		writeError(w, r, http.StatusUnprocessableEntity, "validation_error", "search text is too long", nil)
		return
	}
	for name := range r.URL.Query() {
		if name != "q" && name != "limit" {
			writeError(w, r, http.StatusUnprocessableEntity, "validation_error", "unexpected query parameters", nil)
			return
		}
	}
	// A search with no letters or digits (an emoji, punctuation) names no card;
	// without words to match, the query would return the whole index.
	if query != "" && len(store.SearchTokens(query)) == 0 {
		writeData(w, http.StatusOK, []domain.ReferenceCard{})
		return
	}
	limit := 20
	if raw := r.URL.Query().Get("limit"); raw != "" {
		parsed, convErr := strconv.Atoi(raw)
		if convErr != nil || parsed < 1 || parsed > 50 {
			writeError(w, r, http.StatusUnprocessableEntity, "validation_error", "limit must be between 1 and 50", nil)
			return
		}
		limit = parsed
	}
	cards, err := a.repository.SearchReferenceCards(r.Context(), query, limit)
	if a.onboardingError(w, r, err) {
		return
	}
	writeData(w, http.StatusOK, cards)
}

// putDisplayName updates only the name, so a correction can never disturb the
// saved strategy, goal or next application target.
func (a *API) putDisplayName(w http.ResponseWriter, r *http.Request) {
	var input struct {
		DisplayName string `json:"display_name"`
	}
	if !a.decodeJSON(w, r, &input) {
		return
	}
	name := strings.TrimSpace(input.DisplayName)
	if name == "" || utf8.RuneCountInString(name) > 60 || !printableName(name) {
		writeError(w, r, http.StatusUnprocessableEntity, "validation_error",
			"Enter a name of 1 to 60 letters, digits, spaces, apostrophes or hyphens.", nil)
		return
	}
	profile, err := a.repository.GetProfile(r.Context(), authenticatedUser(r.Context()).ID)
	if err != nil {
		a.internalError(w, r, err)
		return
	}
	if profile == nil {
		profile = &domain.Profile{}
	}
	profile.DisplayName = name
	saved, err := a.repository.UpsertProfile(r.Context(), authenticatedUser(r.Context()).ID, *profile)
	if err != nil {
		a.internalError(w, r, err)
		return
	}
	writeData(w, http.StatusOK, saved)
}
