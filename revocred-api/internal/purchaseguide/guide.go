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
		g := Category{ID: cat[0], Label: cat[1], Options: []Option{}, FallbackOptions: []Option{}, Conditional: []Option{}, Unknown: []string{}, Assumptions: "Owned active cards only. Points and miles are compared using per-card point values (1 cent by default); cash-back rates use their face value. Eligible purchases assumed; issuer terms and merchant coding apply. No welcome bonuses, statement credits, annual fees or transfer-partner uplift included."}
		if cat[0] == "rent" {
			g.Assumptions = strings.Replace(g.Assumptions, "Eligible purchases assumed; issuer terms and merchant coding apply.", "Rent acceptance, reward eligibility and processing fees are unconfirmed. Base-rate alternatives are conditional and shown before fees.", 1)
		}
		seen := map[string]bool{}
		for _, item := range wallet {
			card := item.Card
			if item.Status != "active" || card == nil || seen[card.ID] {
				continue
			}
			seen[card.ID] = true
			if card.TermsUnknown {
				g.addUnknown(*card, "terms not supplied")
				continue
			}
			rate, ok := card.RewardRates["other"]
			explicitOnly := false
			unit := "x"
			currency := "points per dollar"
			source := "Stored card terms"
			url := card.SourceURL
			date := ""
			if card.RewardsType == "cash_back" {
				unit = "%"
				currency = "cash back"
			}
			if t := card.CommunityTerms; card.TermsSource == domain.TermsSourceCommunity && t != nil {
				// Wallet-only terms mapped from OpenCard because the member
				// skipped typing them; label them as community data.
				source = t.SourceName + " (community, not issuer-verified), captured " + t.CapturedAt.UTC().Format("2006-01-02")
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
						g.addUnknown(*card, "source contains unreviewed earning rules; comparison may be incomplete")
						break
					}
				}
				if base := d.Rewards.BaseRate.PointsPerDollar; base != nil && validRate(*base) {
					rate = *base
					ok = true
					source = "OpenCard DB (community snapshot)"
					url = d.IssuerURL
					date = d.LastVerified
					if d.Rewards.RateType == "cashback_percent" {
						unit = "%"
						currency = "cash back"
					} else {
						unit = "x"
						currency = d.Rewards.CurrencyLabel
					}
				}
			}
			if !ok || !validRate(rate) {
				if key := storedKey(cat[0], settings); key != "" {
					rate, ok = card.RewardRates[key]
					explicitOnly = ok
				}
			}
			if !ok || !validRate(rate) {
				g.addUnknown(*card, "base earning rate unknown")
				continue
			}
			option := Option{CardID: card.ID, CardName: card.Name, Rate: rate, EarnLabel: fmt.Sprintf("%g%s %s", rate, unit, currency), Reason: "Base earning rate for a purchase without a matching category bonus.", Conditions: []string{}, Source: source, SourceURL: url, LastVerified: date, BaseRate: !explicitOnly}
			option, conditional, applicable := applyRules(*card, cat[0], settings, option)
			if explicitOnly && applicable && cat[0] != "rent" {
				option.Reason = "Supplied earning rule for this category; no missing catch-all rate was assumed."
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
					option.Reason = "Rent must qualify as a purchase. Check payment fees first."
					option.Conditions = append(option.Conditions, "Base rewards are before processing fees; a fee can outweigh rewards. Cash advances and other ineligible payments do not earn these purchase rewards.")
					g.FallbackOptions = append(g.FallbackOptions, option)
					continue
				}
				g.addUnknown(*card, "no supported earning rule for this purchase")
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
			g.Assumptions += " Known capped rates assume unused allowance."
		} else {
			g.Assumptions += " Known capped bonuses are excluded because caps are unavailable."
		}
		if cat[0] == "travel" {
			g.Assumptions += " Booking context: " + TravelModes[settings.TravelMode] + "."
		}
		g.Assumptions += " Community snapshots may be outdated or incomplete; verify current issuer terms."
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
		if a.CardName != b.CardName {
			return a.CardName < b.CardName
		}
		return a.CardID < b.CardID
	})
}
