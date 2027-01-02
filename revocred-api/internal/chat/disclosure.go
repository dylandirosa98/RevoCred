package chat

import (
	"crypto/sha256"
	"encoding/hex"
	"encoding/json"
	"errors"
	"net/url"
	"strings"
)

// SharingDisclosure describes the configured recipient, not a client build-time
// guess. Its version changes with endpoint, model or disclosure wording.
type SharingDisclosure struct {
	DataUsePoints  []string `json:"data_use_points"`
	SearchProvider string   `json:"search_provider"`
	External       bool     `json:"external"`
	Version        string   `json:"version"`
	Recipient      string   `json:"recipient"`
	Model          string   `json:"model"`
	DataUse        string   `json:"data_use"`
}

const (
	sharingContext = "What is shared: your message, up to eight recent messages and your plan. Your plan means first name, life stage, credit level, spending, cards, strategy and card ranking."
	sharingSession = "OpenCode Go testing also sends an account-linked session identifier."
	sharingSafety  = "OpenAI also checks messages and answers for harmful content."
	sharingLookups = "REVO may read public web pages to check card terms. Your personal details are kept out of those lookups. Pages can be out of date, and they never change your score or plan."
	sharingCare    = "Never type card numbers, security codes or passwords."
	sharingBasic   = "Basic answers do not use AI and share nothing."
	sharingRevoke  = "Your permission is saved until you turn it off in Profile. You will be asked again if the AI service or this notice changes."
)

// Disclosure fails closed for providers whose actual recipient we cannot name.
func Disclosure(provider Provider) (SharingDisclosure, error) {
	if provider.Mode() == "deterministic" {
		return SharingDisclosure{}, nil
	}
	if described, ok := provider.(interface {
		SharingDisclosure() (SharingDisclosure, error)
	}); ok {
		return described.SharingDisclosure()
	}
	return SharingDisclosure{}, errors.New("AI recipient disclosure is unavailable")
}

func (p goProvider) SharingDisclosure() (SharingDisclosure, error) {
	u, err := url.Parse(p.endpoint)
	if err != nil || u.User != nil {
		return SharingDisclosure{}, errors.New("AI recipient disclosure is unavailable")
	}
	recipient := ""
	openCode := u.Hostname() == "opencode.ai"
	switch u.Hostname() {
	case "api.openai.com":
		recipient = "OpenAI"
	case "opencode.ai":
		// Other hosted models may have different upstream recipients and terms.
		if strings.HasPrefix(p.model, "deepseek-") {
			recipient = "OpenCode Go and DeepSeek (testing)"
		}
	}
	if recipient == "" {
		return SharingDisclosure{}, errors.New("AI recipient disclosure is unavailable")
	}
	points := []string{sharingContext}
	// Only OpenCode receives the session header (see Reply); OpenAI does not.
	if openCode {
		points = append(points, sharingSession)
	}
	if p.openAI {
		points = append(points, sharingSafety)
	}
	points = append(points, sharingLookups, sharingCare, sharingBasic, sharingRevoke)
	searchProvider := ""
	if p.searchEnabled() {
		searchProvider = "Brave Search"
		if p.searchProvider == "searxng" {
			searchProvider = "Self-hosted SearXNG and its upstream search engines"
		}
		points = append(points, searchProvider+" receives short public searches, such as a card name. It does not receive your profile or chat history.")
	}
	result := SharingDisclosure{External: true, Recipient: recipient, Model: p.model, DataUse: strings.Join(points, " "), DataUsePoints: points, SearchProvider: searchProvider}
	encoded, _ := json.Marshal(result)
	digest := sha256.Sum256(append([]byte("revo-sharing-v5\n"+p.endpoint+"\n"+p.searchBaseURL+"\n"), encoded...))
	result.Version = hex.EncodeToString(digest[:])
	return result, nil
}
