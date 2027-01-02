package purchaseguide

import (
	"testing"
	"time"

	"github.com/revocred/revocred-api/internal/domain"
)

// The catalog is checked with the issuer; the public card record may be older.
func TestCatalogRateDecidesOverThePublicRecord(t *testing.T) {
	published := time.Date(2027, 1, 2, 0, 0, 0, 0, time.UTC)
	preferred := sourceCard(t, "us-chase-sapphire-preferred")
	preferred.Card.RewardRates = map[string]float64{"dining": 3, "gas": 3, "streaming": 3, "travel": 2, "other": 1}
	preferred.Card.SourceURL, preferred.Card.SourcePublishedAt = "https://issuer.example/card", &published
	guide := Build([]domain.WalletCard{preferred}, DefaultOptions())

	gas := category(t, guide, "gas").Options[0]
	if gas.Rate != 3 || gas.BaseRate || gas.Source != "Issuer terms" || gas.LastVerified != "2027-01-02" {
		t.Errorf("gas should use the catalog rate: %+v", gas)
	}
	dining := category(t, guide, "dining").Options[0]
	if dining.Rate != 3 || dining.Source != "Issuer terms" || dining.SourceURL != "https://issuer.example/card" {
		t.Errorf("a rate both sources agree on is issuer-checked: %+v", dining)
	}
	transit := category(t, guide, "transit").Options[0]
	if transit.Rate != 2 || transit.Source != publicSource || transit.LastVerified != preferred.Card.CommunityData.LastVerified {
		t.Errorf("a rate only the public record has must say so: %+v", transit)
	}

	preferred.Card.RewardRates["dining"] = 2
	if got := category(t, Build([]domain.WalletCard{preferred}, DefaultOptions()), "dining").Options[0]; got.Rate != 2 {
		t.Errorf("an outdated higher public rate must not win: %+v", got)
	}
}
