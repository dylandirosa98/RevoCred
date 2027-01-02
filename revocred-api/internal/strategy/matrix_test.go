package strategy

import (
	"slices"
	"testing"
)

// The client's spec, verbatim in application order. "Chase checking account"
// is the beginner pre-step, not a card.
func TestDefinitionsMatchClientLadders(t *testing.T) {
	tests := []struct {
		code     Code
		preStep  string
		cards    []string
		userType string
	}{
		{S10, ChaseChecking, []string{"Freedom Rise", "Freedom Flex", "Strata"}, "Beginner"},
		{S11, ChaseChecking, []string{"Freedom Rise", "Double Cash", "Strata Premier"}, "Beginner"},
		{S12, ChaseChecking, []string{"Freedom Rise", "Freedom Flex", "Sapphire Reserve"}, "Beginner"},
		{S13, ChaseChecking, []string{"Freedom Rise", "Freedom Flex", "Double Cash", "Sapphire Reserve", "Strata Premier"}, "Beginner"},
		{S14, "", []string{"Double Cash", "Freedom Flex", "Strata"}, "Established credit"},
		{S15, "", []string{"Double Cash", "Strata Premier"}, "Established credit"},
		{S16, "", []string{"Freedom Unlimited", "Freedom Flex", "Sapphire Reserve"}, "Established credit"},
		{S17, "", []string{"Double Cash", "Freedom Flex", "Strata Premier", "Sapphire Reserve"}, "Established credit"},
	}
	if len(tests) != len(Codes) {
		t.Fatalf("spec has %d ladders, engine has %d", len(tests), len(Codes))
	}
	for _, test := range tests {
		definition, ok := DefinitionFor(test.code)
		if !ok {
			t.Fatalf("DefinitionFor(%q) was not found", test.code)
		}
		if !slices.Equal(definition.Cards, test.cards) {
			t.Errorf("%s cards = %v, want %v", test.code, definition.Cards, test.cards)
		}
		if definition.PreStep != test.preStep {
			t.Errorf("%s pre-step = %q, want %q", test.code, definition.PreStep, test.preStep)
		}
		if definition.UserType != test.userType {
			t.Errorf("%s user type = %q, want %q", test.code, definition.UserType, test.userType)
		}
		if slices.Contains(definition.Cards, ChaseChecking) {
			t.Errorf("%s lists the checking account as a card", test.code)
		}
		if Title(test.code) == "" {
			t.Errorf("%s has no title", test.code)
		}
	}
}

func TestRetiredMatrixCodesHaveNoDefinition(t *testing.T) {
	for _, code := range []Code{"S01", "S02", "S03", "S04", "S05", "S06", "S07", "S08", "S09"} {
		if _, ok := DefinitionFor(code); ok {
			t.Errorf("retired code %s must not resolve to a ladder", code)
		}
	}
}

func TestCategoryTableMatchesClientTable(t *testing.T) {
	want := map[string][]string{
		"beginner":  {"Freedom Rise", "Discover it Cash Back"},
		"dining":    {"Amex Gold", "Freedom Flex", "Strata Premier", "Savor"},
		"groceries": {"Amex Gold", "Strata Premier", "Savor"},
		"gas":       {"Sapphire Preferred", "Strata Premier"},
		"streaming": {"Sapphire Preferred", "Strata", "Savor"},
		"other":     {"Double Cash", "Venture X", "Freedom Unlimited"},
		"travel":    {"Sapphire Reserve", "Platinum", "Venture X"},
		"housing":   {"Bilt Blue"},

		"online_shopping": {"Blue Cash Everyday"},
		"entertainment":   {"SavorOne", "Freedom Flex", "Double Cash"},
		"drugstores":      {"Freedom Flex", "Freedom Unlimited"},
		"wholesale_clubs": {"Venture X", "Freedom Unlimited"},
		"utilities":       {"Double Cash", "Venture X", "Freedom Unlimited"},
		"phone_internet":  {"Venture X", "Double Cash"},
	}
	table := CategoryTable()
	if len(table) != len(want) {
		t.Fatalf("table has %d columns, want %d", len(table), len(want))
	}
	for _, row := range table {
		if !slices.Equal(row.Cards, want[row.Category]) {
			t.Errorf("%s = %v, want %v", row.Category, row.Cards, want[row.Category])
		}
	}
	// Callers get a copy; editing it must not change the engine's table.
	table[0].Cards[0] = "Edited"
	if CategoryTable()[0].Cards[0] != "Freedom Rise" {
		t.Fatal("CategoryTable leaked its backing array")
	}
}
