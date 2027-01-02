package purchaseguide

import "github.com/revocred/revocred-api/internal/domain"

// portalRates are the rates each card earns on its own bank's travel site, as
// listed in the card details (migration 000041, checked with the issuers on
// January 2, 2027). reward_rates has no key for them because they never apply
// to travel in general. Change them together with the card details.
var portalRates = map[string]map[string]float64{
	"20000000-0000-4000-8000-000000000007": {"capital-one-hotels-cars": 5},                                     // Savor for Students
	"20000000-0000-4000-8000-000000000008": {"capital-one-hotels-cars": 5},                                     // Quicksilver
	"20000000-0000-4000-8000-000000000010": {"chase-portal": 5},                                                // Freedom Flex
	"20000000-0000-4000-8000-000000000011": {"chase-portal": 5},                                                // Freedom Unlimited
	"20000000-0000-4000-8000-000000000012": {"chase-portal": 5},                                                // Sapphire Preferred
	"20000000-0000-4000-8000-000000000013": {"chase-portal": 8},                                                // Sapphire Reserve
	"20000000-0000-4000-8000-000000000014": {"capital-one-hotels-cars": 5, "capital-one-flights-vacation": 5},  // SavorOne
	"20000000-0000-4000-8000-000000000015": {"capital-one-hotels-cars": 10, "capital-one-flights-vacation": 5}, // Venture X
	"20000000-0000-4000-8000-000000000016": {"amex-flights": 3, "amex-prepaid-hotels": 5},                      // Amex Gold
	"20000000-0000-4000-8000-000000000017": {"amex-flights": 5, "amex-prepaid-hotels": 5},                      // Platinum
	"20000000-0000-4000-8000-000000000018": {"citi-hotels-cars-attractions": 5},                                // Double Cash
	"20000000-0000-4000-8000-000000000019": {"citi-hotels-cars-attractions": 5},                                // Strata
	"20000000-0000-4000-8000-000000000020": {"citi-hotels-cars-attractions": 12, "citi-flights": 6},            // Strata Elite
	"20000000-0000-4000-8000-000000000022": {"citi-hotels-cars-attractions": 10, "citi-flights": 3},            // Strata Premier
	"20000000-0000-4000-8000-000000000023": {"capital-one-hotels-cars": 5},                                     // Savor
}

// portalModes is the order portal rates are listed in.
var portalModes = []string{"chase-portal", "capital-one-hotels-cars", "capital-one-flights-vacation", "citi-hotels-cars-attractions", "citi-flights", "amex-flights", "amex-prepaid-hotels"}

// applyPortal uses a card's checked rate for the chosen travel site. Without a
// chosen site the rate is only offered as a condition, unless the same rate is
// already listed.
func applyPortal(card domain.CatalogCard, settings Settings, base, option Option, conditional []Option) (Option, []Option) {
	rates := portalRates[card.ID]
	portal := func(mode string) Option {
		out := base
		out.Rate = rates[mode]
		out.EarnLabel = earningLabel(out.Rate, card)
		out.Reason = TravelModes[mode]
		out.BaseRate = false
		out.Conditions = []string{"Only for this kind of booking. Purchases paid back by a credit may earn no points."}
		if card.ID == "20000000-0000-4000-8000-000000000017" && mode == "amex-flights" {
			out.Conditions = append(out.Conditions, yearlyLimitNote)
		}
		return out
	}
	if rate, ok := rates[settings.TravelMode]; ok {
		chosen := portal(settings.TravelMode)
		if rate <= base.Rate {
			return option, conditional
		}
		if len(chosen.Conditions) > 1 && !settings.CapsAvailable {
			for _, other := range conditional {
				if other.Rate == rate {
					return option, conditional
				}
			}
			return option, append(conditional, chosen)
		}
		return chosen, conditional
	}
	if settings.TravelMode != "general" {
		return option, conditional
	}
	for _, mode := range portalModes {
		rate, ok := rates[mode]
		if !ok || rate <= option.Rate {
			continue
		}
		listed := false
		for _, other := range conditional {
			listed = listed || other.Rate == rate
		}
		if !listed {
			conditional = append(conditional, portal(mode))
		}
	}
	return option, conditional
}
