package purchaseguide

import (
	"os"
	"regexp"
	"strconv"
	"strings"
	"testing"

	"github.com/revocred/revocred-api/internal/domain"
)

func portalCard(id, name string, rates map[string]float64) domain.WalletCard {
	return domain.WalletCard{Status: "active", CatalogCardID: id, Card: &domain.CatalogCard{ID: id, Name: name, RewardRates: rates, RewardsType: "points"}}
}

func TestPortalBookingsUseTheCardsOwnPortalRate(t *testing.T) {
	premier := portalCard("20000000-0000-4000-8000-000000000022", "Strata Premier", map[string]float64{"flights": 3, "hotels": 3, "dining": 3, "other": 1})
	gold := sourceCard(t, "us-amex-gold")
	gold.Card.ID, gold.CatalogCardID = "20000000-0000-4000-8000-000000000016", "20000000-0000-4000-8000-000000000016"
	gold.Card.RewardRates = map[string]float64{"dining": 4, "groceries": 4, "flights": 3, "other": 1}
	wallet := []domain.WalletCard{premier, gold}
	for _, want := range []struct {
		mode, card string
		rate       float64
	}{
		{"citi-hotels-cars-attractions", "Strata Premier", 10},
		{"citi-flights", "Strata Premier", 3},
		{"amex-prepaid-hotels", gold.Card.Name, 5},
		{"amex-flights", gold.Card.Name, 3},
		{"hotels-direct", "Strata Premier", 3},
	} {
		best := category(t, Build(wallet, Settings{TravelMode: want.mode, CapsAvailable: true}), "travel").Options[0]
		if best.CardName != want.card || best.Rate != want.rate || best.BaseRate {
			t.Errorf("%s: %+v", want.mode, best)
		}
	}
	// Without a chosen site the higher rate is only mentioned, once.
	general := category(t, Build(wallet, DefaultOptions()), "travel")
	seen := map[string]int{}
	for _, option := range general.Conditional {
		seen[option.CardName+" "+strconv.FormatFloat(option.Rate, 'g', -1, 64)]++
	}
	if seen["Strata Premier 10"] != 1 || seen[gold.Card.Name+" 5"] != 1 {
		t.Errorf("portal rates not offered once: %v", seen)
	}
}

// The table must say what the card details say.
func TestPortalRatesMatchTheCardDetails(t *testing.T) {
	sql, err := os.ReadFile("../../migrations/000041_plain_card_details_2027_01_02.sql")
	if err != nil {
		t.Fatal(err)
	}
	slugs := map[string]string{
		"savor-for-students": "07", "quicksilver": "08", "freedom-flex": "10", "freedom-unlimited": "11", "sapphire-preferred": "12",
		"sapphire-reserve": "13", "savorone": "14", "venture-x": "15", "amex-gold": "16", "amex-platinum": "17", "double-cash": "18",
		"strata": "19", "strata-elite": "20", "strata-premier": "22", "savor": "23",
	}
	blocks := regexp.MustCompile(`(?m)^\s+'([a-z0-9-]+)', '10000000-`).FindAllStringSubmatchIndex(string(sql), -1)
	rate := regexp.MustCompile(`"(\d+)(?:x|%)[^"]*(?:Chase Travel|Capital One Travel|Citi Travel|cititravel\.com|Amex Travel)`)
	found := 0
	for i, at := range blocks {
		slug := string(sql[at[2]:at[3]])
		end := len(sql)
		if i+1 < len(blocks) {
			end = blocks[i+1][0]
		}
		best := 0.0
		for _, line := range strings.Split(string(sql[at[0]:end]), "\n") {
			if match := rate.FindStringSubmatch(line); match != nil {
				value, _ := strconv.ParseFloat(match[1], 64)
				best = max(best, value)
			}
		}
		if best == 0 {
			continue
		}
		found++
		table := 0.0
		for _, value := range portalRates["20000000-0000-4000-8000-0000000000"+slugs[slug]] {
			table = max(table, value)
		}
		if table != best {
			t.Errorf("%s: card details say %gx on the bank's travel site, the table says %gx", slug, best, table)
		}
	}
	if found != len(portalRates) {
		t.Errorf("card details list %d cards with a travel site rate, the table has %d", found, len(portalRates))
	}
}
