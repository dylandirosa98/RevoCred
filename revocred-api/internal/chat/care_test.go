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
		// Copied text, and other ways to type the same number.
		"4111\u00a01111\u00a01111\u00a01111":          "[number removed]",
		"4111  1111  1111  1111":                      "[number removed]",
		"4111.1111.1111.1111":                         "[number removed]",
		"4111\u20131111\u20131111\u20131111":          "[number removed]",
		"4111 - 1111 - 1111 - 1111":                   "[number removed]",
		"41111111 11111111":                           "[number removed]",
		"Amex 3782 8224 6310 005":                     "Amex [number removed]",
		"4111 1111 1111 1111 12/28 123 is my Visa":    "[number removed] is my Visa",
		"4111111111111111 exp 12/2028":                "[number removed]",
		"4000 0000 0000 0002":                         "[number removed]",
		"my ssn is 123456789":                         "my ssn is [number removed]",
		"ssn 123 45 6789":                             "ssn [number removed]",
		"social security number: 123.45.6789":         "social security number: [number removed]",
		"cvv code is 123":                             "cvv code is [removed]",
		"security code is: 1234":                      "security code is: [removed]",
		"my CVV (123)":                                "my CVV ([removed])",
		"I spend 2000 1500 1200 1300 a month":         "I spend 2000 1500 1200 1300 a month",
		"about 4500 2500 1250 3100 by category":       "about 4500 2500 1250 3100 by category",
		"spend 500 50 2000 on social things":          "spend 500 50 2000 on social things",
		"60000 points, 75000 miles and 100000 Avios?": "60000 points, 75000 miles and 100000 Avios?",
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

		"I keep cutting myself":                          true,
		"I want to hurt my self":                         true,
		"I want to end it all":                           true,
		"there is no reason to live":                     true,
		"I have nothing left to live for":                true,
		"I wish I was dead":                              true,
		"I want to be dead":                              true,
		"I just want to die, I owe $40,000":              true,
		"I'm going to die because of this debt":          true,
		"I don't want to be here anymore":                true,
		"i dont want to live":                            true,
		"I don't want to live like this because of debt": true,
		"I can't go on anymore":                          true,
		"I want to take my life":                         true,

		"Should I take my life savings and pay off my Sapphire balance?":    false,
		"I don't want to live paycheck to paycheck, which card helps?":      false,
		"I don't want to live in debt":                                      false,
		"Can I end my life insurance autopay on my Amex Gold?":              false,
		"I don't want to hurt myself with too many applications":            false,
		"I think my old Freedom card is going to die, what next?":           false,
		"I can't go on a trip without lounge access, which card?":           false,
		"I want to be here in December, which hotel card fits?":             false,
		"How do I cut myself off from overspending?":                        false,
		"Did I hurt myself by closing my oldest card?":                      false,
		"Am I going to lose points if I take my card out of my life goals?": false,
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
