package store

import (
	"reflect"
	"testing"

	"github.com/revocred/revocred-api/internal/domain"
	"github.com/revocred/revocred-api/internal/strategy"
)

func TestQuestionnaireProfileUsesTopSpend(t *testing.T) {
	categories, goal := questionnaireProfile(domain.RecommendationInput{
		MonthlyCategorySpend: map[string]int64{
			"travel": 10000, "food": 50000, "rent": 80000, "everyday": 30000,
		},
		RewardsGoal: "cash_back",
	})
	if !reflect.DeepEqual(categories, []string{"rent", "food", "everyday"}) {
		t.Fatalf("categories = %#v", categories)
	}
	if goal != "Build a stronger cash back wallet" {
		t.Fatalf("goal = %q", goal)
	}
}

func TestPlaybookPrefsCountsRentAndHousingForBilt(t *testing.T) {
	cases := []struct {
		spend map[string]int64
		bilt  bool
	}{
		{map[string]int64{"dining": 50000}, false},
		{map[string]int64{"housing": 0}, false},
		{map[string]int64{"housing": 99}, false},
		{map[string]int64{"housing": 100}, true},
		{map[string]int64{"rent": 150000}, true},
		{map[string]int64{"rent": 60, "housing": 40}, true},
		{map[string]int64{"rent": -500, "housing": 99}, false},
	}
	for _, tc := range cases {
		prefs := playbookPrefs(&domain.RecommendationInput{MonthlyCategorySpend: tc.spend, CreditTier: "good", RewardsGoal: "travel", TravelFocus: "flights"})
		if strategy.IncludesBilt(prefs) != tc.bilt {
			t.Fatalf("spend %v: Bilt = %v, want %v", tc.spend, !tc.bilt, tc.bilt)
		}
		if prefs.TravelFocus != strategy.TravelFlights {
			t.Fatalf("travel focus = %q", prefs.TravelFocus)
		}
	}
	if playbookPrefs(nil) != nil {
		t.Fatal("no questionnaire must mean no preferences")
	}
}

func TestOnboardingStrategyIgnoresSpendingAmounts(t *testing.T) {
	base := domain.RecommendationInput{CreditTier: "building", RewardsGoal: "travel", TravelFocus: "hotels", TravelScope: "both"}
	spends := []map[string]int64{
		{"dining": 0},
		{"dining": 100, "groceries": 100},
		{"dining": 900000, "gas": 300000, "streaming": 9999, "other": 50000000},
		{"housing": 250000},
	}
	for _, spend := range spends {
		input := base
		input.MonthlyCategorySpend = spend
		if got := onboardingStrategy(input); got != string(strategy.S12) {
			t.Fatalf("spend %v changed the strategy to %q", spend, got)
		}
	}
	// Fee comfort, wallet size and travel scope are not factoring questions.
	input := base
	input.FeeToleranceCents, input.IdealCardCount, input.TravelScope = 1_000_000, "1-2", "domestic"
	if got := onboardingStrategy(input); got != string(strategy.S12) {
		t.Fatalf("non-factoring answers changed the strategy to %q", got)
	}
}

func TestApplySubstitutionsOnlyUsesOwnedApprovedCards(t *testing.T) {
	playbook := strategy.Build(string(strategy.S14), []string{"Freedom Unlimited"}, nil)
	wallet := []domain.WalletCard{{
		Status: "active",
		Card:   &domain.CatalogCard{Name: "Freedom Unlimited"},
	}}
	approved := map[string][]domain.Substitution{
		"Freedom Flex": {{Name: "Freedom Unlimited"}},
		"Double Cash":  {{Name: "Discover it Cash Back"}},
	}

	applySubstitutions(&playbook, wallet, approved)

	if playbook.Steps[0].Status == "have" {
		t.Fatal("an unowned substitute covered a strategy role")
	}
	covered := playbook.Steps[1]
	if covered.Status != "have" || covered.Name != "Freedom Flex" || covered.CoveredBy != "Freedom Unlimited" {
		t.Fatalf("owned substitute did not cover the original role: %+v", covered)
	}
	for _, unused := range playbook.Unused {
		if unused.Name == "Freedom Unlimited" {
			t.Fatal("accepted substitute remained in unused cards")
		}
	}
}

func TestApplyLadderSkipsCoveredRole(t *testing.T) {
	playbook := strategy.Build(string(strategy.S14), []string{"Freedom Unlimited"}, nil)
	applySubstitutions(&playbook, []domain.WalletCard{{
		Status: "active",
		Card:   &domain.CatalogCard{Name: "Freedom Unlimited"},
	}}, map[string][]domain.Substitution{
		"Double Cash": {{Name: "Freedom Unlimited"}},
	})
	applyLadder(&playbook)

	if playbook.NextCard != "Freedom Flex" || playbook.Steps[1].Status != "next" {
		t.Fatalf("ladder did not advance past covered role: %+v", playbook)
	}
	if playbook.Steps[0].Status != "have" || playbook.Steps[0].CoveredBy != "Freedom Unlimited" {
		t.Fatalf("ladder overwrote covered role: %+v", playbook.Steps[0])
	}
	if playbook.Steps[1].Timing != "Apply 4+ months after opening Freedom Unlimited" {
		t.Fatalf("spacing must count from the covering card: %q", playbook.Steps[1].Timing)
	}
}
