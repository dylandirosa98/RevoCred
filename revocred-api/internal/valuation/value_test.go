package valuation

import (
	"github.com/revocred/revocred-api/internal/domain"
	"testing"
)

func TestConservativeWalletValue(t *testing.T) {
	spend := map[string]int64{"housing": 200000, "food": 50000, "other": 10000}
	cards := []domain.CatalogCard{{AnnualFeeCents: 9500, RewardRates: map[string]float64{"dining": 4, "other": 2}}}
	// Housing earns zero. Unknown food mix earns 2%; $600/month * 12 * .02 - $95 = $49.
	if got := Net(spend, cards); got != 4900 {
		t.Fatalf("got %d, want 4900", got)
	}
	if got := Net(spend, nil); got != 0 {
		t.Fatalf("empty wallet earns %d", got)
	}
}

func TestHotelCashEquivalentValue(t *testing.T) {
	hotel := domain.CatalogCard{ID: "hotel", PointValueCents: .5, RewardRates: map[string]float64{"other": 3, "dining": 5}}
	gold := domain.CatalogCard{ID: "gold", RewardRates: map[string]float64{"other": 1, "dining": 4}}
	spend := map[string]int64{"dining": 10000, "everyday": 10000}
	if CardRate(hotel, "dining") != 2.5 || CardRate(gold, "dining") != 4 {
		t.Fatal("incorrect cash comparison")
	}
	if got := Gross(spend, []domain.CatalogCard{hotel}); got != 4800 {
		t.Fatalf("hotel gross = %d", got)
	}
	cards := []domain.CatalogCard{hotel, gold}
	if got := Net(spend, cards); got != 6600 {
		t.Fatalf("net = %d", got)
	}
	if got := Ongoing(spend, cards, "none").RewardsCents; got != 6600 {
		t.Fatalf("ongoing = %d", got)
	}
}

// Blue Cash Everyday pays 3% on the first $6,000 a year of groceries, then 1%.
func TestYearlySpendingCaps(t *testing.T) {
	blueCash := domain.CatalogCard{ID: "20000000-0000-4000-8000-000000000025", RewardRates: map[string]float64{"groceries": 3, "gas": 3, "other": 1}}
	gold := domain.CatalogCard{ID: "20000000-0000-4000-8000-000000000016", RewardRates: map[string]float64{"dining": 4, "groceries": 4, "other": 1}}
	double := domain.CatalogCard{ID: "double", RewardRates: map[string]float64{"other": 2}}
	for _, test := range []struct {
		name  string
		spend map[string]int64
		cards []domain.CatalogCard
		want  int64
	}{
		{"under the cap", map[string]int64{"groceries": 50_000}, []domain.CatalogCard{blueCash}, 18_000},
		{"above the cap", map[string]int64{"groceries": 100_000}, []domain.CatalogCard{blueCash}, 24_000},
		{"another card takes the rest", map[string]int64{"groceries": 100_000}, []domain.CatalogCard{blueCash, double}, 30_000},
		{"each category has its own cap", map[string]int64{"groceries": 50_000, "gas": 50_000}, []domain.CatalogCard{blueCash}, 36_000},
		{"gold groceries", map[string]int64{"groceries": 500_000}, []domain.CatalogCard{gold}, 135_000},
		{"gold then blue cash", map[string]int64{"groceries": 250_000}, []domain.CatalogCard{blueCash, gold}, 115_000},
		{"uncapped", map[string]int64{"other": 100_000}, []domain.CatalogCard{blueCash, double}, 24_000},
		{"no cards", map[string]int64{"groceries": 100_000}, nil, 0},
	} {
		if got := Gross(test.spend, test.cards); got != test.want {
			t.Errorf("%s: got %d want %d", test.name, got, test.want)
		}
	}
}
