package strategy

import (
	"slices"
	"strings"
	"testing"
)

func stepNames(p Playbook) []string {
	names := make([]string, 0, len(p.Steps))
	for _, step := range p.Steps {
		names = append(names, step.Name)
	}
	return names
}

func month(step PlaybookStep) int {
	if step.EarliestMonth == nil {
		return -1
	}
	return *step.EarliestMonth
}

func TestBuildEveryLadderInApplicationOrder(t *testing.T) {
	for _, code := range Codes {
		definition, _ := DefinitionFor(code)
		got := Build(string(code), nil, nil)
		if got.Code != code || got.Title == "" {
			t.Fatalf("%s: code/title = %q/%q", code, got.Code, got.Title)
		}
		if !slices.Equal(stepNames(got), definition.Cards) {
			t.Fatalf("%s steps = %v, want %v", code, stepNames(got), definition.Cards)
		}
		for i, step := range got.Steps {
			if step.Position != i+1 {
				t.Errorf("%s step %d position = %d", code, i, step.Position)
			}
			wantStatus := "later"
			if i == 0 {
				wantStatus = "next"
			}
			if step.Status != wantStatus {
				t.Errorf("%s step %s status = %q, want %q", code, step.Name, step.Status, wantStatus)
			}
		}
		if got.NextCard != definition.Cards[0] {
			t.Errorf("%s next card = %q", code, got.NextCard)
		}
		if (definition.PreStep != "") != (got.PreStep != nil) {
			t.Errorf("%s pre-step presence mismatch: %+v", code, got.PreStep)
		}
		if len(got.CategoryGuide) == 0 {
			t.Errorf("%s has no category guide", code)
		}
	}
}

func TestBeginnerLaddersStartWithChaseCheckingPreStep(t *testing.T) {
	for _, code := range []Code{S10, S11, S12, S13} {
		got := Build(string(code), nil, nil)
		if got.PreStep == nil || got.PreStep.Name != ChaseChecking || got.PreStep.Status != "first" {
			t.Fatalf("%s pre-step = %+v", code, got.PreStep)
		}
		if !strings.Contains(got.PreStep.Action, "Chase checking account first") || !strings.Contains(got.PreStep.Note, "not a credit card") {
			t.Fatalf("%s pre-step must say it is a bank account first: %+v", code, got.PreStep)
		}
		if got.NextCard != "Freedom Rise" {
			t.Fatalf("%s: the checking account must never be the next card, got %q", code, got.NextCard)
		}
		if !strings.Contains(got.Steps[0].TimingNote, "checking account first") {
			t.Fatalf("%s card 1 timing must mention the checking step: %q", code, got.Steps[0].TimingNote)
		}
		held := Build(string(code), []string{"Chase Freedom Rise"}, nil)
		if held.PreStep.Status != "past" {
			t.Fatalf("%s pre-step should be past once card 1 is held: %+v", code, held.PreStep)
		}
	}
	for _, code := range []Code{S14, S15, S16, S17} {
		if got := Build(string(code), nil, nil); got.PreStep != nil {
			t.Fatalf("%s is not a beginner ladder but has pre-step %+v", code, got.PreStep)
		}
	}
}

func TestHousingAddsBiltBlueToEveryLadder(t *testing.T) {
	for _, code := range Codes {
		definition, _ := DefinitionFor(code)
		for _, housing := range []int64{0, 99} {
			got := Build(string(code), nil, &Preferences{HousingCents: housing})
			if slices.Contains(stepNames(got), BiltBlue) {
				t.Fatalf("%s with $%.2f housing must not include Bilt Blue", code, float64(housing)/100)
			}
		}
		for _, housing := range []int64{100, 250_000, 100_000_000} {
			got := Build(string(code), nil, &Preferences{HousingCents: housing})
			want := append(append([]string{}, definition.Cards...), BiltBlue)
			if !slices.Equal(stepNames(got), want) {
				t.Fatalf("%s with housing %d = %v, want %v", code, housing, stepNames(got), want)
			}
			bilt := got.Steps[len(got.Steps)-1]
			if bilt.AddedFor != "housing" || bilt.Position != len(want) || bilt.MinMonthsAfterPrevious != LaterGapMonths {
				t.Fatalf("%s Bilt step = %+v", code, bilt)
			}
		}
	}
	if IncludesBilt(nil) {
		t.Fatal("no answers must not add Bilt Blue")
	}
}

func TestSpendingAmountsDoNotChangeTheLadder(t *testing.T) {
	// Only the housing threshold matters; every amount above it, and every
	// other answer that is not a factoring question, yields the same plan.
	base := Build(string(S17), []string{"Freedom Flex"}, &Preferences{CreditTier: "good", Goal: GoalTravel, TravelFocus: TravelBoth, HousingCents: 100})
	for _, housing := range []int64{101, 180_000, 99_999_999} {
		other := Build(string(S17), []string{"Freedom Flex"}, &Preferences{CreditTier: "excellent", Goal: GoalTravel, TravelFocus: TravelBoth, HousingCents: housing})
		if !slices.Equal(stepNames(base), stepNames(other)) || base.NextCard != other.NextCard {
			t.Fatalf("housing %d changed the ladder: %v vs %v", housing, stepNames(base), stepNames(other))
		}
		for i := range base.Steps {
			if base.Steps[i].Status != other.Steps[i].Status || base.Steps[i].Timing != other.Steps[i].Timing {
				t.Fatalf("housing %d changed step %d: %+v vs %+v", housing, i, base.Steps[i], other.Steps[i])
			}
		}
	}
}

func TestScheduleSpacesFourThenSixMonths(t *testing.T) {
	got := Build(string(S13), nil, &Preferences{HousingCents: 150_000})
	// Freedom Rise, Freedom Flex, Double Cash, Sapphire Reserve, Strata Premier, Bilt Blue.
	wantMonths := []int{0, 4, 10, 16, 22, 28}
	wantGaps := []int{0, 4, 6, 6, 6, 6}
	for i, step := range got.Steps {
		if month(step) != wantMonths[i] || step.MinMonthsAfterPrevious != wantGaps[i] {
			t.Fatalf("step %d %s month/gap = %d/%d, want %d/%d", i, step.Name, month(step), step.MinMonthsAfterPrevious, wantMonths[i], wantGaps[i])
		}
	}
	if got.Steps[0].Timing != "Apply first" {
		t.Fatalf("card 1 timing = %q", got.Steps[0].Timing)
	}
	if got.Steps[1].Timing != "Month 4: 4+ months after Freedom Rise" || got.Steps[1].AfterCard != "Freedom Rise" {
		t.Fatalf("card 2 timing = %q after %q", got.Steps[1].Timing, got.Steps[1].AfterCard)
	}
	if got.Steps[2].Timing != "Month 10: 6+ months after Freedom Flex" {
		t.Fatalf("card 3 timing = %q", got.Steps[2].Timing)
	}
	if got.Steps[5].Timing != "Month 28: 6+ months after Strata Premier" {
		t.Fatalf("Bilt timing = %q", got.Steps[5].Timing)
	}
	for _, step := range got.Steps[1:] {
		if !strings.Contains(step.TimingNote, "An estimate") {
			t.Fatalf("later timing must be a relative estimate, not a date: %+v", step)
		}
	}
}

func TestScheduleCountsWaitFromTheCardYouAlreadyHold(t *testing.T) {
	// Card 1 held: card 2 waits 4 months from opening card 1.
	got := Build(string(S14), []string{"Citi Double Cash"}, nil)
	if got.Steps[0].Status != "have" || got.Steps[1].Status != "next" {
		t.Fatalf("statuses = %+v", got.Steps)
	}
	next := got.Steps[1]
	if next.Timing != "Apply 4+ months after opening Citi Double Cash" || next.AfterCard != "Citi Double Cash" || month(next) != 0 {
		t.Fatalf("next = %+v", next)
	}
	if !strings.Contains(next.TimingNote, "does not know when you opened it") {
		t.Fatalf("next timing must disclose unknown opening dates: %q", next.TimingNote)
	}
	if got.Steps[2].Timing != "Month 6: 6+ months after Freedom Flex" {
		t.Fatalf("card 3 timing = %q", got.Steps[2].Timing)
	}

	// Cards 1 and 3 held: card 2 is next (6-month spacing applies from card 3
	// onward), and card 4 waits 6 months after the card 2 application.
	gapped := Build(string(S17), []string{"Double Cash", "Strata Premier"}, nil)
	if gapped.NextCard != "Freedom Flex" {
		t.Fatalf("next = %q", gapped.NextCard)
	}
	if gapped.Steps[1].Timing != "Apply 4+ months after opening Double Cash" {
		t.Fatalf("card 2 timing = %q", gapped.Steps[1].Timing)
	}
	if gapped.Steps[3].Timing != "Month 6: 6+ months after Freedom Flex" || gapped.Steps[3].AfterCard != "Freedom Flex" {
		t.Fatalf("card 4 = %+v", gapped.Steps[3])
	}
}

func TestCardOneWaitsAfterALaterCardAlreadyHeld(t *testing.T) {
	// S14: Double Cash, Freedom Flex, ... Only card 2 is held.
	got := Build(string(S14), []string{"Freedom Flex"}, nil)
	next := got.Steps[0]
	if next.Status != "next" || next.AfterCard != "Freedom Flex" || next.Timing != "Apply 4+ months after opening Freedom Flex" {
		t.Fatalf("card 1 ignores the card already opened: %+v", next)
	}
}

func TestScheduleDoesNotTurnCoveredOrUnavailableRolesIntoApplications(t *testing.T) {
	p := Playbook{Steps: []PlaybookStep{
		{Name: "Owned substitute", Status: "have", Position: 1},
		{Name: "Filtered card", Status: "unavailable", Position: 2},
		{Name: "Next", Status: "next", Position: 3},
		{Name: "Future", Status: "later", Position: 4},
	}}
	Schedule(&p)
	if p.Steps[0].Timing != "Already covered" || p.Steps[1].Timing != "Do not apply now" {
		t.Fatalf("non-applications got application timing: %+v", p.Steps)
	}
	if p.Steps[0].EarliestMonth != nil || p.Steps[1].EarliestMonth != nil {
		t.Fatal("non-applications must not get a plan month")
	}
	if month(p.Steps[2]) != 0 || month(p.Steps[3]) != 6 {
		t.Fatalf("months = %d, %d", month(p.Steps[2]), month(p.Steps[3]))
	}
	p.Steps[2].Status = "have"
	Schedule(&p)
	if p.Steps[2].Timing != "Already covered" || p.Steps[2].EarliestMonth != nil {
		t.Fatal("stale application timing survived ownership change")
	}
}

func TestBuildPlaybookMarksOwnedCardsAndNextApply(t *testing.T) {
	got := Build(string(S16), []string{"Chase Freedom Unlimited", "Amex Gold"}, nil)
	if len(got.Steps) != 3 {
		t.Fatalf("steps = %d", len(got.Steps))
	}
	if got.Steps[0].Status != "have" || got.Steps[0].Name != "Freedom Unlimited" || got.Steps[0].CoveredBy != "Chase Freedom Unlimited" {
		t.Fatalf("first step = %+v", got.Steps[0])
	}
	if got.Steps[0].Note != "" {
		t.Fatalf("an issuer prefix is not a substitute: %q", got.Steps[0].Note)
	}
	if got.Steps[1].Status != "next" || got.NextCard != "Freedom Flex" || got.Steps[2].Status != "later" {
		t.Fatalf("steps = %+v", got.Steps)
	}
	if len(got.Unused) != 1 || got.Unused[0].Name != "Amex Gold" || got.Unused[0].Action != "avoid_for_this_strategy" {
		t.Fatalf("unused = %+v", got.Unused)
	}
}

func TestStrataAndStrataPremierAreDifferentProducts(t *testing.T) {
	got := Build(string(S15), []string{"Citi Strata"}, nil)
	if got.Steps[1].Name != "Strata Premier" || got.Steps[1].Status == "have" {
		t.Fatalf("Strata must not cover Strata Premier: %+v", got.Steps[1])
	}
	premier := Build(string(S14), []string{"Citi Strata Premier"}, nil)
	if premier.Steps[2].Name != "Strata" || premier.Steps[2].Status == "have" {
		t.Fatalf("Strata Premier must not cover Strata: %+v", premier.Steps[2])
	}
}

func TestAnyBiltCardCoversTheHousingRole(t *testing.T) {
	got := Build(string(S15), []string{"Bilt Obsidian Card"}, &Preferences{HousingCents: 200_000})
	last := got.Steps[len(got.Steps)-1]
	if last.Name != BiltBlue || last.Status != "have" || last.CoveredBy != "Bilt Obsidian Card" {
		t.Fatalf("Bilt step = %+v", last)
	}
}

func TestBuildPlaybookAlternativesAreNearbyLadders(t *testing.T) {
	for _, code := range Codes {
		got := Build(string(code), nil, nil)
		if len(got.Alternatives) != 2 {
			t.Fatalf("%s alternatives = %+v", code, got.Alternatives)
		}
		for _, alt := range got.Alternatives {
			if alt.Code == code {
				t.Fatalf("%s lists itself as an alternative", code)
			}
			if _, ok := DefinitionFor(alt.Code); !ok || alt.Reason == "" {
				t.Fatalf("%s bad alternative %+v", code, alt)
			}
		}
	}
}

func TestBuildPlaybookUnknownOrRetiredCodeIsEmpty(t *testing.T) {
	for _, code := range []string{"nope", "S04"} {
		got := Build(code, []string{"Freedom Unlimited"}, nil)
		if got.Code != "" || len(got.Steps) != 0 || got.PreStep != nil {
			t.Fatalf("%s: got %+v", code, got)
		}
	}
}

// Many banks sell a "Gold" or "Platinum" card. Only American Express's own may
// cover those roles, whatever the member owns.
func TestOtherBanksCardsDoNotCoverAPlanRole(t *testing.T) {
	for _, held := range []struct{ issuer, name, covers string }{
		{"American Express", "Amex Gold", "Amex Gold"},
		{"American Express", "American Express® Gold Card", "Amex Gold"},
		{"Amex", "Gold", "Amex Gold"},
		{"American Express", "The Platinum Card®", "Platinum"},
		{"American Express", "Platinum", "Platinum"},
		{"American Express", "Business Platinum Card®", "Platinum"},
		{"", "Platinum", "Platinum"},
		{"Chase", "Chase Freedom Rise Credit Card", "Freedom Rise"},
		{"American Express", "Delta SkyMiles Gold", ""},
		{"American Express", "Delta SkyMiles Platinum Business American Express Card", ""},
		{"Coastal Community Bank", "Robinhood Gold Card", ""},
		{"PenFed Credit Union", "PenFed Gold Visa® Card", ""},
		{"Capital One", "Platinum", ""},
		{"Capital One", "Platinum Secured", ""},
		{"Citi", "AAdvantage Platinum Select", ""},
		{"Some Bank", "Gold", ""},
		{"Citi", "Strata", "Strata"},
		{"Citibank", "Citi Strata℠ Card", "Strata"},
		{"Member entered", "Strata", ""},
		{"Capital One", "Capital One Savor Cash Rewards", "Savor"},
		{"Some Bank", "Savor", ""},
		{"Enterprise Bank", "Enterprise Bank Visa", ""},
		{"Sunrise Credit Union", "Sunrise Credit Union Visa", ""},
	} {
		name := HeldName(held.issuer, held.name)
		for _, role := range []string{"Amex Gold", "Platinum", "Freedom Rise", "Strata", "Savor"} {
			match, _ := matchWallet(role, []string{name})
			if covered := match != ""; covered != (role == held.covers) {
				t.Errorf("%s %q as %q: covers %s = %v", held.issuer, held.name, name, role, covered)
			}
		}
	}
	if got := HeldName("Capital One", "Platinum"); got != "Capital One Platinum" {
		t.Errorf("name shown for another bank's Platinum: %q", got)
	}
}
