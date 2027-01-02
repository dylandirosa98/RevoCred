package store

import (
	"context"
	"os"
	"strings"
	"testing"

	"github.com/jackc/pgx/v5/pgxpool"
)

// Migration 39 gives Venture X, The Platinum Card and Bilt Blue their own
// cell phone protection line without changing anything that is scored, and
// keeps each card's official Apply link live on the new catalog version.
func TestCellPhoneProtectionCatalogVersions(t *testing.T) {
	url := os.Getenv("REVOCRED_TEST_DATABASE_URL")
	if url == "" {
		t.Skip("run make database-test for disposable PostgreSQL tests")
	}
	if !strings.Contains(url, "@127.0.0.1:") || !strings.Contains(url, "/revocred_test?") {
		t.Fatal("integration tests require disposable loopback revocred_test database")
	}
	ctx := context.Background()
	admin, err := pgxpool.New(ctx, url)
	if err != nil {
		t.Fatal(err)
	}
	defer admin.Close()

	cards, err := NewPostgres(admin).ListCatalog(ctx)
	if err != nil {
		t.Fatal(err)
	}
	want := map[string]string{
		"venture-x":     "up to 2 claims and $1,600 per 12 months",
		"amex-platinum": "up to 2 approved claims per 12 months",
		"bilt-blue":     "$1,000 per 12 months",
	}
	seen := map[string]bool{}
	for _, card := range cards {
		var protection []string
		for _, benefit := range card.Benefits {
			if strings.Contains(strings.ToLower(benefit), "cell phone protection") {
				protection = append(protection, benefit)
			}
		}
		detail, listed := want[card.Slug]
		if !listed {
			continue
		}
		seen[card.Slug] = true
		if card.DatasetVersion < "conservative-2026-12-19-v1" {
			t.Errorf("%s dataset=%s", card.Slug, card.DatasetVersion)
		}
		if len(protection) != 1 || !strings.HasPrefix(protection[0], "Cell phone protection (insurance, not a credit): up to $800 per claim") ||
			!strings.Contains(protection[0], "$50 deductible") || !strings.Contains(protection[0], detail) {
			t.Errorf("%s protection lines=%q", card.Slug, protection)
		}
		if card.AnnualBenefitValue != 0 || card.FirstYearBonusCents != 0 {
			t.Errorf("%s protection gained modeled value: %d/%d", card.Slug, card.AnnualBenefitValue, card.FirstYearBonusCents)
		}
	}
	if len(seen) != len(want) {
		t.Fatalf("cards with new versions=%v", seen)
	}

	// Everything except benefits, summary and source matches the superseded
	// version, so recommendations and scores cannot move.
	rows, err := admin.Query(ctx, `
SELECT c.slug, n.annual_fee_cents = p.annual_fee_cents AND n.reward_rates = p.reward_rates
       AND n.transferable_points = p.transferable_points AND n.travel_scope = p.travel_scope
       AND n.minimum_credit_tier = p.minimum_credit_tier AND n.rewards_type = p.rewards_type
       AND n.best_use = p.best_use
       AND n.first_year_bonus_estimate_cents = p.first_year_bonus_estimate_cents
       AND n.annual_benefit_estimate_cents = p.annual_benefit_estimate_cents,
       jsonb_array_length(n.benefits) - jsonb_array_length(p.benefits),
       (SELECT count(*) FROM revocred.affiliate_offers o
        WHERE o.catalog_version_id = n.id AND o.kind = 'official'
          AND o.reviewed_by LIKE 'Republished for cell phone protection%')
FROM revocred.card_catalog_versions n
JOIN revocred.catalog_cards c ON c.id = n.catalog_card_id
JOIN LATERAL (
    SELECT * FROM revocred.card_catalog_versions p
    WHERE p.catalog_card_id = n.catalog_card_id AND p.created_at < n.created_at
    ORDER BY p.created_at DESC, p.id DESC LIMIT 1
) p ON true
WHERE n.dataset_version = 'conservative-2026-12-19-v1'
ORDER BY c.slug`)
	if err != nil {
		t.Fatal(err)
	}
	defer rows.Close()
	got := map[string][2]int64{}
	for rows.Next() {
		var slug string
		var same bool
		var added, liveOffers int64
		if err := rows.Scan(&slug, &same, &added, &liveOffers); err != nil {
			t.Fatal(err)
		}
		if !same {
			t.Errorf("%s scored terms changed", slug)
		}
		got[slug] = [2]int64{added, liveOffers}
	}
	if err := rows.Err(); err != nil {
		t.Fatal(err)
	}
	// Venture X's combined Global Entry line is split, not duplicated, so each
	// card gains exactly one line. The republished Apply link is pinned to the
	// new version (the integration test checks all 18 links are live; it may
	// retire them afterwards, so approval is not asserted here).
	for slug, counts := range got {
		if counts[0] != 1 || counts[1] != 1 {
			t.Errorf("%s added %d benefit lines, %d republished offers", slug, counts[0], counts[1])
		}
	}
	if len(got) != len(want) {
		t.Fatalf("versions=%v", got)
	}
}

// Migration 40 itemizes credits on five cards, adds the two missing category
// rates and the Blue Cash Everyday card, and keeps every Apply link live.
func TestCardDetailsCatalogVersions(t *testing.T) {
	url := os.Getenv("REVOCRED_TEST_DATABASE_URL")
	if url == "" {
		t.Skip("run make database-test for disposable PostgreSQL tests")
	}
	if !strings.Contains(url, "@127.0.0.1:") || !strings.Contains(url, "/revocred_test?") {
		t.Fatal("integration tests require disposable loopback revocred_test database")
	}
	ctx := context.Background()
	admin, err := pgxpool.New(ctx, url)
	if err != nil {
		t.Fatal(err)
	}
	defer admin.Close()
	cards, err := NewPostgres(admin).ListCatalog(ctx)
	if err != nil {
		t.Fatal(err)
	}
	type want struct {
		key     string
		rate    float64
		benefit string
	}
	wants := map[string]want{
		"amex-platinum":      {"flights", 5, "Up to $155 Walmart+ Credit per calendar year"},
		"venture-x":          {"other", 2, "10,000 anniversary bonus miles ($100) each year"},
		"sapphire-reserve":   {"flights", 4, "Up to $300 annual StubHub/viagogo credit"},
		"sapphire-preferred": {"streaming", 3, "Up to $120 Global Entry"},
		"strata-premier":     {"gas", 3, "$100 hotel credit once per calendar year"},
		"blue-cash-everyday": {"online_shopping", 3, "Up to $84 Disney Streaming Credit per year"},
	}
	for _, card := range cards {
		w, ok := wants[card.Slug]
		if !ok {
			continue
		}
		delete(wants, card.Slug)
		if card.DatasetVersion < "conservative-2027-01-01-v1" {
			t.Errorf("%s dataset=%s", card.Slug, card.DatasetVersion)
		}
		if card.RewardRates[w.key] != w.rate {
			t.Errorf("%s rates=%v", card.Slug, card.RewardRates)
		}
		if !strings.Contains(strings.Join(card.Benefits, "\n"), w.benefit) {
			t.Errorf("%s lacks %q", card.Slug, w.benefit)
		}
		var offers int
		if err := admin.QueryRow(ctx, `
SELECT count(*) FROM revocred.affiliate_offers o
JOIN revocred.card_catalog_versions v ON v.id = o.catalog_version_id
WHERE o.catalog_card_id = $1 AND v.dataset_version = 'conservative-2027-01-01-v1' AND o.kind = 'official'
  AND o.reviewed_by LIKE '%(migration 40)%'`, card.ID).Scan(&offers); err != nil {
			t.Fatal(err)
		}
		if offers != 1 {
			t.Errorf("%s republished offers=%d", card.Slug, offers)
		}
	}
	if len(wants) != 0 {
		t.Fatalf("cards missing from the catalog: %v", wants)
	}
}

// Migration 41 publishes plain, re-checked details for every catalog card and
// one official Apply link on each new version.
func TestPlainCardDetailsCatalogVersions(t *testing.T) {
	url := os.Getenv("REVOCRED_TEST_DATABASE_URL")
	if url == "" {
		t.Skip("run make database-test for disposable PostgreSQL tests")
	}
	if !strings.Contains(url, "@127.0.0.1:") || !strings.Contains(url, "/revocred_test?") {
		t.Fatal("integration tests require disposable loopback revocred_test database")
	}
	ctx := context.Background()
	admin, err := pgxpool.New(ctx, url)
	if err != nil {
		t.Fatal(err)
	}
	defer admin.Close()
	cards, err := NewPostgres(admin).ListCatalog(ctx)
	if err != nil {
		t.Fatal(err)
	}
	foreignFee := map[string]bool{"double-cash": true, "strata": true, "freedom-unlimited": true, "freedom-rise": true, "blue-cash-everyday": true}
	checked := 0
	for _, card := range cards {
		if card.DatasetVersion != "conservative-2027-01-02-v1" {
			continue
		}
		checked++
		text := strings.Join(card.Benefits, "\n")
		for _, internal := range []string{"Verify current terms", "ranking", "modeled", "multiplier", "audit"} {
			if strings.Contains(strings.ToLower(text+card.SourceDisclaimer+card.Summary), strings.ToLower(internal)) {
				t.Errorf("%s still shows internal wording %q", card.Slug, internal)
			}
		}
		if !strings.Contains(card.Benefits[0], "annual fee") {
			t.Errorf("%s first line=%q", card.Slug, card.Benefits[0])
		}
		if !strings.Contains(strings.ToLower(card.Benefits[0]), "foreign transaction fee") {
			t.Errorf("%s does not state its foreign transaction fee", card.Slug)
		}
		if foreignFee[card.Slug] == strings.Contains(card.Benefits[0], "no foreign") {
			t.Errorf("%s foreign fee=%q", card.Slug, card.Benefits[0])
		}
		if !strings.Contains(card.SourceDisclaimer, "January 2, 2027") || !strings.HasPrefix(card.SourceURL, "https://") {
			t.Errorf("%s source=%q %q", card.Slug, card.SourceURL, card.SourceDisclaimer)
		}
		var offers int
		if err := admin.QueryRow(ctx, `
SELECT count(*) FROM revocred.affiliate_offers o
JOIN revocred.card_catalog_versions v ON v.id = o.catalog_version_id
WHERE o.catalog_card_id = $1 AND v.dataset_version = $2 AND o.kind = 'official'
  AND o.ends_at = '2027-07-01' AND o.destination_url = $3`, card.ID, card.DatasetVersion, card.SourceURL).Scan(&offers); err != nil {
			t.Fatal(err)
		}
		if offers != 1 {
			t.Errorf("%s official links=%d", card.Slug, offers)
		}
	}
	if checked != 19 {
		t.Fatalf("cards with plain details=%d", checked)
	}
	var unmirrored int
	if err := admin.QueryRow(ctx, `
SELECT count(*) FROM revocred.catalog_cards c
JOIN revocred.card_catalog_versions v ON v.catalog_card_id = c.id AND v.dataset_version = 'conservative-2027-01-02-v1'
WHERE NOT EXISTS (
    SELECT 1 FROM revocred.card_reference_index r
    WHERE lower(r.name) = lower(c.name) AND lower(r.issuer) = lower(c.issuer)
      AND r.terms_status = 'verified' AND r.reward_rates = v.reward_rates
      AND r.annual_fee_cents = v.annual_fee_cents AND r.source_captured_on = '2027-01-02')`).Scan(&unmirrored); err != nil {
		t.Fatal(err)
	}
	if unmirrored != 0 {
		t.Errorf("%d catalog cards are not mirrored in the search index", unmirrored)
	}
}
