package purchaseguide

import (
	"encoding/json"
	"fmt"
	"math"
	"strconv"
	"strings"

	"github.com/revocred/revocred-api/internal/domain"
)

var homeCategories = [][2]string{
	{"dining", "Dining"}, {"groceries", "Groceries"}, {"travel", "Travel"},
	{"gas", "Gas"}, {"transit", "Transit"}, {"online-shopping", "Online shopping"},
	{"rent", "Rent"}, {"streaming", "Streaming"}, {"entertainment", "Entertainment"},
	{"drugstores", "Drugstores"}, {"wholesale-clubs", "Wholesale clubs"}, {"utilities", "Utilities"},
	{"phone-and-internet", "Phone & internet"}, {"general-purchases", "General purchases"},
}

type rule struct {
	Categories  []string
	Modes       []string
	Conditional bool
	Capped      bool
	Note        string
}

// Labels are reviewed selectors, not a text-scoring heuristic. Rates come from
// the bound source record. New/changed labels fail closed to base/stored terms.
var reviewed = map[string]map[string]rule{
	"us-amex-gold": {
		"Restaurants worldwide": {Categories: []string{"dining"}, Capped: true, Note: "Up to $50,000 per calendar year, then 1x."},
		"U.S. supermarkets":     {Categories: []string{"groceries"}, Capped: true, Note: "U.S. supermarkets only, up to $25,000 per calendar year, then 1x."},
	},
}
var storedCategories = map[string]string{
	"dining": "dining", "groceries": "groceries", "gas": "gas", "transit": "transit",
	"online-shopping": "online_shopping", "rent": "rent", "streaming": "streaming",
	"entertainment": "entertainment", "drugstores": "drugstores", "wholesale-clubs": "wholesale_clubs",
	"utilities": "utilities", "phone-and-internet": "phone_internet", "general-purchases": "other",
}

func contains(values []string, value string) bool {
	for _, s := range values {
		if s == value {
			return true
		}
	}
	return false
}
func scopeFor(product, label string) (rule, bool) {
	for _, table := range []map[string]map[string]rule{reviewed, travelReviewed, categoryReviewed} {
		if spec, ok := table[product][label]; ok {
			return spec, true
		}
	}
	return rule{}, false
}

func earningLabel(rate float64, card domain.CatalogCard) string {
	if d := card.CommunityData; d != nil {
		if d.Rewards.RateType == "cashback_percent" {
			return fmt.Sprintf("%g%% cash back", rate)
		}
		return fmt.Sprintf("%gx %s", rate, d.Rewards.CurrencyLabel)
	}
	if card.RewardsType == "cash_back" {
		return fmt.Sprintf("%g%% cash back", rate)
	}
	return fmt.Sprintf("%gx points per dollar", rate)
}
func storedKey(category string, settings Settings) string {
	if category != "travel" {
		return storedCategories[category]
	}
	if settings.TravelMode == "flights-direct" {
		return "flights"
	}
	if settings.TravelMode == "hotels-direct" {
		return "hotels"
	}
	return "travel"
}

// storedRate is the catalog rate for a purchase. Direct flights and hotels are
// travel too, so a card with one rate for all travel earns it there as well.
func storedRate(card domain.CatalogCard, category string, settings Settings) (key string, rate float64, ok bool) {
	key = storedKey(category, settings)
	if rate, ok = card.RewardRates[key]; !ok && category == "travel" {
		key = "travel"
		rate, ok = card.RewardRates[key]
	}
	return key, rate, ok && validRate(rate)
}

func applyRules(card domain.CatalogCard, category string, settings Settings, base Option) (Option, []Option, bool) {
	conditional := []Option{}
	if category == "rent" {
		// A catch-all reward is not evidence that a card earns on rent or that a
		// payment route accepts it without fees. Only explicit rent terms may rank.
		rate, ok := card.RewardRates["rent"]
		if !ok || !validRate(rate) {
			return base, conditional, false
		}
		base.Rate = rate
		base.EarnLabel = earningLabel(rate, card)
		base.Reason = "Its rate for rent"
		base.Conditions = []string{"Check whether paying rent by card adds a fee."}
		base.BaseRate = false
		return base, conditional, true
	}
	if card.CommunityData == nil {
		base, conditional = applyStored(card, category, settings, base)
		if category == "travel" {
			conditional = append(conditional, storedBookingOptions(card, settings, base)...)
			base, conditional = applyPortal(card, settings, base, base, conditional)
		}
		return base, conditional, true
	}
	option, conditional := applyCommunity(card, category, settings, base)
	option, conditional = preferCatalog(card, category, settings, base, option, conditional)
	if category == "travel" {
		option, conditional = applyPortal(card, settings, base, option, conditional)
	}
	return option, conditional, true
}

// publicSource labels a rate that only the public card record knows.
const publicSource = "Public card data (OpenCard DB), not checked with the issuer"

// preferCatalog lets the catalog's issuer-checked rate decide whenever it has
// one for this purchase. The public record then only adds its limit notes, and
// rates the catalog does not cover keep the public record's label and date.
func preferCatalog(card domain.CatalogCard, category string, settings Settings, base, option Option, conditional []Option) (Option, []Option) {
	if category == "travel" && settings.TravelMode != "general" && settings.TravelMode != "flights-direct" && settings.TravelMode != "hotels-direct" {
		return option, conditional // The catalog does not hold portal rates.
	}
	_, rate, ok := storedRate(card, category, settings)
	if !ok {
		return option, conditional
	}
	checked := func(o Option) Option {
		o.Source, o.SourceURL, o.LastVerified = base.Source, base.SourceURL, base.LastVerified
		return o
	}
	if !option.BaseRate && option.Rate == rate {
		return checked(option), conditional
	}
	if !settings.CapsAvailable {
		for i := range conditional {
			if conditional[i].Rate == rate {
				conditional[i] = checked(conditional[i])
				return option, conditional
			}
		}
	}
	stored, capped := applyStored(card, category, settings, base)
	for _, other := range conditional {
		if other.Rate > stored.Rate {
			capped = append(capped, other)
		}
	}
	return stored, capped
}

const yearlyLimitNote = "This rate has a yearly spending limit."

// capText says a source's spending limit in words, e.g. "Up to $6,000 per
// year."; an unreadable limit is still mentioned, never shown raw.
func capText(raw json.RawMessage) string {
	if len(raw) == 0 || strings.TrimSpace(string(raw)) == "null" {
		return ""
	}
	var limit struct {
		Amount   float64 `json:"amount"`
		Currency string  `json:"currency"`
		Period   string  `json:"period"`
	}
	if json.Unmarshal(raw, &limit) != nil || limit.Amount <= 0 || limit.Currency != "USD" || limit.Period == "" {
		return "This rate has a spending limit."
	}
	digits := strconv.FormatFloat(math.Round(limit.Amount), 'f', 0, 64)
	for i := len(digits) - 3; i > 0; i -= 3 {
		digits = digits[:i] + "," + digits[i:]
	}
	return "Up to $" + digits + " per " + strings.ReplaceAll(limit.Period, "_", " ") + "."
}

// applyStored ranks catalog-stored rates when no reviewed community record is
// bound to the card.
func applyStored(card domain.CatalogCard, category string, settings Settings, base Option) (Option, []Option) {
	conditional := []Option{}
	key, rate, ok := storedRate(card, category, settings)
	if !ok || rate <= base.Rate {
		return base, conditional
	}
	candidate := base
	candidate.Rate = rate
	candidate.EarnLabel = earningLabel(rate, card)
	candidate.Reason = "Its rate for this category"
	candidate.BaseRate = false
	candidate.Conditions = append([]string{}, base.Conditions...)
	candidate.Conditions = append(candidate.Conditions, "Some stores may not count. Check the issuer's terms.")
	knownCap := (card.ID == "20000000-0000-4000-8000-000000000016" && (key == "dining" || key == "groceries")) ||
		(card.ID == "20000000-0000-4000-8000-000000000017" && key == "flights") ||
		// Blue Cash Everyday: $6,000 per year on each 3% category.
		(card.ID == "20000000-0000-4000-8000-000000000025" && (key == "online_shopping" || key == "groceries" || key == "gas"))
	if knownCap {
		candidate.Conditions = append(candidate.Conditions, yearlyLimitNote)
		if !settings.CapsAvailable {
			return base, append(conditional, candidate)
		}
	}
	return candidate, conditional
}

// Stored terms keep direct-booked flights and hotels separate from general
// travel. When the member has not chosen that booking type, show the higher
// rate as conditional, as the reviewed community rules already do, instead of
// hiding it (e.g. Amex Gold's 3x on flights booked directly with airlines).
var storedBooking = []struct{ key, mode, reason string }{
	{"flights", "flights-direct", "Flights booked directly with an airline"},
	{"hotels", "hotels-direct", "Hotels booked directly"},
}

func storedBookingOptions(card domain.CatalogCard, settings Settings, base Option) []Option {
	out := []Option{}
	for _, booking := range storedBooking {
		if settings.TravelMode == booking.mode {
			continue
		}
		rate, ok := card.RewardRates[booking.key]
		if !ok || !validRate(rate) || rate <= base.Rate {
			continue
		}
		candidate := base
		candidate.Rate = rate
		candidate.EarnLabel = earningLabel(rate, card)
		candidate.Reason = booking.reason
		candidate.BaseRate = false
		candidate.Conditions = []string{"Only for this kind of booking."}
		if card.ID == "20000000-0000-4000-8000-000000000017" && booking.key == "flights" {
			candidate.Conditions = append(candidate.Conditions, yearlyLimitNote)
		}
		out = append(out, candidate)
	}
	return out
}

func applyCommunity(card domain.CatalogCard, category string, settings Settings, base Option) (Option, []Option) {
	conditional := []Option{}
	d := card.CommunityData
	for _, sourceRule := range d.Rewards.Categories {
		spec, ok := scopeFor(d.ID, sourceRule.Label)
		if !ok || !contains(spec.Categories, category) || sourceRule.PointsPerDollar == nil || !validRate(*sourceRule.PointsPerDollar) {
			continue
		}
		candidate := base
		candidate.Rate = *sourceRule.PointsPerDollar
		candidate.EarnLabel = earningLabel(candidate.Rate, card)
		candidate.Reason = sourceRule.Label
		candidate.BaseRate = false
		candidate.Source, candidate.SourceURL, candidate.LastVerified = publicSource, d.IssuerURL, d.LastVerified
		candidate.Conditions = []string{}
		if spec.Note != "" {
			candidate.Conditions = append(candidate.Conditions, spec.Note)
		}
		hasCap := spec.Capped || (len(sourceRule.Cap) > 0 && strings.TrimSpace(string(sourceRule.Cap)) != "null")
		if limit := capText(sourceRule.Cap); limit != "" && !spec.Capped {
			candidate.Conditions = append(candidate.Conditions, limit)
		}
		if spec.Conditional || (hasCap && !settings.CapsAvailable) || (len(spec.Modes) > 0 && !contains(spec.Modes, settings.TravelMode)) {
			if candidate.Rate > base.Rate {
				conditional = append(conditional, candidate)
			}
			continue
		}
		if candidate.Rate > base.Rate {
			base = candidate
		}
	}
	return base, conditional
}
