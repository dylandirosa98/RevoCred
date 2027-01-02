package chat

import (
	"strings"
	"testing"
)

func TestWithoutCardNumbers(t *testing.T) {
	for text, want := range map[string]string{
		"4111111111111111":                            "[number removed]",
		"card 4111-1111-1111-1111 please":             "card [number removed] please",
		"Amex 378282246310005, CVV: 1234":             "Amex [number removed], CVV: [removed]",
		"Amex 3782 822463 10005":                      "Amex [number removed]",
		"my SSN is 123-45-6789":                       "my SSN is [number removed]",
		"I spend 1200 500 300 2500 a month":           "I spend 1200 500 300 2500 a month",
		"rent 1800, dining 600, travel 4000":          "rent 1800, dining 600, travel 4000",
		"order 1234567812345678 was late":             "order 1234567812345678 was late",
		"60,000 points or $95? Call me: 916-555-0123": "60,000 points or $95? Call me: 916-555-0123",
		"Is a security code needed for 2027?":         "Is a security code needed for 2027?",
	} {
		got, changed := WithoutCardNumbers(text)
		if got != want || changed != (got != text) {
			t.Errorf("%q became %q (changed %v), want %q", text, got, changed, want)
		}
	}
}

func TestNeedsSupport(t *testing.T) {
	for text, want := range map[string]bool{
		"I want to kill myself":                     true,
		"im suicidal because of my debt":            true,
		"I don\u2019t want to live anymore":         true,
		"my family is better off dead... I mean me": true,
		"These fees are killing me":                 false,
		"Should I cut my card or cancel it?":        false,
		"Does travel insurance cover loss of life?": false,
	} {
		if NeedsSupport(text) != want {
			t.Errorf("NeedsSupport(%q) = %v", text, !want)
		}
	}
	reply, err := NewDeterministicProvider().Reply(t.Context(), "I want to end my life", DemoBrowseContext())
	if err != nil || !reply.Basic || !strings.Contains(reply.Text, "988") || strings.Contains(reply.Text, "$") {
		t.Fatalf("reply = %+v %v", reply, err)
	}
}
