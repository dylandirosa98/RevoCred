// Package purchaseguide compares purchase-specific earning rules, never card
// marketing keywords, annual fees, benefits, welcome bonuses, or AI choices.
package purchaseguide

import (
	"fmt"
	"math"
	"sort"
	"strings"

	"github.com/revocred/revocred-api/internal/domain"
)

type Settings struct {
	TravelMode    string `json:"travel_mode"`
	CapsAvailable bool   `json:"caps_available"`
}

func DefaultOptions() Settings { return Settings{TravelMode: "general", CapsAvailable: true} }

type Option struct {
	CashEquivalentRate float64  `json:"cash_equivalent_rate"`
	CardID             string   `json:"card_id"`
	CardName           string   `json:"card_name"`
	Rate               float64  `json:"rate"`
	EarnLabel          string   `json:"earn_label"`
	Reason             string   `json:"reason"`
	Conditions         []string `json:"conditions"`
	Source             string   `json:"source"`
	SourceURL          string   `json:"source_url,omitempty"`
	LastVerified       string   `json:"last_verified,omitempty"`
	// BaseRate marks a card's catch-all rate: no category rule for this
	// purchase applied. Clients label it as a base rate, not a category pick.
	BaseRate bool `json:"base_rate"`
}
type Category struct {
	ID              string   `json:"id"`
	Label           string   `json:"label"`
	Options         []Option `json:"options"`
	FallbackOptions []Option `json:"fallback_options"`
	Conditional     []Option `json:"conditional"`
	Unknown         []string `json:"unknown"`
	UnknownCardIDs  []string `json:"unknown_card_ids"`
	Assumptions     string   `json:"assumptions"`
	Tied            bool     `json:"tied"`
}

func (g *Category) addUnknown(card domain.CatalogCard, reason string) {
	g.Unknown = append(g.Unknown, card.Name+": "+reason)
	g.UnknownCardIDs = append(g.UnknownCardIDs, card.ID)
}

func validRate(v float64) bool { return !math.IsNaN(v) && !math.IsInf(v, 0) && v >= 0 && v <= 100 }
func Build(wallet []domain.WalletCard, settings Settings) []Category {
	categories := homeCategories
	result := make([]Category, 0, len(categories))
	for _, cat := range categories {
		g := Category{ID: cat[0], Label: cat[1], Options: []Option{}, FallbackOptions: []Option{}, Conditional: []Option{}, Unknown: []string{}, Assumptions: "Compares the cards in your wallet by what each dollar earns. One point counts as one cent unless the card is worth less. Credits, welcome offers and annual fees are not part of this."}
		if cat[0] == "rent" {
			g.Assumptions += " Not every landlord takes cards, and the fee for paying rent by card can be larger than the rewards."
		}
		seen := map[string]bool{}
		for _, item := range wallet {
			card := item.Card
			if item.Status != "active" || card == nil || seen[card.ID] {
				continue
			}
			seen[card.ID] = true
			if card.TermsUnknown {
				g.addUnknown(*card, "no terms entered")
				continue
			}
			rate, ok := card.RewardRates["other"]
			explicitOnly := false
			unit := "x"
			currency := "points per dollar"
			source := "Issuer terms"
			url := card.SourceURL
			date := ""
			if card.DatasetVersion == "user-supplied" {
				source = "Terms you entered"
			} else if card.SourcePublishedAt != nil {
				date = card.SourcePublishedAt.UTC().Format("2006-01-02")
			}
			if card.RewardsType == "cash_back" {
				unit = "%"
				currency = "cash back"
			}
			if t := card.CommunityTerms; card.TermsSource == domain.TermsSourceCommunity && t != nil {
				// Wallet-only terms mapped from OpenCard because the member
				// skipped typing them; label them as community data.
				source = "Public card data from " + t.SourceName + ", not checked with the issuer"
				url = t.IssuerURL
				date = t.LastVerified
				if t.RewardsType != "cash_back" && t.CurrencyLabel != "" {
					currency = t.CurrencyLabel
				}
			}
			if card.CommunityData != nil {
				d := card.CommunityData
				for _, r := range d.Rewards.Categories {
					if _, reviewed := scopeFor(d.ID, r.Label); !reviewed {
						g.addUnknown(*card, "some of its rates are not compared here")
						break
					}
				}
				// The catalog's issuer-checked rate comes first. The public record
				// fills gaps and is then labeled as such.
				if base := d.Rewards.BaseRate.PointsPerDollar; (!ok || !validRate(rate)) && base != nil && validRate(*base) {
					rate = *base
					ok = true
					source, url, date = publicSource, d.IssuerURL, d.LastVerified
				}
				if d.Rewards.RateType == "cashback_percent" {
					unit = "%"
					currency = "cash back"
				} else if d.Rewards.CurrencyLabel != "" {
					unit = "x"
					currency = d.Rewards.CurrencyLabel
				}
			}
			if !ok || !validRate(rate) {
				if key := storedKey(cat[0], settings); key != "" {
					rate, ok = card.RewardRates[key]
					explicitOnly = ok
				}
			}
			if !ok || !validRate(rate) {
				g.addUnknown(*card, "no everyday rate on file")
				continue
			}
			option := Option{CardID: card.ID, CardName: card.Name, Rate: rate, EarnLabel: fmt.Sprintf("%g%s %s", rate, unit, currency), Reason: "Its rate for purchases with no bonus", Conditions: []string{}, Source: source, SourceURL: url, LastVerified: date, BaseRate: !explicitOnly}
			option, conditional, applicable := applyRules(*card, cat[0], settings, option)
			if cat[0] == "rent" && !applicable && strings.EqualFold(card.Issuer, "Bilt") {
				// Bilt is the one issuer whose cards pay rent with no card fee. What
				// it earns varies by member, so no rate is claimed.
				option.Rate, option.BaseRate = 0, false
				option.EarnLabel = "No card fee on rent"
				option.Reason = "Pay your rent through Bilt"
				option.Conditions = []string{"Points on rent depend on your spending and the option you choose with Bilt."}
				g.Options = append(g.Options, option)
				continue
			}
			if explicitOnly && applicable && cat[0] != "rent" {
				option.Reason = "Its rate for this category"
			}
			option.CashEquivalentRate = card.CashEquivalentRate(option.Rate)
			for i := range conditional {
				conditional[i].CashEquivalentRate = card.CashEquivalentRate(conditional[i].Rate)
			}
			g.Conditional = append(g.Conditional, conditional...)
			if !applicable {
				if cat[0] == "rent" && !explicitOnly && rate > 0 {
					// A known base rate can help the member without pretending rent
					// is accepted, fee-free, or a supported earning category.
					option.Reason = "Rent must count as a purchase. Check the payment fee first."
					option.Conditions = append(option.Conditions, "The fee for paying rent by card can be larger than the rewards.")
					g.FallbackOptions = append(g.FallbackOptions, option)
					continue
				}
				g.addUnknown(*card, "no rate on file for this purchase")
				continue
			}
			g.Options = append(g.Options, option)
		}
		sortOptions(g.Options)
		sortOptions(g.FallbackOptions)
		displayed := g.Options
		if len(displayed) == 0 {
			displayed = g.FallbackOptions
		}
		g.Tied = len(displayed) > 1 && displayed[0].CashEquivalentRate == displayed[1].CashEquivalentRate
		if settings.CapsAvailable {
			g.Assumptions += " Higher rates with a spending limit are counted as still available."
		} else {
			g.Assumptions += " Higher rates with a spending limit are left out."
		}
		if cat[0] == "travel" {
			g.Assumptions += " Booking: " + TravelModes[settings.TravelMode] + "."
		}
		g.Assumptions += " Check current terms with the issuer."
		result = append(result, g)
	}
	return result
}

func sortOptions(options []Option) {
	sort.Slice(options, func(i, j int) bool {
		a, b := options[i], options[j]
		if a.CashEquivalentRate != b.CashEquivalentRate {
			return a.CashEquivalentRate > b.CashEquivalentRate
		}
		// On a tie, a card with a rate for this purchase comes before one that
		// earns the same on everything.
		if a.BaseRate != b.BaseRate {
			return b.BaseRate
		}
		if a.CardName != b.CardName {
			return a.CardName < b.CardName
		}
		return a.CardID < b.CardID
	})
}
