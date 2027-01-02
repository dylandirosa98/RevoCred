package chat

import (
	"encoding/json"
	"strings"
	"testing"

	"github.com/revocred/revocred-api/internal/domain"
)

// Members can type benefits on their own cards, and every answer pays for the
// whole prompt, so a wallet must not be able to grow it without bound.
func TestWalletBenefitTextIsBoundedInThePrompt(t *testing.T) {
	wallet := []domain.WalletCard{}
	for i := range 100 {
		benefits := []string{}
		for range 20 {
			benefits = append(benefits, strings.Repeat("A", 45_000))
		}
		if i == 0 {
			benefits = []string{"Free checked bag"}
		}
		wallet = append(wallet, domain.WalletCard{Status: "active", Card: &domain.CatalogCard{ID: string(rune('a' + i)), Name: "Card", TermsUnknown: true, Benefits: benefits}})
	}
	encoded, err := json.Marshal(Snapshot(Context{Wallet: wallet}))
	if err != nil {
		t.Fatal(err)
	}
	if len(encoded) > 80_000 || !strings.Contains(string(encoded), "Free checked bag") {
		t.Fatalf("prompt facts are %d bytes", len(encoded))
	}
}
