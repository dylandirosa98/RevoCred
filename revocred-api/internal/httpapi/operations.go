package httpapi

import (
	"context"
	"crypto/subtle"
	"fmt"
	"net"
	"net/http"
	"regexp"
	"strings"
	"sync/atomic"
	"time"

	"github.com/revocred/revocred-api/internal/moderation"
)

// ModerationNotifier receives privacy-minimized alerts when members flag a
// REVO reply as harmful or offensive. Nil keeps alerting disabled.
type ModerationNotifier interface {
	NotifyReport(alert moderation.Alert)
}

type Options struct {
	MetricsToken string
	// ClientIPHeader names a header set by a trusted edge proxy (for example
	// Railway's X-Real-IP). Leave empty when clients can reach the API directly.
	ClientIPHeader string
	// RateLimiter enforces per-IP and per-user fixed-window limits. Nil uses an
	// in-process MemoryRateLimiter.
	RateLimiter RateLimiter
	// RateLimitFailOpen controls what happens when a shared rate-limiter
	// backend errors or times out. Nil defaults to true (allow requests while
	// logging and incrementing revocred_rate_limit_errors_total); false fails
	// closed with 503 Service Unavailable.
	RateLimitFailOpen *bool
	// ChatDailyAILimit caps external-AI chat replies per subscriber in a
	// rolling 24 hours. Zero uses defaultChatDailyAILimit.
	ChatDailyAILimit int
	// ChatFreeDailyAILimit is the allowance for signed-in members without an
	// AI subscription. Nil uses defaultChatFreeDailyAILimit; zero means none.
	ChatFreeDailyAILimit *int
	// RevenueCatWebhookAuth is the exact Authorization header RevenueCat
	// sends. Empty disables the webhook (404) and in-app purchases.
	RevenueCatWebhookAuth string
	// RevenueCatEntitlementID unlocks REVO AI; empty uses "revo_ai".
	RevenueCatEntitlementID string
	// RevenueCatAllowSandbox accepts sandbox/TestFlight purchases.
	RevenueCatAllowSandbox bool
	// RevenueCatSubscribers reads current state with a secret API key, for
	// TRANSFER events and app refreshes. Nil relies on webhooks alone.
	RevenueCatSubscribers SubscriberLookup
	// ModerationNotifier delivers optional async alerts for harmful/offensive
	// chat reports. Nil disables alerting.
	ModerationNotifier ModerationNotifier
}

type counters struct{ requests, failures, limited, limitErrors, clientErrors atomic.Uint64 }

func (a *API) checkRateLimit(w http.ResponseWriter, r *http.Request, key string, limit int) bool {
	allowed, err := a.limits.Allow(r.Context(), key, limit, time.Now())
	if err != nil {
		a.stats.limitErrors.Add(1)
		a.logger.WarnContext(r.Context(), "rate limiter backend failed",
			"request_id", requestIDFromContext(r.Context()),
			"bucket", rateLimitBucket(key),
			"fail_open", a.rateLimitFailOpen,
			"error", err,
		)
		if a.rateLimitFailOpen {
			return true
		}
		w.Header().Set("Retry-After", "5")
		writeError(w, r, http.StatusServiceUnavailable, "rate_limit_unavailable", "Rate limiter is temporarily unavailable. Please try again shortly.", nil)
		return false
	}
	if !allowed {
		a.tooMany(w, r)
		return false
	}
	return true
}

func (a *API) rateLimit(next http.Handler) http.Handler {
	return http.HandlerFunc(func(w http.ResponseWriter, r *http.Request) {
		if strings.HasPrefix(r.URL.Path, "/v1/") {
			if !a.checkRateLimit(w, r, "ip:"+a.clientIP(r), 600) {
				return
			}
		}
		next.ServeHTTP(w, r)
	})
}

// clientIP keys per-client limits. Forwarded headers are untrusted unless a
// trusted edge header is configured; without one, traffic behind a proxy
// shares the proxy's limit.
func (a *API) clientIP(r *http.Request) string {
	if a.clientIPHeader != "" {
		if ip := net.ParseIP(strings.TrimSpace(r.Header.Get(a.clientIPHeader))); ip != nil {
			return clientNetwork(ip)
		}
	}
	host, _, err := net.SplitHostPort(r.RemoteAddr)
	if err != nil {
		return r.RemoteAddr
	}
	if ip := net.ParseIP(host); ip != nil {
		return clientNetwork(ip)
	}
	return host
}

// clientNetwork is the address itself for IPv4 and the /64 block for IPv6: one
// phone or home line holds a whole /64, so single addresses there count nobody.
func clientNetwork(ip net.IP) string {
	if ip.To4() != nil {
		return ip.String()
	}
	return ip.Mask(net.CIDRMask(64, 128)).String()
}

func (a *API) tooMany(w http.ResponseWriter, r *http.Request) {
	a.stats.limited.Add(1)
	w.Header().Set("Retry-After", "60")
	writeError(w, r, http.StatusTooManyRequests, "rate_limited", "Too many requests. Please wait a minute.", nil)
}

func (a *API) ready(w http.ResponseWriter, r *http.Request) {
	ctx, cancel := context.WithTimeout(r.Context(), 2*time.Second)
	defer cancel()
	if err := a.repository.Ping(ctx); err != nil {
		writeError(w, r, http.StatusServiceUnavailable, "not_ready", "Database or schema is not ready.", nil)
		return
	}
	writeJSON(w, http.StatusOK, map[string]string{"status": "ready"})
}

func (a *API) metrics(w http.ResponseWriter, r *http.Request) {
	token := strings.TrimPrefix(r.Header.Get("Authorization"), "Bearer ")
	if a.metricsToken == "" || subtle.ConstantTimeCompare([]byte(token), []byte(a.metricsToken)) != 1 {
		http.NotFound(w, r)
		return
	}
	w.Header().Set("Content-Type", "text/plain; version=0.0.4")
	fmt.Fprintf(w, "# TYPE revocred_requests_total counter\nrevocred_requests_total %d\n# TYPE revocred_errors_total counter\nrevocred_errors_total %d\n# TYPE revocred_rate_limited_total counter\nrevocred_rate_limited_total %d\n", a.stats.requests.Load(), a.stats.failures.Load(), a.stats.limited.Load())
	fmt.Fprintf(w, "# TYPE revocred_rate_limit_errors_total counter\nrevocred_rate_limit_errors_total %d\n", a.stats.limitErrors.Load())
	fmt.Fprintf(w, "# TYPE revocred_client_errors_total counter\nrevocred_client_errors_total %d\n", a.stats.clientErrors.Load())
}

// Where in the app's own code an error happened, e.g.
// "features/home/presentation/home_screen.dart:42".
var clientErrorPlace = regexp.MustCompile(`^[a-z0-9_/]{1,120}\.dart:[0-9]{1,6}$`)
var clientErrorType = regexp.MustCompile(`^[A-Za-z0-9_<>, ]{1,60}$`)

// Client reports intentionally exclude error messages, user-entered text and
// URLs. Anything that does not look like a type name, a platform name or a
// code location is dropped rather than logged.
func (a *API) clientError(w http.ResponseWriter, r *http.Request) {
	var input struct {
		Kind     string `json:"kind"`
		Type     string `json:"type"`
		Place    string `json:"place"`
		Platform string `json:"platform"`
	}
	if !a.decodeJSON(w, r, &input) {
		return
	}
	if !clientErrorType.MatchString(input.Type) {
		input.Type = ""
	}
	if !clientErrorPlace.MatchString(input.Place) {
		input.Place = ""
	}
	if !clientErrorType.MatchString(input.Platform) {
		input.Platform = ""
	}
	if input.Kind != "flutter" && input.Kind != "platform" {
		writeError(w, r, 422, "validation_error", "Unknown error kind.", nil)
		return
	}
	a.stats.clientErrors.Add(1)
	a.logger.ErrorContext(r.Context(), "client error", "kind", input.Kind, "type", input.Type, "place", input.Place, "platform", input.Platform, "request_id", requestIDFromContext(r.Context()))
	w.WriteHeader(http.StatusNoContent)
}
