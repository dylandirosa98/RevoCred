package purchaseguide

import (
	"testing"

	"github.com/revocred/revocred-api/internal/domain"
)

// The client's own wallet (December 2026 feedback): Amex Gold, Citi Double
// Cash, Chase Freedom Flex and Discover it Cash Back, on the bound issuer
// snapshots. Each Home category must pick the card that really earns most
// there, and say when that is only a catch-all rate.
func everydayWallet(t *testing.T) []domain.WalletCard {
	t.Helper()
	return []domain.WalletCard{
		sourceCard(t, "us-amex-gold"), sourceCard(t, "us-citi-double-cash"),
		sourceCard(t, "us-chase-freedom-flex"), sourceCard(t, "us-discover-it-cash-back"),
	}
}

func TestEverydayWalletPicksPerHomeCategory(t *testing.T) {
	type pick struct {
		card string
		rate float64
		base bool
	}
	gold, double, flex := "us-amex-gold", "us-citi-double-cash", "us-chase-freedom-flex"
	want := map[string]pick{
		"dining":             {gold, 4, false},
		"groceries":          {gold, 4, false},
		"travel":             {double, 2, true},
		"gas":                {double, 2, true},
		"transit":            {double, 2, true},
		"online-shopping":    {double, 2, true},
		"streaming":          {double, 2, true},
		"entertainment":      {double, 2, true},
		"drugstores":         {flex, 3, false},
		"wholesale-clubs":    {double, 2, true},
		"utilities":          {double, 2, true},
		"phone-and-internet": {double, 2, true},
		"home-improvement":   {double, 2, true},
		"office-supplies":    {double, 2, true},
		"general-purchases":  {double, 2, true},
	}
	guides := Build(everydayWallet(t), DefaultOptions())
	for id, w := range want {
		got := category(t, guides, id)
		if len(got.Options) == 0 {
			t.Fatalf("%s: no options", id)
		}
		top := got.Options[0]
		if top.CardID != w.card || top.Rate != w.rate || top.BaseRate != w.base {
			t.Errorf("%s: got %s %g base=%v, want %s %g base=%v", id, top.CardID, top.Rate, top.BaseRate, w.card, w.rate, w.base)
		}
	}
	rent := category(t, guides, "rent")
	if len(rent.Options) != 0 || len(rent.FallbackOptions) == 0 || !rent.FallbackOptions[0].BaseRate {
		t.Fatalf("rent must stay a base-rate fallback: %+v", rent)
	}
}

// General travel covers hotels, rental cars and trains, where Gold earns its
// 1x base, so Double Cash's 2% is right. Flights booked with the airline are
// Gold's 3x: the booking context must rank it, and general travel must still
// surface it as a conditional rate rather than hide it.
func TestEverydayWalletTravelDependsOnBooking(t *testing.T) {
	general := category(t, Build(everydayWallet(t), DefaultOptions()), "travel")
	found := false
	for _, option := range general.Conditional {
		if option.CardID == "us-amex-gold" && option.Rate == 3 {
			found = true
		}
	}
	if !found {
		t.Fatalf("general travel hid Gold's direct-flight rate: %+v", general.Conditional)
	}
	flights := category(t, Build(everydayWallet(t), Settings{TravelMode: "flights-direct", CapsAvailable: true}), "travel")
	if top := flights.Options[0]; top.CardID != "us-amex-gold" || top.Rate != 3 || top.BaseRate {
		t.Fatalf("flights booked direct: got %+v", top)
	}
	hotels := category(t, Build(everydayWallet(t), Settings{TravelMode: "hotels-direct", CapsAvailable: true}), "travel")
	if top := hotels.Options[0]; top.CardID != "us-citi-double-cash" || !top.BaseRate {
		t.Fatalf("hotels booked direct: got %+v", top)
	}
}

// Without a bound community record the stored catalog terms decide. Their
// flights rate must still appear for general travel, as a conditional option.
func TestStoredFlightsRateIsConditionalForGeneralTravel(t *testing.T) {
	gold := domain.WalletCard{Status: "active", Card: &domain.CatalogCard{ID: "gold", Name: "Amex Gold", RewardRates: map[string]float64{"dining": 4, "groceries": 4, "flights": 3, "other": 1}}}
	double := domain.WalletCard{Status: "active", Card: &domain.CatalogCard{ID: "double", Name: "Double Cash", RewardsType: "cash_back", RewardRates: map[string]float64{"other": 2}}}
	travel := category(t, Build([]domain.WalletCard{gold, double}, DefaultOptions()), "travel")
	if top := travel.Options[0]; top.CardID != "double" || !top.BaseRate {
		t.Fatalf("general travel: got %+v", top)
	}
	if len(travel.Conditional) != 1 || travel.Conditional[0].CardID != "gold" || travel.Conditional[0].Rate != 3 || travel.Conditional[0].BaseRate {
		t.Fatalf("stored flights rate must be conditional for general travel: %+v", travel.Conditional)
	}
	flights := category(t, Build([]domain.WalletCard{gold, double}, Settings{TravelMode: "flights-direct", CapsAvailable: true}), "travel")
	if top := flights.Options[0]; top.CardID != "gold" || top.Rate != 3 || len(flights.Conditional) != 0 {
		t.Fatalf("flights booked direct: got %+v / %+v", top, flights.Conditional)
	}
	dining := category(t, Build([]domain.WalletCard{gold, double}, DefaultOptions()), "dining")
	if len(dining.Conditional) != 0 {
		t.Fatal("booking-channel rates belong to travel only")
	}
}
