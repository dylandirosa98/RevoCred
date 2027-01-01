package store

import (
	"context"
	"encoding/json"
	"errors"
	"fmt"
	"strings"

	"github.com/revocred/revocred-api/internal/domain"
)

// SearchReferenceCards powers onboarding card selection. It is intentionally a
// separate, larger index than the vetted recommendation catalog.
func (p *Postgres) SearchReferenceCards(ctx context.Context, query string, limit int) ([]domain.ReferenceCard, error) {
	if limit <= 0 || limit > 50 {
		limit = 20
	}
	tokens := SearchTokens(query)
	phrase := strings.Join(tokens, " ")
	// Every meaningful token must start a word somewhere in issuer, name or
	// slug, so "discover miles" and "amex gold" both work while "att" does not
	// match "Hyatt". Punctuation is ignored on both sides, which is why "us
	// bank" finds "U.S. Bank" and "att" finds "AT&T". Filler words from
	// marketing names ("the", "card") are not required, so "the platinum card"
	// still finds the curated card named "Platinum".
	required := RequiredSearchTokens(tokens)
	key := SearchProductKey(tokens)
	rows, err := p.pool.Query(ctx, `
WITH candidates AS (
    SELECT r.*, regexp_replace(regexp_replace(lower(r.issuer || ' ' || r.name || ' ' || r.slug),
               '[.''&®™]', '', 'g'), '[^a-z0-9+]+', ' ', 'g') AS haystack,
           regexp_replace(regexp_replace(lower(r.name), '[.''&®™]', '', 'g'), '[^a-z0-9+]+', ' ', 'g') AS plain_name,
           trim(regexp_replace(regexp_replace(lower(r.issuer), '[.''&®™]', '', 'g'), '[^a-z0-9+]+', ' ', 'g')) AS plain_issuer
    FROM revocred.card_reference_index r
    WHERE r.is_active
), keyed AS (
    -- product_key strips issuer names and generic words, so "Chase Sapphire
    -- Preferred® Card" and the curated "Sapphire Preferred" share one key.
    SELECT r.*, `+productKey("r.plain_name", "r.plain_issuer")+` AS product_key,
           EXISTS (SELECT 1 FROM revocred.catalog_cards c
                   WHERE c.owner_user_id IS NULL AND c.data_kind = 'issuer_snapshot'
                     AND lower(c.name) = lower(r.name) AND lower(c.issuer) = lower(r.issuer)) AS curated
    FROM candidates r
), deduped AS (
    -- Hide an index-only listing when a curated, scored card is the same
    -- product; otherwise search shows two near-identical choices.
    SELECT r.* FROM keyed r
    WHERE r.curated OR NOT EXISTS (
        SELECT 1 FROM keyed o
        WHERE o.curated AND o.plain_issuer = r.plain_issuer AND o.product_key = r.product_key)
), ranked AS (
    SELECT r.*,
           r.plain_name ~ '(aadvantage|amazon|atmos|best buy|bjs|choice privileges|costco|delta|hilton|home depot|hyatt|kohls|macys|marriott|one key|rei|southwest|spirit|t mobile|united)' AS partner_card,
           CASE
             WHEN r.plain_name ~ '(custom cash|double cash|venture x|sapphire preferred|platinum|gold)' THEN 1
             WHEN r.plain_name ~ '(strata premier|venture|sapphire reserve|blue cash preferred|active cash)' THEN 2
             WHEN r.plain_name ~ '(strata elite|savor|freedom unlimited|blue cash everyday|autograph journey)' THEN 3
             WHEN r.plain_name ~ '(quicksilver|freedom flex|green|autograph|discover it cash back)' THEN 4
             ELSE 100
           END AS core_rank
    FROM deduped r
)
SELECT r.id::text, r.slug, r.issuer, r.name, r.network, r.rewards_type, r.annual_fee_cents,
       COALESCE(r.opencard_product_id, r.slug), r.reward_rates, r.terms_status, r.source_url, r.source_captured_on::text, r.disclaimer,
       COALESCE(c.id::text, '')
FROM ranked r
LEFT JOIN revocred.catalog_cards c
       ON c.owner_user_id IS NULL AND c.data_kind = 'issuer_snapshot'
      AND lower(c.name) = lower(r.name) AND lower(c.issuer) = lower(r.issuer)
WHERE NOT EXISTS (
    SELECT 1 FROM unnest($1::text[]) AS token WHERE position(' ' || token IN ' ' || r.haystack) = 0
)
ORDER BY (r.plain_name = $2) DESC,
         -- "amex platinum", "the platinum card" and "capital one venture x"
         -- name a product the same way its product_key does.
         ($4 <> '' AND r.product_key = $4) DESC,
         (r.plain_name LIKE $2 || '%') DESC,
         ($4 <> '' AND r.product_key LIKE $4 || '%') DESC,
         (r.plain_issuer = $2 AND NOT r.partner_card) DESC,
         CASE WHEN r.plain_issuer = $2 THEN r.core_rank ELSE 100 END,
         (position($2 IN r.haystack) > 0) DESC,
         (r.terms_status = 'verified') DESC,
         r.issuer, r.name
LIMIT $3`, required, phrase, limit, key)
	if err != nil {
		return nil, fmt.Errorf("search reference cards: %w", err)
	}
	defer rows.Close()
	cards := make([]domain.ReferenceCard, 0, limit)
	for rows.Next() {
		card, err := scanReferenceCard(rows)
		if err != nil {
			return nil, err
		}
		if card.CatalogCardID == "" {
			card.CommunityTerms = p.communityTermsFor(card.OpenCardProductID)
		}
		cards = append(cards, card)
	}
	return cards, rows.Err()
}

// productKey builds the SQL for a card's product identity: its plain name
// without issuer names or generic words like "card", "credit" and "rewards".
// The replacement runs three times because adjacent words share a space.
func productKey(name, issuer string) string {
	words := "' (' || " + issuer + " || '|amex|american express|capital one|citi|chase|discover|wells fargo|bank of america|us bank|card|credit|rewards|from|the) '"
	expr := "' ' || trim(" + name + ") || ' '"
	for range 3 {
		expr = "regexp_replace(" + expr + ", " + words + ", ' ', 'g')"
	}
	return "trim(" + expr + ")"
}

// searchFillerWords are generic words in card marketing names. They match
// when present but never exclude a card, unless the query has nothing else.
var searchFillerWords = map[string]bool{
	"the": true, "card": true, "cards": true, "credit": true, "from": true, "rewards": true,
}

// productKeyIssuers mirrors the issuer names productKey strips in SQL.
var productKeyIssuers = []string{
	"amex", "american express", "capital one", "citi", "chase", "discover",
	"wells fargo", "bank of america", "us bank",
}

// RequiredSearchTokens drops filler words from tokens, keeping them all when
// the query is only filler (a search for "card" is still a search).
func RequiredSearchTokens(tokens []string) []string {
	required := make([]string, 0, len(tokens))
	for _, token := range tokens {
		if !searchFillerWords[token] {
			required = append(required, token)
		}
	}
	if len(required) == 0 {
		return tokens
	}
	return required
}

// SearchProductKey reduces normalised search tokens to the same product
// identity productKey builds for a card: issuer names and filler words
// removed, so "amex platinum" and "the platinum card" both give "platinum".
func SearchProductKey(tokens []string) string {
	phrase := " " + strings.Join(tokens, " ") + " "
	// Repeat until stable: adjacent matches share a space.
	for changed := true; changed; {
		changed = false
		for _, issuer := range productKeyIssuers {
			if next := strings.ReplaceAll(phrase, " "+issuer+" ", " "); next != phrase {
				phrase, changed = next, true
			}
		}
	}
	words := make([]string, 0, len(tokens))
	for _, word := range strings.Fields(phrase) {
		if !searchFillerWords[word] {
			words = append(words, word)
		}
	}
	return strings.Join(words, " ")
}

// issuerAliases maps what people type to the issuer names the index stores.
var issuerAliases = map[string]string{
	"amex":     "american express",
	"capone":   "capital one",
	"cap one":  "capital one",
	"c1":       "capital one",
	"bofa":     "bank of america",
	"boa":      "bank of america",
	"wf":       "wells fargo",
	"usbank":   "us bank",
	"usb":      "us bank",
	"citibank": "citi",
}

// SearchTokens normalises a search query the same way the SQL normalises card
// text: lowercase, dots, apostrophes and ampersands dropped, other punctuation
// treated as a space, and known issuer nicknames expanded.
func SearchTokens(query string) []string {
	normalized := strings.ToLower(query)
	normalized = strings.NewReplacer(".", "", "'", "", "’", "", "&", "", "®", "", "™", "").Replace(normalized)
	var b strings.Builder
	for _, r := range normalized {
		if (r >= 'a' && r <= 'z') || (r >= '0' && r <= '9') || r == '+' {
			b.WriteRune(r)
		} else {
			b.WriteRune(' ')
		}
	}
	normalized = " " + strings.Join(strings.Fields(b.String()), " ") + " "
	for alias, issuer := range issuerAliases {
		normalized = strings.ReplaceAll(normalized, " "+alias+" ", " "+issuer+" ")
	}
	tokens := strings.Fields(normalized)
	if tokens == nil {
		tokens = []string{}
	}
	return tokens
}

func (p *Postgres) referenceCardsByID(ctx context.Context, ids []string) (map[string]domain.ReferenceCard, error) {
	if len(ids) == 0 {
		return map[string]domain.ReferenceCard{}, nil
	}
	rows, err := p.pool.Query(ctx, `
SELECT r.id::text, r.slug, r.issuer, r.name, r.network, r.rewards_type, r.annual_fee_cents,
       COALESCE(r.opencard_product_id, r.slug), r.reward_rates, r.terms_status, r.source_url, r.source_captured_on::text, r.disclaimer,
       COALESCE(c.id::text, '')
FROM revocred.card_reference_index r
LEFT JOIN revocred.catalog_cards c
       ON c.owner_user_id IS NULL AND c.data_kind = 'issuer_snapshot'
      AND lower(c.name) = lower(r.name) AND lower(c.issuer) = lower(r.issuer)
WHERE r.is_active AND r.id = ANY($1::uuid[])`, ids)
	if err != nil {
		return nil, fmt.Errorf("load reference cards: %w", err)
	}
	defer rows.Close()
	found := map[string]domain.ReferenceCard{}
	for rows.Next() {
		card, err := scanReferenceCard(rows)
		if err != nil {
			return nil, err
		}
		found[card.ID] = card
	}
	return found, rows.Err()
}

func scanReferenceCard(row rowScanner) (domain.ReferenceCard, error) {
	var card domain.ReferenceCard
	var rates []byte
	if err := row.Scan(&card.ID, &card.Slug, &card.Issuer, &card.Name, &card.Network,
		&card.RewardsType, &card.AnnualFeeCents, &card.OpenCardProductID, &rates, &card.TermsStatus, &card.SourceURL,
		&card.SourceCapturedOn, &card.Disclaimer, &card.CatalogCardID); err != nil {
		return domain.ReferenceCard{}, fmt.Errorf("scan reference card: %w", err)
	}
	if err := json.Unmarshal(rates, &card.RewardRates); err != nil {
		return domain.ReferenceCard{}, fmt.Errorf("decode reference rates: %w", err)
	}
	return card, nil
}

// resolveOnboardingCards turns index picks into wallet cards. A product that is
// already vetted keeps its sourced terms. Otherwise an owned user_supplied card
// is created: with the user's own terms when supplied, or with conservative community terms when available if they skipped.
func (p *Postgres) resolveOnboardingCards(ctx context.Context, userID string, picks []domain.OnboardingCard, existing []string) ([]string, error) {
	ids := make([]string, 0, len(picks)+len(existing))
	ids = append(ids, existing...)
	byID := map[string]bool{}
	for _, id := range ids {
		byID[id] = true
	}
	if len(picks) == 0 {
		return ids, nil
	}
	wanted := make([]string, 0, len(picks))
	for _, pick := range picks {
		wanted = append(wanted, pick.ReferenceID)
	}
	references, err := p.referenceCardsByID(ctx, wanted)
	if err != nil {
		return nil, err
	}
	seen := map[string]bool{}
	for _, pick := range picks {
		reference, ok := references[pick.ReferenceID]
		if !ok {
			return nil, ErrNotFound
		}
		// Never create a second copy of a product the vetted catalog already
		// models: its sourced terms are better than anything a user types.
		if reference.CatalogCardID != "" {
			if !byID[reference.CatalogCardID] {
				ids = append(ids, reference.CatalogCardID)
				byID[reference.CatalogCardID] = true
			}
			continue
		}
		key := strings.ToLower(reference.Issuer + "|" + reference.Name)
		if seen[key] {
			continue
		}
		seen[key] = true
		draft := domain.CreateCustomCard{
			Name:              reference.Name,
			Issuer:            reference.Issuer,
			Network:           reference.Network,
			RewardRates:       map[string]float64{},
			TravelScope:       "none",
			RewardsType:       reference.RewardsType,
			MinimumCreditTier: "good",
			TermsUnknown:      true,
		}
		if pick.IncludeTerms {
			// The user's own terms win, because that is the card they hold.
			draft.TermsUnknown = false
			draft.AnnualFeeCents = pick.AnnualFeeCents
			draft.RewardRates = pick.RewardRates
			draft.TransferablePoints = pick.Transferable
			draft.BestUse = pick.BestUse
			draft.MinimumCreditTier = pick.MinimumTier
			draft.Benefits = []string{"Terms supplied by the cardholder"}
		} else {
			draft.Benefits = []string{"Terms not supplied; excluded from wallet score and value"}
		}
		if draft.RewardsType == "unknown" {
			draft.RewardsType = "cash_back"
		}
		created, err := p.CreateCustomCard(ctx, userID, draft)
		if err != nil {
			if errors.Is(err, ErrConflict) {
				continue
			}
			return nil, err
		}
		ids = append(ids, created.CatalogCardID)
		byID[created.CatalogCardID] = true
	}
	return ids, nil
}

// Substitutions returns approved replacements keyed by the strategy card's
// display name. They are candidates only; Bootstrap uses one exclusively when
// that replacement is already present in the member's wallet.
func (p *Postgres) Substitutions(ctx context.Context) (map[string][]domain.Substitution, error) {
	rows, err := p.pool.Query(ctx, `
SELECT target.name, replacement.id::text, replacement.name
FROM revocred.card_substitutions s
JOIN revocred.catalog_cards target ON target.id = s.strategy_card_id
JOIN revocred.catalog_cards replacement ON replacement.id = s.substitute_card_id
WHERE s.approved
  AND target.is_active AND target.owner_user_id IS NULL AND target.data_kind='issuer_snapshot'
  AND replacement.is_active AND replacement.owner_user_id IS NULL AND replacement.data_kind='issuer_snapshot'
ORDER BY target.name, replacement.name`)
	if err != nil {
		return nil, fmt.Errorf("load substitutions: %w", err)
	}
	defer rows.Close()
	result := map[string][]domain.Substitution{}
	for rows.Next() {
		var strategyName string
		var substitute domain.Substitution
		if err := rows.Scan(&strategyName, &substitute.CardID, &substitute.Name); err != nil {
			return nil, fmt.Errorf("scan substitution: %w", err)
		}
		result[strategyName] = append(result[strategyName], substitute)
	}
	return result, rows.Err()
}
