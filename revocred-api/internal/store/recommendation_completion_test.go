package store

import (
	"context"
	"encoding/json"
	"reflect"
	"sync"
	"testing"

	"github.com/jackc/pgx/v5/pgxpool"
	"github.com/revocred/revocred-api/internal/domain"
	"github.com/revocred/revocred-api/internal/recommendation"
)

func testRecommendationCompletion(t *testing.T, ctx context.Context, admin *pgxpool.Pool, repo *Postgres, cards []domain.CatalogCard) {
	const user = "33333333-3333-4333-8333-333333333327"
	const discover = "20000000-0000-4000-8000-000000000021"
	const double = "20000000-0000-4000-8000-000000000018"
	const flex = "20000000-0000-4000-8000-000000000010"
	const strata = "20000000-0000-4000-8000-000000000019"
	if _, err := admin.Exec(ctx, `INSERT INTO auth.users(id,email) VALUES ($1,'completion@example.test')`, user); err != nil {
		t.Fatal(err)
	}
	if _, err := repo.CreateWalletCard(ctx, user, domain.CreateWalletCard{CatalogCardID: discover, Status: "active"}); err != nil {
		t.Fatal(err)
	}
	// Established credit + cash back is the S14 ladder: Double Cash > Freedom
	// Flex > Strata. The modeled ranking plays no part in the next card.
	input := domain.RecommendationInput{MonthlyCategorySpend: map[string]int64{"other": 100000}, FeeToleranceCents: 0, TravelScope: "none", RewardsGoal: "cash_back", CreditTier: "good", ExistingCardIDs: []string{discover}}
	result := recommendation.New().Recommend(input, cards)
	result.StrategyCode = onboardingStrategy(input)
	if result.StrategyCode != "S14" {
		t.Fatalf("strategy = %q", result.StrategyCode)
	}
	if _, err := repo.SaveRecommendation(ctx, user, input, result); err != nil {
		t.Fatal(err)
	}
	var source, target string
	if err := admin.QueryRow(ctx, `SELECT source FROM revocred.issued_recommendations WHERE user_id=$1 AND strategy_code='S14' AND catalog_card_id=$2`, user, double).Scan(&source); err != nil || source != "saved_next" {
		t.Fatalf("saved issuance source=%s: %v", source, err)
	}
	if err := admin.QueryRow(ctx, `SELECT next_application_target FROM revocred.profiles WHERE user_id=$1`, user).Scan(&target); err != nil || target != "Double Cash" {
		t.Fatalf("saved next target=%q: %v", target, err)
	}
	if _, err := repo.CreateWalletCard(ctx, user, domain.CreateWalletCard{CatalogCardID: double, Status: "active"}); err != nil {
		t.Fatal(err)
	}
	data, err := repo.Bootstrap(ctx, user)
	if err != nil {
		t.Fatal(err)
	}
	assertCompletedRecommendation(t, data, double, true)
	assertCompletedRecommendation(t, data, discover, false)
	if data.Playbook.NextCard != "Freedom Flex" {
		t.Fatalf("next=%s", data.Playbook.NextCard)
	}
	for _, step := range data.Playbook.Steps {
		if step.Name == "Freedom Flex" && (step.CardID != flex || step.Timing != "Apply 4+ months after opening Double Cash") {
			t.Fatalf("card 2 = %+v", step)
		}
		if step.Name == "Strata" && step.Timing != "Month 6: 6+ months after Freedom Flex" {
			t.Fatalf("card 3 = %+v", step)
		}
	}
	storedBefore, _ := repo.latestRecommendation(ctx, user)
	baseline, _ := json.Marshal(storedBefore)
	var group sync.WaitGroup
	errors := make(chan error, 8)
	for i := 0; i < 8; i++ {
		group.Add(1)
		go func() { defer group.Done(); _, err := repo.Bootstrap(ctx, user); errors <- err }()
	}
	group.Wait()
	close(errors)
	for err := range errors {
		if err != nil {
			t.Fatal(err)
		}
	}
	storedAfter, _ := repo.latestRecommendation(ctx, user)
	after, _ := json.Marshal(storedAfter)
	if string(baseline) != string(after) {
		t.Fatal("Bootstrap rewrote immutable recommendation history")
	}
	var count int
	if err = admin.QueryRow(ctx, `SELECT count(*) FROM revocred.issued_recommendations WHERE user_id=$1 AND catalog_card_id=$2`, user, flex).Scan(&count); err != nil || count != 1 {
		t.Fatalf("duplicate issuance count=%d: %v", count, err)
	}
	if err = admin.QueryRow(ctx, `SELECT source FROM revocred.issued_recommendations WHERE user_id=$1 AND strategy_code='S14' AND catalog_card_id=$2`, user, flex).Scan(&source); err != nil || source != "bootstrap_next" {
		t.Fatalf("dynamic issuance source=%s: %v", source, err)
	}
	// Completion evidence must survive deletion of rolling rank snapshots.
	for i := 0; i < 101; i++ {
		if _, err = repo.SaveRecommendation(ctx, user, input, result); err != nil {
			t.Fatal(err)
		}
	}
	data, err = repo.Bootstrap(ctx, user)
	if err != nil {
		t.Fatal(err)
	}
	assertCompletedRecommendation(t, data, double, true)
	if err = admin.QueryRow(ctx, `SELECT count(*) FROM revocred.recommendation_runs WHERE user_id=$1`, user).Scan(&count); err != nil || count != 100 {
		t.Fatalf("run retention=%d: %v", count, err)
	}
	if err = admin.QueryRow(ctx, `SELECT count(*) FROM revocred.issued_recommendations WHERE user_id=$1 AND source_run_id IS NULL`, user).Scan(&count); err != nil || count < 1 {
		t.Fatalf("trimmed source removed durable evidence: %v", err)
	}

	// Spending amounts never change the ladder: a very different spend saves
	// the same strategy and the same next card.
	input.MonthlyCategorySpend = map[string]int64{"gas": 900000, "dining": 1, "travel": 20000, "groceries": 750000, "streaming": 20000}
	input.ExistingCardIDs = []string{discover, double}
	result = recommendation.New().Recommend(input, cards)
	result.StrategyCode = onboardingStrategy(input)
	if _, err = repo.SaveRecommendation(ctx, user, input, result); err != nil {
		t.Fatal(err)
	}
	data, err = repo.Bootstrap(ctx, user)
	if err != nil {
		t.Fatal(err)
	}
	if data.Profile.CreditCardStrategy != "S14" || data.Playbook.NextCard != "Freedom Flex" {
		t.Fatalf("spending changed the plan: %s next=%s", data.Profile.CreditCardStrategy, data.Playbook.NextCard)
	}
	if _, err = repo.CreateWalletCard(ctx, user, domain.CreateWalletCard{CatalogCardID: flex, Status: "active"}); err != nil {
		t.Fatal(err)
	}
	data, err = repo.Bootstrap(ctx, user)
	if err != nil {
		t.Fatal(err)
	}
	assertCompletedRecommendation(t, data, flex, true)
	if data.Playbook.NextCard != "Strata" {
		t.Fatalf("fixture next=%s", data.Playbook.NextCard)
	}
	added, err := repo.CreateWalletCard(ctx, user, domain.CreateWalletCard{CatalogCardID: strata, Status: "active"})
	if err != nil {
		t.Fatal(err)
	}
	data, err = repo.Bootstrap(ctx, user)
	if err != nil {
		t.Fatal(err)
	}
	for _, id := range []string{double, flex, strata} {
		assertCompletedRecommendation(t, data, id, true)
	}
	if data.Playbook.NextCard != "" {
		t.Fatalf("finished ladder invented another card: %s", data.Playbook.NextCard)
	}
	current := recommendation.New().Recommend(*data.LatestQuestionnaire, cards)
	if !reflect.DeepEqual(current.Items, data.LatestRecommendations.Items) || !reflect.DeepEqual(current.Exclusions, data.LatestRecommendations.Exclusions) {
		t.Fatal("completion changed recommendation ranking")
	}
	if err = repo.DeleteWalletCard(ctx, user, added.ID); err != nil {
		t.Fatal(err)
	}
	if _, err = repo.CreateCustomCard(ctx, user, domain.CreateCustomCard{Name: "Strata", Issuer: "Member entered", Network: "Visa", TravelScope: "none", RewardsType: "cash_back", MinimumCreditTier: "good", TermsUnknown: true}); err != nil {
		t.Fatal(err)
	}
	data, err = repo.Bootstrap(ctx, user)
	if err != nil {
		t.Fatal(err)
	}
	assertCompletedRecommendation(t, data, strata, false)
	for _, step := range data.Playbook.Steps {
		if step.Status == "next" && step.Name == "Strata" && step.CardID != strata {
			t.Fatal("same-name custom product replaced the canonical next card")
		}
	}
	if _, err = repo.CreateWalletCard(ctx, user, domain.CreateWalletCard{CatalogCardID: strata, Status: "active"}); err != nil {
		t.Fatal(err)
	}
	data, err = repo.Bootstrap(ctx, user)
	if err != nil {
		t.Fatal(err)
	}
	assertCompletedRecommendation(t, data, strata, true)
	// Completions belong to the ladder that issued them.
	if _, err = admin.Exec(ctx, `UPDATE revocred.profiles SET credit_card_strategy='S17' WHERE user_id=$1`, user); err != nil {
		t.Fatal(err)
	}
	data, err = repo.Bootstrap(ctx, user)
	if err != nil {
		t.Fatal(err)
	}
	for _, id := range []string{double, flex, strata} {
		assertCompletedRecommendation(t, data, id, false)
	}
	if data.Playbook.NextCard != "Strata Premier" {
		t.Fatalf("S17 next=%s", data.Playbook.NextCard)
	}
	// A profile still on a retired matrix code is re-derived from its latest
	// answers instead of losing its playbook.
	if _, err = admin.Exec(ctx, `UPDATE revocred.profiles SET credit_card_strategy='S03' WHERE user_id=$1`, user); err != nil {
		t.Fatal(err)
	}
	data, err = repo.Bootstrap(ctx, user)
	if err != nil {
		t.Fatal(err)
	}
	if data.Profile.CreditCardStrategy != "S14" || data.Playbook == nil || data.Playbook.Code != "S14" {
		t.Fatalf("legacy profile was not re-derived: %+v", data.Profile)
	}
	assertCompletedRecommendation(t, data, double, true)

	// Housing of $1 or more adds Bilt Blue to the end of the ladder.
	input.MonthlyCategorySpend["housing"] = 100
	result = recommendation.New().Recommend(input, cards)
	result.StrategyCode = onboardingStrategy(input)
	if _, err = repo.SaveRecommendation(ctx, user, input, result); err != nil {
		t.Fatal(err)
	}
	data, err = repo.Bootstrap(ctx, user)
	if err != nil {
		t.Fatal(err)
	}
	last := data.Playbook.Steps[len(data.Playbook.Steps)-1]
	if data.Playbook.NextCard != "Bilt Blue" || last.Name != "Bilt Blue" || last.CardID != "20000000-0000-4000-8000-000000000024" || last.Status != "next" {
		t.Fatalf("Bilt step = %+v next=%s", last, data.Playbook.NextCard)
	}
	if last.Timing != "Apply 6+ months after opening Strata" {
		t.Fatalf("Bilt timing = %q", last.Timing)
	}

	const other = "44444444-4444-4444-8444-444444444427"
	if _, err = admin.Exec(ctx, `INSERT INTO auth.users(id,email) VALUES ($1,'completion-other@example.test')`, other); err != nil {
		t.Fatal(err)
	}
	if _, err = repo.CreateWalletCard(ctx, other, domain.CreateWalletCard{CatalogCardID: double, Status: "active"}); err != nil {
		t.Fatal(err)
	}
	otherInput := domain.RecommendationInput{MonthlyCategorySpend: map[string]int64{"other": 100000}, CreditTier: "good", RewardsGoal: "cash_back", TravelScope: "none", ExistingCardIDs: []string{double}}
	for _, card := range cards {
		if card.ID == double {
			otherInput.OwnedCards = append(otherInput.OwnedCards, card)
		}
	}
	otherResult := recommendation.New().Recommend(otherInput, cards)
	otherResult.StrategyCode = onboardingStrategy(otherInput)
	if _, err = repo.SaveRecommendation(ctx, other, otherInput, otherResult); err != nil {
		t.Fatal(err)
	}
	otherData, err := repo.Bootstrap(ctx, other)
	if err != nil {
		t.Fatal(err)
	}
	assertCompletedRecommendation(t, otherData, double, false)
	export, err := repo.ExportAccount(ctx, user)
	if err != nil {
		t.Fatal(err)
	}
	var evidence []map[string]any
	if err = json.Unmarshal(export["issued_recommendations"], &evidence); err != nil || len(evidence) < 3 {
		t.Fatalf("export omitted history: %v", err)
	}
	otherExport, err := repo.ExportAccount(ctx, other)
	if err != nil {
		t.Fatal(err)
	}
	var otherEvidence []map[string]any
	if err = json.Unmarshal(otherExport["issued_recommendations"], &otherEvidence); err != nil {
		t.Fatal(err)
	}
	for _, row := range otherEvidence {
		if row["user_id"] == user {
			t.Fatal("account history leaked")
		}
	}
	if err = repo.DeleteAccount(ctx, user); err != nil {
		t.Fatal(err)
	}
	if err = admin.QueryRow(ctx, `SELECT count(*) FROM revocred.issued_recommendations WHERE user_id=$1`, user).Scan(&count); err != nil || count != 0 {
		t.Fatalf("delete retained provenance: %v", err)
	}
	if err = repo.DeleteAccount(ctx, other); err != nil {
		t.Fatal(err)
	}
}

func assertCompletedRecommendation(t *testing.T, data domain.Bootstrap, id string, want bool) {
	t.Helper()
	count := 0
	for _, step := range data.Playbook.Steps {
		if step.CompletedRecommendation && step.CardID == id {
			count++
			if step.Status != "have" || step.Timing != "Completed recommendation" {
				t.Fatalf("invalid completion: %+v", step)
			}
			if step.CompletedOrder < 1 {
				t.Fatal("completed recommendation has no stable completion order")
			}
		}
	}
	expected := 0
	if want {
		expected = 1
	}
	if count != expected {
		t.Fatalf("completed %s count=%d want=%d: %+v", id, count, expected, data.Playbook.Steps)
	}
}
