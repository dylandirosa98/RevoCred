package httpapi

import (
	"errors"
	"io"
	"net/http"
	"strings"

	"github.com/revocred/revocred-api/internal/affiliate"
	"github.com/revocred/revocred-api/internal/store"
)

func (a *API) offers(w http.ResponseWriter, r *http.Request) {
	offers, err := a.repository.ListOffers(r.Context())
	if err != nil {
		a.internalError(w, r, err)
		return
	}
	writeData(w, http.StatusOK, offers)
}

func (a *API) applyOffer(w http.ResponseWriter, r *http.Request) {
	w.Header().Set("Cache-Control", "no-store")
	w.Header().Set("Referrer-Policy", "no-referrer")
	// GET is a browser navigation. HEAD/prefetch must not count as an application click.
	if r.Method != http.MethodGet {
		w.Header().Set("Allow", "GET")
		w.WriteHeader(http.StatusMethodNotAllowed)
		return
	}
	if isPrefetch(r.Header.Get("Purpose")) || isPrefetch(r.Header.Get("Sec-Purpose")) {
		w.WriteHeader(http.StatusNoContent)
		return
	}
	placement := r.URL.Query().Get("placement")
	if !validUUID(r.PathValue("id")) || !affiliate.ValidPlacement(placement) || len(r.URL.Query()) != 1 || len(r.URL.Query()["placement"]) != 1 {
		writeError(w, r, http.StatusBadRequest, "invalid_offer_link", "Invalid application link.", nil)
		return
	}
	destination, err := a.repository.RecordOfferClick(r.Context(), r.PathValue("id"), placement)
	if errors.Is(err, store.ErrNotFound) {
		offerUnavailable(w, r)
		return
	}
	if err != nil {
		a.internalError(w, r, err)
		return
	}
	if !affiliate.ValidDestination(destination) {
		offerUnavailable(w, r)
		return
	}
	w.Header().Set("Location", destination)
	w.WriteHeader(http.StatusFound)
}

const offerUnavailablePage = `<!doctype html>
<html lang="en"><head><meta charset="utf-8"><meta name="viewport" content="width=device-width, initial-scale=1">
<title>Link no longer available</title>
<style>body{font:17px/1.5 system-ui,sans-serif;max-width:34rem;margin:20vh auto 0;padding:0 24px;color:#15182d}</style></head>
<body><h1>This link is no longer available</h1>
<p>Go back to RevoCred to see current options, or look up the card on its issuer's own website.</p></body></html>
`

// offerUnavailable answers a person who tapped an old link with a readable
// page, and API clients with the usual error.
func offerUnavailable(w http.ResponseWriter, r *http.Request) {
	if !strings.Contains(r.Header.Get("Accept"), "text/html") {
		writeError(w, r, http.StatusNotFound, "offer_unavailable", "This offer is no longer available. Return to RevoCred to refresh your options.", nil)
		return
	}
	w.Header().Set("Content-Type", "text/html; charset=utf-8")
	w.Header().Set("Content-Security-Policy", "default-src 'none'; style-src 'unsafe-inline'")
	w.WriteHeader(http.StatusNotFound)
	_, _ = io.WriteString(w, offerUnavailablePage)
}

func isPrefetch(value string) bool {
	for _, token := range strings.FieldsFunc(strings.ToLower(value), func(r rune) bool { return r == ';' || r == ',' || r == ' ' }) {
		if token == "prefetch" {
			return true
		}
	}
	return false
}
