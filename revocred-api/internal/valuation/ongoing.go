package valuation

import (
	_ "embed"
	"encoding/json"
	"sort"

	"github.com/revocred/revocred-api/internal/domain"
)

// reviewedEvidence is a bounded human-reviewed adapter, not a prose parser.
// Every valued rule requires an exact catalog/product binding AND source text.
//
//go:embed benefits.json
var reviewedEvidence []byte

type benefitRule struct {
	domain.BenefitValue
	ProductID string `json:"product_id"`
	Evidence  string `json:"evidence"`
	Category  string `json:"category"`
}

// CreditRule is a human-reviewed, recurring statement credit from benefits.json.
type CreditRule struct {
	CardID           string
	ProductID        string
	ID               string
	Title            string
	FaceCents        int64
	Category         string
	Frequency        string
	Conditions       string
	SourceURL        string
	ReviewedOn       string
	SourceVerifiedOn string
	EvidenceVersion  string
	// EndsOn is the last day (YYYY-MM-DD) of a credit the issuer has limited.
	EndsOn string
}

// ReviewedCreditRules returns all human-reviewed recurring credit rules from
// the embedded evidence file in stable order.
func ReviewedCreditRules() []CreditRule {
	rules := []benefitRule{}
	if err := json.Unmarshal(reviewedEvidence, &rules); err != nil {
		panic("invalid embedded reviewed benefit evidence")
	}
	out := make([]CreditRule, 0, len(rules))
	for _, r := range rules {
		if r.Kind != "credit" || r.FaceCents <= 0 {
			continue
		}
		out = append(out, CreditRule{
			CardID:           r.CardID,
			ProductID:        r.ProductID,
			ID:               r.ID,
			Title:            r.Title,
			FaceCents:        r.FaceCents,
			Category:         r.Category,
			Frequency:        r.Frequency,
			Conditions:       r.Conditions,
			SourceURL:        r.SourceURL,
			ReviewedOn:       r.ReviewedOn,
			SourceVerifiedOn: r.SourceVerifiedOn,
			EvidenceVersion:  r.EvidenceVersion,
		})
	}
	return out
}

// Ongoing is wallet-only. Net remains rewards less fees for application rankings.
func Ongoing(spend map[string]int64, cards []domain.CatalogCard, travelScope string) domain.OngoingValue {
	out := domain.OngoingValue{ModelVersion: "ongoing-v1", Benefits: []domain.BenefitValue{}, Assumptions: []string{
		"Rewards use each card's regular rates, with one point as one cent unless the card is worth less. Yearly spending limits are applied. Rent and mortgage earn nothing here. Annual fees are subtracted.",
		"Credits count at 70% of their face value, and never for more than 70% of what you spend on that kind of purchase, because few people use every credit. You still have to use each store or service, enroll where needed and follow its monthly limits.",
		"Anniversary rewards count from your first renewal. This is a normal year, not your first one, so welcome offers are left out.",
		"Lounge access, insurance, hotel perks and short offers have no dollar value here.",
	}}
	rules := []benefitRule{}
	if err := json.Unmarshal(reviewedEvidence, &rules); err != nil {
		panic("invalid embedded reviewed benefit evidence")
	}
	unique := []domain.CatalogCard{}
	seen := map[string]bool{}
	for _, c := range cards {
		if c.TermsUnknown {
			continue
		}
		if c.ID != "" && seen[c.ID] {
			continue
		}
		seen[c.ID] = true
		unique = append(unique, c)
	}
	sort.SliceStable(unique, func(i, j int) bool { return unique[i].ID < unique[j].ID })
	out.RewardsCents = Gross(spend, unique)
	budgets := map[string]int64{}
	budgets["travel"] = max(0, spend["travel"]+spend["flights"]+spend["hotels"]) * 12 * 70 / 100
	budgets["food"] = max(0, spend["food"]+spend["dining"]+spend["groceries"]) * 12 * 70 / 100
	budgets["everyday"] = max(0, spend["everyday"]+spend["other"]) * 12 * 70 / 100
	for _, card := range unique {
		out.FeesCents += int64(card.AnnualFeeCents)
		matched := false
		for _, r := range rules {
			if r.CardID != card.ID {
				continue
			}
			matched = true
			b := r.BenefitValue
			b.CatalogVersion = card.DatasetVersion
			if card.CommunityData != nil {
				b.SnapshotSHA256 = card.CommunityData.SnapshotSHA256
			}
			b.CardName = card.Name
			b.Status = "excluded"
			b.EstimatedCents = 0
			sourceOK := card.CommunityData != nil && card.CommunityData.ID == r.ProductID
			found := r.Evidence == ""
			if sourceOK {
				for _, text := range card.CommunityData.Benefits {
					if text == r.Evidence {
						found = true
						break
					}
				}
			}
			if !sourceOK || !found {
				b.Status = "source_missing_or_changed"
				if r.Kind != "excluded" {
					b.Conditions += " Not counted until RevoCred checks it again."
				}
			} else if r.Kind == "anniversary" {
				b.EstimatedCents = r.FaceCents
				b.Status = "conditional_on_renewal"
				out.AnniversaryCents += b.EstimatedCents
			} else if r.Kind == "credit" {
				b.Status = "conditional_70_percent"
				// The cash back path never asks about travel, so spending on it
				// says more than the scope.
				if r.Category == "travel" && (travelScope == "none" || travelScope == "no_travel") && spend["travel"]+spend["flights"]+spend["hotels"] <= 0 {
					b.Status = "incompatible_profile"
				} else {
					b.EstimatedCents = min(r.FaceCents*70/100, budgets[r.Category])
					budgets[r.Category] -= b.EstimatedCents
					if b.EstimatedCents == 0 {
						b.Status = "no_relevant_budget"
					}
				}
				out.CreditsCents += b.EstimatedCents
			}
			out.Benefits = append(out.Benefits, b)
		}
		if !matched {
			out.Benefits = append(out.Benefits, domain.BenefitValue{CardID: card.ID, CardName: card.Name, Title: "No yearly credits counted", Kind: "excluded", Status: "missing_data", Conditions: "RevoCred has no checked yearly credits for this card."})
		}
	}
	out.TotalCents = out.RewardsCents + out.CreditsCents + out.AnniversaryCents - out.FeesCents
	return out
}
