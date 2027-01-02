// Package valuation owns conservative rewards estimates shared by wallet metrics
// and recommendation ranking. Catalog rates must already exclude conditional uplift.
package valuation

import (
	"math"
	"sort"

	"github.com/revocred/revocred-api/internal/domain"
)

// Rate returns nominal units, no housing rewards, and the lower rate for
// combined food spend (the dining/grocery split is unknown).
func Rate(rates map[string]float64, category string) float64 {
	if category == "rent" || category == "housing" {
		return 0
	}
	if category == "food" {
		return min(Rate(rates, "dining"), Rate(rates, "groceries"))
	}
	if rate, ok := rates[category]; ok {
		return max(0, rate)
	}
	return max(0, rates["other"])
}

// YearlyCaps is the yearly spending, in cents, that earns a catalog card's
// higher rate. Spending above it earns the card's rate on everything else.
// Keyed by card ID and category; sources are in each card's stored benefits.
var YearlyCaps = map[string]map[string]int64{
	// Amex Gold: 4x restaurants to $50,000, 4x U.S. supermarkets to $25,000.
	"20000000-0000-4000-8000-000000000016": {"dining": 5_000_000, "groceries": 2_500_000},
	// Amex Platinum: 5x flights to $500,000.
	"20000000-0000-4000-8000-000000000017": {"flights": 50_000_000},
	// Blue Cash Everyday: 3% on each category to $6,000.
	"20000000-0000-4000-8000-000000000025": {"groceries": 600_000, "gas": 600_000, "online_shopping": 600_000},
}

func yearlyCap(card domain.CatalogCard, category string) (int64, bool) {
	caps := YearlyCaps[card.ID]
	if category == "food" {
		dining, okDining := caps["dining"]
		groceries, okGroceries := caps["groceries"]
		switch {
		case okDining && okGroceries:
			return min(dining, groceries), true
		case okDining:
			return dining, true
		}
		return groceries, okGroceries
	}
	limit, ok := caps[category]
	return limit, ok
}

// categoryRewards pays a year's spending in one category at the best rate the
// cards still offer: a capped rate first, then the next best for the rest.
func categoryRewards(yearly int64, category string, cards []domain.CatalogCard) int64 {
	type offer struct {
		rate  float64
		limit int64
	}
	offers := make([]offer, 0, len(cards)+1)
	for _, card := range cards {
		rate := CardRate(card, category)
		if limit, capped := yearlyCap(card, category); capped {
			offers = append(offers, offer{rate, limit}, offer{CardRate(card, "other"), math.MaxInt64})
			continue
		}
		offers = append(offers, offer{rate, math.MaxInt64})
	}
	sort.SliceStable(offers, func(i, j int) bool { return offers[i].rate > offers[j].rate })
	var total float64
	for _, next := range offers {
		if yearly <= 0 {
			break
		}
		amount := min(yearly, next.limit)
		total += float64(amount) * next.rate / 100
		yearly -= amount
	}
	return int64(math.Round(total))
}

func Gross(spend map[string]int64, cards []domain.CatalogCard) int64 {
	keys := make([]string, 0, len(spend))
	for category := range spend {
		keys = append(keys, category)
	}
	sort.Strings(keys)
	var total int64
	for _, category := range keys {
		total += categoryRewards(spend[category]*12, category, cards)
	}
	return total
}

func Net(spend map[string]int64, cards []domain.CatalogCard) int64 {
	total := Gross(spend, cards)
	for _, card := range cards {
		total -= int64(card.AnnualFeeCents)
	}
	return total
}

// CardRate returns cash-equivalent percent for comparing cards and valuing spend.
func CardRate(card domain.CatalogCard, category string) float64 {
	return card.CashEquivalentRate(Rate(card.RewardRates, category))
}
