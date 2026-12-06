package store

import (
	"testing"
	"time"

	"github.com/revocred/revocred-api/internal/domain"
	"github.com/revocred/revocred-api/internal/strategy"
)

func ladderCatalog() []domain.CatalogCard {
	return []domain.CatalogCard{
		{ID: "rise", Name: "Freedom Rise"},
		{ID: "flex", Name: "Freedom Flex"},
		{ID: "unlimited", Name: "Freedom Unlimited"},
		{ID: "double", Name: "Double Cash"},
		{ID: "strata", Name: "Strata"},
		{ID: "premier", Name: "Strata Premier"},
		{ID: "reserve", Name: "Sapphire Reserve"},
		{ID: "bilt", Name: "Bilt Blue"},
	}
}

func heldCard(id, name string, order int) domain.WalletCard {
	return domain.WalletCard{CatalogCardID: id, Status: "active", CreatedAt: time.Unix(int64(order), 0), Card: &domain.CatalogCard{ID: id, Name: name}}
}

func TestLadderNextReusesItsTemplateRoleWithoutDuplicates(t *testing.T) {
	book := strategy.Build(string(strategy.S16), nil, nil)
	bindPlaybookProducts(&book, ladderCatalog(), nil)
	selected := applyLadder(&book)
	if selected == nil || selected.CardID != "unlimited" || selected.CardName != "Freedom Unlimited" || len(book.Steps) != 3 {
		t.Fatalf("next = %+v, steps = %+v", selected, book.Steps)
	}
	if len(selected.Reasons) == 0 || selected.Reasons[0] != "Card 1 in your Travel: hotels strategy ladder." {
		t.Fatalf("reasons = %v", selected.Reasons)
	}
	seen := map[string]bool{}
	for _, step := range book.Steps {
		if seen[step.CardID] {
			t.Fatalf("duplicate product in roadmap: %+v", book.Steps)
		}
		seen[step.CardID] = true
	}
}

func TestEveryLadderCardBindsToTheCatalog(t *testing.T) {
	for _, code := range strategy.Codes {
		book := strategy.Build(string(code), nil, &strategy.Preferences{HousingCents: 100})
		bindPlaybookProducts(&book, ladderCatalog(), nil)
		for _, step := range book.Steps {
			if step.CardID == "" {
				t.Errorf("%s: %s did not bind to a catalog card", code, step.Name)
			}
		}
	}
}

func TestCompletedOrderDoesNotFollowTemplateOrCurrentWalletSort(t *testing.T) {
	first, second, third := heldCard("double", "Double Cash", 1), heldCard("flex", "Freedom Flex", 2), heldCard("strata", "Strata", 3)
	wallet := []domain.WalletCard{third, second, first}
	book := strategy.Build(string(strategy.S14), walletNamesExcept(wallet, wallet), nil)
	bindPlaybookProducts(&book, ladderCatalog(), wallet)
	restoreCompletedRecommendations(&book, []domain.WalletCard{third, first, second}, wallet)
	restoreCompletedRecommendations(&book, []domain.WalletCard{third, first, second}, wallet)
	detachIssuedFamilyCoverage(&book, []domain.WalletCard{third, first, second})
	orders := map[string]int{}
	for _, step := range book.Steps {
		if step.CompletedRecommendation {
			if _, duplicate := orders[step.CardID]; duplicate {
				t.Fatal("duplicate completed card")
			}
			orders[step.CardID] = step.CompletedOrder
		}
	}
	if len(orders) != 3 || orders["double"] != 1 || orders["flex"] != 2 || orders["strata"] != 3 {
		t.Fatalf("completed order shifted: %+v", orders)
	}
	if selected := applyLadder(&book); selected != nil || book.NextCard != "" {
		t.Fatalf("a finished ladder has no next card: %+v", book)
	}
}

func TestCompletedCardOutsideTheLadderKeepsItsOwnStep(t *testing.T) {
	// Bilt Blue was issued while the member paid rent; housing is now $0, so
	// the ladder no longer includes it, but the completed card is not lost and
	// does not take over another role or the spacing clock.
	bilt := heldCard("bilt", "Bilt Blue", 1)
	wallet := []domain.WalletCard{bilt}
	book := strategy.Build(string(strategy.S15), walletNamesExcept(wallet, wallet), &strategy.Preferences{HousingCents: 0})
	bindPlaybookProducts(&book, ladderCatalog(), wallet)
	restoreCompletedRecommendations(&book, wallet, wallet)
	detachIssuedFamilyCoverage(&book, wallet)
	selected := applyLadder(&book)
	if selected == nil || selected.CardID != "double" {
		t.Fatalf("next = %+v", selected)
	}
	if len(book.Steps) != 3 {
		t.Fatalf("steps = %+v", book.Steps)
	}
	extra := book.Steps[2]
	if extra.Name != "Bilt Blue" || !extra.CompletedRecommendation || extra.Status != "have" || extra.Position != 0 {
		t.Fatalf("completed Bilt step = %+v", extra)
	}
	if book.Steps[1].Timing != "Month 4: 4+ months after Double Cash" {
		t.Fatalf("an off-ladder card moved the clock: %q", book.Steps[1].Timing)
	}
}

func TestApplyLadderNeverMarksLadderCardsUnavailable(t *testing.T) {
	// The modeled ranking used to drop fee cards for a $0 fee comfort or a
	// low-spend wallet. The ladder keeps every card in order regardless.
	book := strategy.Build(string(strategy.S17), nil, nil)
	bindPlaybookProducts(&book, ladderCatalog(), nil)
	book.Steps[3].Status = "unavailable"
	applyLadder(&book)
	for i, step := range book.Steps {
		want := "later"
		if i == 0 {
			want = "next"
		}
		if step.Status != want {
			t.Fatalf("step %s status = %q, want %q", step.Name, step.Status, want)
		}
	}
}

func TestPreStepFollowsTheFirstCardAfterLaterPasses(t *testing.T) {
	rise := heldCard("rise", "Freedom Rise", 1)
	book := strategy.Build(string(strategy.S10), walletNamesExcept([]domain.WalletCard{rise}, []domain.WalletCard{rise}), nil)
	if book.PreStep == nil || book.PreStep.Status != "first" {
		t.Fatalf("pre-step = %+v", book.PreStep)
	}
	bindPlaybookProducts(&book, ladderCatalog(), []domain.WalletCard{rise})
	restoreCompletedRecommendations(&book, []domain.WalletCard{rise}, []domain.WalletCard{rise})
	applyLadder(&book)
	if book.PreStep.Status != "past" || book.NextCard != "Freedom Flex" {
		t.Fatalf("pre-step = %+v, next = %q", book.PreStep, book.NextCard)
	}
	if book.Steps[1].Timing != "Apply 4+ months after opening Freedom Rise" {
		t.Fatalf("card 2 timing = %q", book.Steps[1].Timing)
	}
}
