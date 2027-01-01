package store

import (
	"context"
	"os"
	"strings"
	"testing"

	"github.com/jackc/pgx/v5"
	"github.com/jackc/pgx/v5/pgxpool"
)

// TestReferenceSearchRanking checks the card-index ranking against the real
// migrated index (client feedback 2026-12-19): the curated Amex Platinum and
// Venture X lead their searches, ahead of co-brand and identity-only rows.
func TestReferenceSearchRanking(t *testing.T) {
	url := os.Getenv("REVOCRED_TEST_DATABASE_URL")
	if url == "" {
		t.Skip("run make database-test for disposable PostgreSQL tests")
	}
	if !strings.Contains(url, "@127.0.0.1:") || !strings.Contains(url, "/revocred_test?") {
		t.Fatal("integration tests require disposable loopback revocred_test database")
	}
	ctx := context.Background()
	config, err := pgxpool.ParseConfig(url)
	if err != nil {
		t.Fatal(err)
	}
	config.AfterConnect = func(ctx context.Context, c *pgx.Conn) error {
		_, err := c.Exec(ctx, "SET ROLE revocred_runtime")
		return err
	}
	pool, err := pgxpool.NewWithConfig(ctx, config)
	if err != nil {
		t.Fatal(err)
	}
	defer pool.Close()
	repo := NewPostgres(pool)

	for query, want := range map[string]string{
		"amex plat":             "Platinum",
		"platinum":              "Platinum",
		"amex platinum":         "Platinum",
		"the platinum card":     "Platinum",
		"venture x":             "Venture X",
		"capital one venture x": "Venture X",
		"the venture x card":    "Venture X",
	} {
		found, err := repo.SearchReferenceCards(ctx, query, 20)
		if err != nil {
			t.Fatal(err)
		}
		if len(found) == 0 || found[0].Name != want || found[0].CatalogCardID == "" {
			names := make([]string, 0, len(found))
			for _, card := range found {
				names = append(names, card.Issuer+" "+card.Name)
			}
			t.Errorf("%q should lead with the curated %q, got %q", query, want, names)
			continue
		}
		top := make([]string, 0, 4)
		for _, card := range found[:min(4, len(found))] {
			top = append(top, card.Issuer+" "+card.Name)
		}
		t.Logf("%q -> %q", query, top)
	}

	// An issuer search still puts the issuer's core cards before co-brands.
	amex, err := repo.SearchReferenceCards(ctx, "amex", 20)
	if err != nil {
		t.Fatal(err)
	}
	seenPartner := false
	for _, card := range amex {
		partner := strings.Contains(strings.ToLower(card.Name), "delta") ||
			strings.Contains(strings.ToLower(card.Name), "hilton") ||
			strings.Contains(strings.ToLower(card.Name), "marriott")
		if partner {
			seenPartner = true
		} else if seenPartner && card.CatalogCardID != "" {
			t.Fatalf("curated %q ranked after a co-brand card for \"amex\"", card.Name)
		}
	}
}
