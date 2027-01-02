package chat

import (
	"encoding/json"
	"github.com/revocred/revocred-api/internal/carddata"
	"github.com/revocred/revocred-api/internal/domain"
	"strings"
	"testing"
	"time"
)

// The older public snapshot behind a catalog card can contradict the issuer
// terms RevoCred checked, so neither clients nor the AI ever receive it.
func TestCatalogCardsNeverExposeTheCommunitySnapshot(t *testing.T) {
	c := domain.CatalogCard{ID: "card", Name: "Test Card", RewardRates: map[string]float64{"other": 1}, Benefits: []string{"Issuer terms"}, CommunityData: &carddata.Details{ID: "external", RewardRates: []string{"8x expired offer"}, Benefits: []string{"Old hotel credit"}}}
	wallet := Snapshot(Context{Wallet: []domain.WalletCard{{Status: "active", Card: &c}}})
	catalog := Snapshot(Context{Catalog: []domain.CatalogCard{c}})
	for name, value := range map[string]any{"card": c, "wallet": wallet.Wallet, "catalog": catalog.Catalog} {
		raw, err := json.Marshal(value)
		if err != nil {
			t.Fatal(err)
		}
		if strings.Contains(string(raw), "expired offer") || strings.Contains(string(raw), "Old hotel credit") || strings.Contains(string(raw), "community") {
			t.Errorf("%s exposes the community snapshot: %s", name, raw)
		}
		if !strings.Contains(string(raw), "Issuer terms") {
			t.Errorf("%s lost the issuer terms: %s", name, raw)
		}
	}
	if wallet.Wallet[0]["base_rate"] != float64(1) {
		t.Fatal("issuer base rate missing")
	}
}

func TestWalletCommunityScoringFactsIncludeSourceAndCaptureDate(t *testing.T) {
	c := domain.CatalogCard{ID: "owned", Name: "Autograph", RewardRates: map[string]float64{"other": 1, "dining": 3}, TermsSource: domain.TermsSourceCommunity,
		CommunityTerms: &carddata.Terms{SourceName: carddata.TermsSourceName, CapturedAt: time.Date(2026, 11, 9, 0, 0, 0, 0, time.UTC), LastVerified: "2026-10-22", NotScored: []carddata.TermsRule{{Label: "Portal", Rate: 5, Reason: "portal-only"}}}}
	facts := Snapshot(Context{Wallet: []domain.WalletCard{{Status: "active", Card: &c}}})
	source, ok := facts.Wallet[0]["terms_source"].(map[string]any)
	if !ok || source["captured_on"] != "2026-11-09" || !strings.Contains(source["source"].(string), "community") || len(source["rates_not_counted"].([]string)) != 1 {
		t.Fatalf("missing community provenance: %+v", facts.Wallet)
	}
	if facts.Wallet[0]["base_rate"] != float64(1) {
		t.Fatal("mapped base missing")
	}
}

func TestPurchaseFactsRankCashValueAndPreserveNominalLabels(t *testing.T) {
	hotel := domain.CatalogCard{Name: "Hilton", PointValueCents: .5, TransferablePoints: true, RewardRates: map[string]float64{"other": 3, "dining": 5}}
	gold := domain.CatalogCard{Name: "Gold", RewardRates: map[string]float64{"other": 1, "dining": 4}}
	wallet := []domain.WalletCard{{Status: "active", Card: &hotel}, {Status: "active", Card: &gold}}
	for _, category := range purchaseRankings(wallet) {
		if category.Category != "dining" {
			continue
		}
		if category.Options[0].Card != "Gold" {
			t.Fatalf("ranking = %+v", category)
		}
		h := category.Options[1]
		if h.ModeledValuePer100USD != 2.5 || h.EarnLabel != "5 points per dollar" {
			t.Fatalf("hotel fact = %+v", h)
		}
	}
	facts := Snapshot(Context{Wallet: wallet})
	if facts.Wallet[0]["point_value_cents"] != .5 || facts.Wallet[0]["base_rate"] != float64(3) {
		t.Fatalf("wallet facts = %+v", facts.Wallet)
	}
}
