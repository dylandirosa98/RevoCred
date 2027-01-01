package store

import (
	"reflect"
	"testing"
)

func TestSearchTokens(t *testing.T) {
	cases := map[string][]string{
		"Discover":         {"discover"},
		"  amex   gold ":   {"american", "express", "gold"},
		"Cap One Venture":  {"capital", "one", "venture"},
		"U.S. Bank":        {"us", "bank"},
		"usbank cash+":     {"us", "bank", "cash+"},
		"AT&T":             {"att"},
		"Kohl's":           {"kohls"},
		"sapphire-reserve": {"sapphire", "reserve"},
		"":                 {},
	}
	for query, want := range cases {
		if got := SearchTokens(query); !reflect.DeepEqual(got, want) {
			t.Errorf("SearchTokens(%q) = %q, want %q", query, got, want)
		}
	}
}

func TestRequiredSearchTokensAndProductKey(t *testing.T) {
	cases := []struct {
		query    string
		required []string
		key      string
	}{
		{"the platinum card", []string{"platinum"}, "platinum"},
		{"The Platinum Card® from American Express", []string{"platinum", "american", "express"}, "platinum"},
		{"amex platinum", []string{"american", "express", "platinum"}, "platinum"},
		{"amex plat", []string{"american", "express", "plat"}, "plat"},
		{"capital one venture x", []string{"capital", "one", "venture", "x"}, "venture x"},
		{"cap one venture x card", []string{"capital", "one", "venture", "x"}, "venture x"},
		{"amex", []string{"american", "express"}, ""},
		{"card", []string{"card"}, ""},
		{"savor rewards", []string{"savor"}, "savor"},
	}
	for _, tc := range cases {
		tokens := SearchTokens(tc.query)
		if got := RequiredSearchTokens(tokens); !reflect.DeepEqual(got, tc.required) {
			t.Errorf("RequiredSearchTokens(%q) = %q, want %q", tc.query, got, tc.required)
		}
		if got := SearchProductKey(tokens); got != tc.key {
			t.Errorf("SearchProductKey(%q) = %q, want %q", tc.query, got, tc.key)
		}
	}
}
