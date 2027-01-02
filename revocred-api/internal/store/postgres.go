package store

import (
	"context"
	"encoding/json"
	"errors"
	"fmt"
	"hash/fnv"
	"sort"
	"strconv"
	"strings"
	"time"
	"unicode"

	"github.com/jackc/pgx/v5"
	"github.com/jackc/pgx/v5/pgconn"
	"github.com/jackc/pgx/v5/pgxpool"
	"github.com/revocred/revocred-api/internal/carddata"
	"github.com/revocred/revocred-api/internal/domain"
	"github.com/revocred/revocred-api/internal/recommendation"
	"github.com/revocred/revocred-api/internal/scoring"
	"github.com/revocred/revocred-api/internal/strategy"
)

type postgresDB interface {
	Query(context.Context, string, ...any) (pgx.Rows, error)
	QueryRow(context.Context, string, ...any) pgx.Row
	Exec(context.Context, string, ...any) (pgconn.CommandTag, error)
	Begin(context.Context) (pgx.Tx, error)
	BeginTx(context.Context, pgx.TxOptions) (pgx.Tx, error)
}

type Postgres struct {
	pool     postgresDB
	cardData *carddata.Cache
}

// UseCardData attaches optional, independently cached product descriptions.
func (p *Postgres) UseCardData(cache *carddata.Cache) { p.cardData = cache }

func NewPostgres(pool *pgxpool.Pool) *Postgres { return &Postgres{pool: pool} }

func (p *Postgres) Ping(ctx context.Context) error {
	var ready bool
	if err := p.pool.QueryRow(ctx, `SELECT EXISTS (SELECT 1 FROM revocred.catalog_cards WHERE data_kind='issuer_snapshot' AND is_active) AND to_regprocedure('revocred.delete_account(uuid)') IS NOT NULL AND to_regclass('revocred.affiliate_offers') IS NOT NULL AND to_regclass('revocred.affiliate_click_days') IS NOT NULL AND to_regclass('revocred.issued_recommendations') IS NOT NULL AND to_regclass('revocred.reminder_states') IS NOT NULL`).Scan(&ready); err != nil {
		return err
	}
	if !ready {
		return errors.New("catalog or schema not ready")
	}
	return nil
}

func (p *Postgres) Bootstrap(ctx context.Context, userID string) (domain.Bootstrap, error) {
	issuedAt := time.Now().UTC()
	profile, err := p.GetProfile(ctx, userID)
	if err != nil {
		return domain.Bootstrap{}, err
	}
	wallet, err := p.ListWallet(ctx, userID)
	if err != nil {
		return domain.Bootstrap{}, err
	}
	catalog, err := p.ListCatalog(ctx)
	if err != nil {
		return domain.Bootstrap{}, err
	}
	recommendations, err := p.latestRecommendation(ctx, userID)
	if err != nil {
		return domain.Bootstrap{}, err
	}
	questionnaire, err := p.latestQuestionnaire(ctx, userID)
	if err != nil {
		return domain.Bootstrap{}, err
	}
	spend := map[string]int64{}
	if questionnaire != nil {
		spend = questionnaire.MonthlyCategorySpend
		questionnaire.ExistingCardIDs = []string{}
		for _, item := range wallet {
			if item.Status == "active" {
				questionnaire.ExistingCardIDs = append(questionnaire.ExistingCardIDs, item.CatalogCardID)
				if item.Card != nil {
					questionnaire.OwnedCards = append(questionnaire.OwnedCards, *item.Card)
				}
			}
		}
		// Re-evaluate against the current wallet; saved runs remain immutable audit records.
		current := recommendation.New().Recommend(*questionnaire, catalog)
		recommendations = &current
	}
	code := ""
	if profile != nil {
		code = profile.CreditCardStrategy
	}
	// A profile saved under the retired S01-S09 matrix (or with no strategy)
	// is re-derived from its latest answers. Nothing is written here; retaking
	// the questionnaire persists the ladder code.
	if _, ok := strategy.DefinitionFor(strategy.Code(code)); !ok && questionnaire != nil {
		if derived := onboardingStrategy(*questionnaire); derived != "" {
			code = derived
			if profile != nil {
				profile.CreditCardStrategy = derived
			}
		}
	}
	if recommendations != nil {
		recommendations.StrategyCode = code
	}
	completed, err := p.completedIssuedRecommendations(ctx, userID, code, wallet)
	if err != nil {
		return domain.Bootstrap{}, err
	}
	playbook := strategy.Build(code, walletNamesExcept(wallet, completed), playbookPrefs(questionnaire))
	substitutions, err := p.Substitutions(ctx)
	if err != nil {
		return domain.Bootstrap{}, err
	}
	applySubstitutions(&playbook, wallet, substitutions)
	bindPlaybookProducts(&playbook, catalog, wallet)
	restoreCompletedRecommendations(&playbook, completed, wallet)
	detachIssuedFamilyCoverage(&playbook, completed)
	bindPlaybookProducts(&playbook, catalog, wallet)
	selected := applyLadder(&playbook)
	absorbFamilyRoles(&playbook)
	if err = p.recordIssuedRecommendation(ctx, userID, code, selected, issuedAt, "bootstrap_next", ""); err != nil {
		return domain.Bootstrap{}, err
	}
	if profile != nil {
		profile.NextApplicationTarget = playbook.NextCard
	}
	scope := ""
	if questionnaire != nil {
		scope = questionnaire.TravelScope
	}
	return domain.Bootstrap{
		Catalog:               catalog,
		Profile:               profile,
		Wallet:                wallet,
		LatestRecommendations: recommendations,
		LatestQuestionnaire:   questionnaire,
		WalletMetrics:         scoring.Metrics(wallet, spend, scope),
		Playbook:              &playbook,
		QuickPrompts: []string{
			"What card should I use for groceries?",
			"What should I apply for next?",
			"How do I maximize travel?",
		},
	}, nil
}

const catalogQuery = `
SELECT c.id::text, c.slug, c.issuer, c.network, c.name,
       v.summary, v.best_use, v.annual_fee_cents, v.reward_rates, v.benefits,
       v.transferable_points, v.travel_scope, v.minimum_credit_tier, v.rewards_type,
       v.first_year_bonus_estimate_cents, v.annual_benefit_estimate_cents,
       v.dataset_version, c.terms_unknown, s.name, COALESCE(s.url, ''), s.disclaimer, s.published_at, v.created_at
FROM revocred.catalog_cards c
JOIN LATERAL (
    SELECT cv.* FROM revocred.card_catalog_versions cv
    WHERE cv.catalog_card_id = c.id
    ORDER BY cv.created_at DESC, cv.id DESC LIMIT 1
) v ON true
JOIN revocred.catalog_sources s ON s.id = v.source_id
WHERE c.is_active = true AND c.owner_user_id IS NULL AND c.data_kind = 'issuer_snapshot'
ORDER BY c.issuer, c.name`

func (p *Postgres) ListCatalog(ctx context.Context) ([]domain.CatalogCard, error) {
	rows, err := p.pool.Query(ctx, catalogQuery)
	if err != nil {
		return nil, fmt.Errorf("list catalog: %w", err)
	}
	defer rows.Close()

	cards := make([]domain.CatalogCard, 0)
	for rows.Next() {
		card, err := scanCatalogCard(rows)
		if err != nil {
			return nil, fmt.Errorf("scan catalog card: %w", err)
		}
		if p.cardData != nil {
			card.CommunityData = p.cardData.Get(card.ID)
		}
		cards = append(cards, card)
	}
	if err := rows.Err(); err != nil {
		return nil, fmt.Errorf("iterate catalog: %w", err)
	}
	return cards, nil
}

type rowScanner interface {
	Scan(dest ...any) error
}

func scanCatalogCard(row rowScanner) (domain.CatalogCard, error) {
	var card domain.CatalogCard
	var ratesJSON, benefitsJSON []byte
	err := row.Scan(
		&card.ID, &card.Slug, &card.Issuer, &card.Network, &card.Name,
		&card.Summary, &card.BestUse, &card.AnnualFeeCents, &ratesJSON, &benefitsJSON,
		&card.TransferablePoints, &card.TravelScope, &card.MinimumCreditTier, &card.RewardsType,
		&card.FirstYearBonusCents, &card.AnnualBenefitValue, &card.DatasetVersion, &card.TermsUnknown,
		&card.SourceName, &card.SourceURL, &card.SourceDisclaimer, &card.SourcePublishedAt, &card.CatalogVersionCreated,
	)
	if err != nil {
		return domain.CatalogCard{}, err
	}
	if err := json.Unmarshal(ratesJSON, &card.RewardRates); err != nil {
		return domain.CatalogCard{}, fmt.Errorf("decode reward rates: %w", err)
	}
	if err := json.Unmarshal(benefitsJSON, &card.Benefits); err != nil {
		return domain.CatalogCard{}, fmt.Errorf("decode benefits: %w", err)
	}
	return card, nil
}

func (p *Postgres) GetProfile(ctx context.Context, userID string) (*domain.Profile, error) {
	var profile domain.Profile
	err := p.pool.QueryRow(ctx, `
SELECT user_id::text, display_name, credit_card_strategy, goal, top_spend_categories,
       next_application_target, rewards_goal, travel_scope, created_at, updated_at
FROM revocred.profiles WHERE user_id = $1`, userID).Scan(
		&profile.UserID, &profile.DisplayName, &profile.CreditCardStrategy, &profile.Goal,
		&profile.TopSpendCategories, &profile.NextApplicationTarget, &profile.RewardsGoal,
		&profile.TravelScope, &profile.CreatedAt, &profile.UpdatedAt,
	)
	if errors.Is(err, pgx.ErrNoRows) {
		return nil, nil
	}
	if err != nil {
		return nil, fmt.Errorf("get profile: %w", err)
	}
	return &profile, nil
}

func (p *Postgres) UpsertProfile(ctx context.Context, userID string, profile domain.Profile) (domain.Profile, error) {
	if profile.TopSpendCategories == nil {
		profile.TopSpendCategories = []string{}
	}
	err := p.pool.QueryRow(ctx, `
INSERT INTO revocred.profiles (
    user_id, display_name, credit_card_strategy, goal, top_spend_categories,
    next_application_target, rewards_goal, travel_scope
) VALUES ($1, $2, $3, $4, $5, $6, $7, $8)
ON CONFLICT (user_id) DO UPDATE SET
    display_name = EXCLUDED.display_name,
    credit_card_strategy = EXCLUDED.credit_card_strategy,
    goal = EXCLUDED.goal,
    top_spend_categories = EXCLUDED.top_spend_categories,
    next_application_target = EXCLUDED.next_application_target,
    rewards_goal = EXCLUDED.rewards_goal,
    travel_scope = EXCLUDED.travel_scope,
    updated_at = now()
RETURNING user_id::text, created_at, updated_at`,
		userID, profile.DisplayName, profile.CreditCardStrategy, profile.Goal,
		profile.TopSpendCategories, profile.NextApplicationTarget, profile.RewardsGoal, profile.TravelScope,
	).Scan(&profile.UserID, &profile.CreatedAt, &profile.UpdatedAt)
	if err != nil {
		return domain.Profile{}, fmt.Errorf("upsert profile: %w", err)
	}
	return profile, nil
}

func (p *Postgres) ListWallet(ctx context.Context, userID string) ([]domain.WalletCard, error) {
	rows, err := p.pool.Query(ctx, `
SELECT w.id::text, w.user_id::text, w.catalog_card_id::text, w.nickname, w.status, w.opened_on, w.renewal_month, w.created_at,
       c.id::text, c.slug, c.issuer, c.network, c.name,
       v.summary, v.best_use, v.annual_fee_cents, v.reward_rates, v.benefits,
       v.transferable_points, v.travel_scope, v.minimum_credit_tier, v.rewards_type,
       v.first_year_bonus_estimate_cents, v.annual_benefit_estimate_cents,
       v.dataset_version, c.terms_unknown, s.name, COALESCE(s.url, ''), s.disclaimer, s.published_at, v.created_at,
       COALESCE(r.opencard_product_id, r.slug, '')
FROM revocred.wallet_cards w
JOIN revocred.catalog_cards c ON c.id = w.catalog_card_id
LEFT JOIN revocred.card_reference_index r ON r.id = c.reference_card_id
JOIN LATERAL (
    SELECT cv.* FROM revocred.card_catalog_versions cv
    WHERE cv.catalog_card_id = c.id
    ORDER BY cv.created_at DESC, cv.id DESC LIMIT 1
) v ON true
JOIN revocred.catalog_sources s ON s.id = v.source_id
WHERE w.user_id = $1
ORDER BY w.created_at DESC`, userID)
	if err != nil {
		return nil, fmt.Errorf("list wallet: %w", err)
	}
	defer rows.Close()

	wallet := make([]domain.WalletCard, 0)
	for rows.Next() {
		var item domain.WalletCard
		var card domain.CatalogCard
		var ratesJSON, benefitsJSON []byte
		var referenceSlug string
		err := rows.Scan(
			&item.ID, &item.UserID, &item.CatalogCardID, &item.Nickname, &item.Status, &item.OpenedOn, &item.RenewalMonth, &item.CreatedAt,
			&card.ID, &card.Slug, &card.Issuer, &card.Network, &card.Name,
			&card.Summary, &card.BestUse, &card.AnnualFeeCents, &ratesJSON, &benefitsJSON,
			&card.TransferablePoints, &card.TravelScope, &card.MinimumCreditTier, &card.RewardsType,
			&card.FirstYearBonusCents, &card.AnnualBenefitValue, &card.DatasetVersion, &card.TermsUnknown,
			&card.SourceName, &card.SourceURL, &card.SourceDisclaimer, &card.SourcePublishedAt, &card.CatalogVersionCreated,
			&referenceSlug,
		)
		if err != nil {
			return nil, fmt.Errorf("scan wallet: %w", err)
		}
		if err := json.Unmarshal(ratesJSON, &card.RewardRates); err != nil {
			return nil, fmt.Errorf("decode wallet reward rates: %w", err)
		}
		if err := json.Unmarshal(benefitsJSON, &card.Benefits); err != nil {
			return nil, fmt.Errorf("decode wallet benefits: %w", err)
		}
		if p.cardData != nil {
			card.CommunityData = p.cardData.Get(card.ID)
		}
		// A search pick saved without terms is scored with community terms
		// when its product maps conservatively; otherwise it stays unscored.
		terms := p.communityTermsFor(referenceSlug)
		useReferenceCurrency(&card, terms)
		applyCommunityTerms(&card, terms)
		item.Card = &card
		wallet = append(wallet, item)
	}
	if err := rows.Err(); err != nil {
		return nil, fmt.Errorf("iterate wallet: %w", err)
	}
	return wallet, nil
}

func (p *Postgres) CreateWalletCard(ctx context.Context, userID string, input domain.CreateWalletCard) (domain.WalletCard, error) {
	var item domain.WalletCard
	err := p.pool.QueryRow(ctx, `
INSERT INTO revocred.wallet_cards (user_id, catalog_card_id, nickname, status, opened_on, renewal_month)
SELECT $1, id, $3, $4, $5, $6 FROM revocred.catalog_cards
WHERE id = $2 AND is_active AND (owner_user_id IS NULL OR owner_user_id = $1)
RETURNING id::text, user_id::text, catalog_card_id::text, nickname, status, opened_on, renewal_month, created_at`,
		userID, input.CatalogCardID, input.Nickname, input.Status, input.OpenedOn, input.RenewalMonth,
	).Scan(&item.ID, &item.UserID, &item.CatalogCardID, &item.Nickname, &item.Status, &item.OpenedOn, &item.RenewalMonth, &item.CreatedAt)
	if err != nil {
		if errors.Is(err, pgx.ErrNoRows) {
			return domain.WalletCard{}, ErrNotFound
		}
		var pgErr *pgconn.PgError
		if errors.As(err, &pgErr) {
			switch pgErr.Code {
			case "54000":
				return domain.WalletCard{}, ErrQuota
			case "23505":
				return domain.WalletCard{}, ErrConflict
			case "23503", "22P02":
				return domain.WalletCard{}, ErrNotFound
			}
		}
		return domain.WalletCard{}, fmt.Errorf("create wallet card: %w", err)
	}
	return item, nil
}

func (p *Postgres) CreateCustomCard(ctx context.Context, userID string, input domain.CreateCustomCard) (domain.WalletCard, error) {
	tx, err := p.pool.BeginTx(ctx, pgx.TxOptions{})
	if err != nil {
		return domain.WalletCard{}, fmt.Errorf("begin custom card: %w", err)
	}
	defer func() { _ = tx.Rollback(ctx) }()

	slug := customSlug(input.Name)
	var cardID, referenceSlug string
	// Two banks can sell a card under one name; only the same bank's card is a
	// duplicate. It may hold the plain slug or the one with its bank.
	rows, err := tx.Query(ctx, `SELECT slug, issuer FROM revocred.catalog_cards WHERE owner_user_id = $1 AND slug IN ($2, $3)`, userID, slug, issuerSlug(slug, input.Issuer))
	if err != nil {
		return domain.WalletCard{}, fmt.Errorf("check custom card name: %w", err)
	}
	sameName, err := pgx.CollectRows(rows, pgx.RowToStructByPos[struct{ Slug, Issuer string }])
	if err != nil {
		return domain.WalletCard{}, fmt.Errorf("check custom card name: %w", err)
	}
	for _, other := range sameName {
		if strings.EqualFold(strings.TrimSpace(other.Issuer), strings.TrimSpace(input.Issuer)) {
			return domain.WalletCard{}, ErrConflict
		}
	}
	if len(sameName) > 0 {
		slug = issuerSlug(slug, input.Issuer)
	}
	// Link the card to the search-index row with the exact same issuer and
	// name, if any. The link identifies the product; it never overrides terms
	// the cardholder entered.
	err = tx.QueryRow(ctx, `
INSERT INTO revocred.catalog_cards (slug, issuer, network, name, owner_user_id, data_kind, terms_unknown, reference_card_id)
VALUES ($1, $2, $3, $4, $5, 'user_supplied', $6,
        (SELECT r.id FROM revocred.card_reference_index r
         WHERE r.is_active AND lower(r.issuer) = lower($2) AND lower(r.name) = lower($4)))
RETURNING id::text, COALESCE((SELECT r.slug FROM revocred.card_reference_index r WHERE r.id = reference_card_id), '')`,
		slug, input.Issuer, input.Network, input.Name, userID, input.TermsUnknown).Scan(&cardID, &referenceSlug)
	if err != nil {
		var pgErr *pgconn.PgError
		if errors.As(err, &pgErr) && pgErr.Code == "23505" {
			return domain.WalletCard{}, ErrConflict
		}
		if errors.As(err, &pgErr) && pgErr.Code == "54000" {
			return domain.WalletCard{}, ErrQuota
		}
		return domain.WalletCard{}, fmt.Errorf("insert custom catalog card: %w", err)
	}
	if input.Benefits == nil {
		input.Benefits = []string{}
	}
	if input.RewardRates == nil {
		input.RewardRates = map[string]float64{}
	}
	ratesJSON, err := json.Marshal(input.RewardRates)
	if err != nil {
		return domain.WalletCard{}, fmt.Errorf("encode custom rates: %w", err)
	}
	benefitsJSON, err := json.Marshal(input.Benefits)
	if err != nil {
		return domain.WalletCard{}, fmt.Errorf("encode custom benefits: %w", err)
	}
	_, err = tx.Exec(ctx, `
INSERT INTO revocred.card_catalog_versions (
    catalog_card_id, source_id, dataset_version, summary, best_use, annual_fee_cents,
    reward_rates, benefits, transferable_points, travel_scope, minimum_credit_tier,
    rewards_type
) VALUES ($1, '10000000-0000-4000-8000-000000000002', 'user-supplied', $2, $3, $4, $5, $6, $7, $8, $9, $10)`,
		cardID, "User-supplied card terms.", input.BestUse, input.AnnualFeeCents,
		ratesJSON, benefitsJSON, input.TransferablePoints, input.TravelScope,
		input.MinimumCreditTier, input.RewardsType)
	if err != nil {
		return domain.WalletCard{}, fmt.Errorf("insert custom catalog version: %w", err)
	}
	var item domain.WalletCard
	err = tx.QueryRow(ctx, `
INSERT INTO revocred.wallet_cards (user_id, catalog_card_id, nickname, status)
VALUES ($1, $2, $3, 'active')
RETURNING id::text, user_id::text, catalog_card_id::text, nickname, status, opened_on, created_at`,
		userID, cardID, input.Nickname,
	).Scan(&item.ID, &item.UserID, &item.CatalogCardID, &item.Nickname, &item.Status, &item.OpenedOn, &item.CreatedAt)
	if err != nil {
		var pgErr *pgconn.PgError
		if errors.As(err, &pgErr) && pgErr.Code == "54000" {
			return domain.WalletCard{}, ErrQuota
		}
		return domain.WalletCard{}, fmt.Errorf("insert custom wallet card: %w", err)
	}
	if err := tx.Commit(ctx); err != nil {
		return domain.WalletCard{}, fmt.Errorf("commit custom card: %w", err)
	}
	item.Card = &domain.CatalogCard{
		ID: cardID, Slug: slug, Issuer: input.Issuer, Network: input.Network, Name: input.Name,
		Summary: "User-supplied card terms.", BestUse: input.BestUse, AnnualFeeCents: input.AnnualFeeCents,
		RewardRates: input.RewardRates, Benefits: input.Benefits, TransferablePoints: input.TransferablePoints,
		TravelScope: input.TravelScope, MinimumCreditTier: input.MinimumCreditTier, RewardsType: input.RewardsType,
		DatasetVersion: "user-supplied", SourceName: "User-supplied card terms",
		SourceDisclaimer: "Entered by the user. Not verified against issuer documents. Educational use only.",
		TermsUnknown:     input.TermsUnknown,
	}
	terms := p.communityTermsFor(referenceSlug)
	useReferenceCurrency(item.Card, terms)
	applyCommunityTerms(item.Card, terms)
	return item, nil
}

// issuerSlug keeps a second card with the same name apart from the first.
func issuerSlug(slug, issuer string) string {
	sum := fnv.New32a()
	_, _ = sum.Write([]byte(strings.ToLower(strings.TrimSpace(issuer))))
	if len(slug) > 31 {
		slug = strings.TrimRight(slug[:31], "-")
	}
	return fmt.Sprintf("%s-%08x", slug, sum.Sum32())
}

func customSlug(name string) string {
	var b strings.Builder
	b.WriteString("custom-")
	for _, r := range strings.ToLower(name) {
		if (r >= 'a' && r <= 'z') || (r >= '0' && r <= '9') {
			b.WriteRune(r)
		} else if (r == ' ' || r == '-') && !strings.HasSuffix(b.String(), "-") {
			b.WriteByte('-')
		}
	}
	slug := strings.Trim(b.String(), "-")
	if len(slug) < 8 {
		slug = slug + "card"
	}
	if len(slug) > 40 {
		slug = slug[:40]
	}
	return strings.Trim(slug, "-")
}

func (p *Postgres) DeleteWalletCard(ctx context.Context, userID, walletCardID string) error {
	tx, err := p.pool.Begin(ctx)
	if err != nil {
		return err
	}
	defer func() { _ = tx.Rollback(ctx) }()
	var cardID string
	err = tx.QueryRow(ctx, `DELETE FROM revocred.wallet_cards WHERE id = $1 AND user_id = $2 RETURNING catalog_card_id::text`, walletCardID, userID).Scan(&cardID)
	if err != nil {
		if errors.Is(err, pgx.ErrNoRows) {
			return ErrNotFound
		}
		var pgErr *pgconn.PgError
		if errors.As(err, &pgErr) && pgErr.Code == "22P02" {
			return ErrNotFound
		}
		return fmt.Errorf("delete wallet card: %w", err)
	}
	if _, err = tx.Exec(ctx, `DELETE FROM revocred.catalog_cards WHERE id = $1 AND owner_user_id = $2`, cardID, userID); err != nil {
		return err
	}
	return tx.Commit(ctx)
}

func (p *Postgres) SaveRecommendation(ctx context.Context, userID string, input domain.RecommendationInput, result domain.RecommendationResult) (domain.RecommendationResult, error) {
	if input.ExistingCardIDs == nil {
		input.ExistingCardIDs = []string{}
	}
	if result.Exclusions == nil {
		result.Exclusions = []domain.RecommendationExclusion{}
	}
	if result.CatalogSnapshot == nil {
		result.CatalogSnapshot = []domain.CatalogCard{}
	}
	tx, err := p.pool.BeginTx(ctx, pgx.TxOptions{})
	if err != nil {
		return domain.RecommendationResult{}, fmt.Errorf("begin recommendation transaction: %w", err)
	}
	defer func() { _ = tx.Rollback(ctx) }()

	spendJSON, err := json.Marshal(input.MonthlyCategorySpend)
	if err != nil {
		return domain.RecommendationResult{}, fmt.Errorf("encode questionnaire spend: %w", err)
	}
	var questionnaireID string
	err = tx.QueryRow(ctx, `
INSERT INTO revocred.questionnaire_responses (
    user_id, monthly_category_spend, fee_tolerance_cents, travel_scope,
    rewards_goal, credit_tier, existing_card_ids, life_stage, ideal_card_count, travel_focus
) VALUES ($1, $2, $3, $4, $5, $6, $7, $8, $9, $10)
RETURNING id::text`, userID, spendJSON, input.FeeToleranceCents, input.TravelScope,
		input.RewardsGoal, input.CreditTier, input.ExistingCardIDs, input.LifeStage,
		input.IdealCardCount, input.TravelFocus).Scan(&questionnaireID)
	if err != nil {
		return domain.RecommendationResult{}, fmt.Errorf("save questionnaire: %w", err)
	}

	// The ladder, not the modeled rank, decides the next application. Build it
	// on this transaction so the saved target and issued card match what the
	// next Bootstrap shows.
	recorder := &Postgres{pool: transactionDB{tx}}
	next, err := recorder.ladderNext(ctx, userID, result.StrategyCode, input)
	if err != nil {
		return domain.RecommendationResult{}, err
	}
	categories, goal := questionnaireProfile(input)
	target := ""
	if next != nil {
		target = next.CardName
	}
	_, err = tx.Exec(ctx, `
INSERT INTO revocred.profiles (
	user_id, credit_card_strategy, goal, top_spend_categories, next_application_target, rewards_goal, travel_scope, display_name
) VALUES ($1, $2, $3, $4, $5, $6, $7, $8)
ON CONFLICT (user_id) DO UPDATE SET
	credit_card_strategy = EXCLUDED.credit_card_strategy,
	goal = EXCLUDED.goal,
    top_spend_categories = EXCLUDED.top_spend_categories,
    next_application_target = EXCLUDED.next_application_target,
    rewards_goal = EXCLUDED.rewards_goal,
    travel_scope = EXCLUDED.travel_scope,
    -- An empty submission must not erase a name already on file.
    display_name = COALESCE(NULLIF(EXCLUDED.display_name, ''), revocred.profiles.display_name),
    updated_at = now()`, userID, result.StrategyCode, goal, categories, target, input.RewardsGoal, input.TravelScope, strings.TrimSpace(input.DisplayName))
	if err != nil {
		return domain.RecommendationResult{}, fmt.Errorf("update profile from questionnaire: %w", err)
	}

	exclusionsJSON, err := json.Marshal(result.Exclusions)
	if err != nil {
		return domain.RecommendationResult{}, fmt.Errorf("encode recommendation exclusions: %w", err)
	}
	snapshotJSON, err := json.Marshal(result.CatalogSnapshot)
	if err != nil {
		return domain.RecommendationResult{}, err
	}
	err = tx.QueryRow(ctx, `
INSERT INTO revocred.recommendation_runs (
    user_id, questionnaire_response_id, engine_version, dataset_version, exclusions, catalog_snapshot
) VALUES ($1, $2, $3, $4, $5, $6)
RETURNING id::text, created_at`, userID, questionnaireID, result.EngineVersion,
		result.DatasetVersion, exclusionsJSON, snapshotJSON).Scan(&result.RunID, &result.CreatedAt)
	if err != nil {
		return domain.RecommendationResult{}, fmt.Errorf("save recommendation run: %w", err)
	}

	for _, item := range result.Items {
		reasonsJSON, marshalErr := json.Marshal(item.Reasons)
		if marshalErr != nil {
			return domain.RecommendationResult{}, fmt.Errorf("encode recommendation reasons: %w", marshalErr)
		}
		_, err = tx.Exec(ctx, `
INSERT INTO revocred.recommendation_items (
    recommendation_run_id, catalog_card_id, rank, score,
    first_year_estimate_cents, ongoing_annual_estimate_cents, reasons
) VALUES ($1, $2, $3, $4, $5, $6, $7)`, result.RunID, item.CardID, item.Rank, item.Score,
			item.FirstYearEstimate, item.OngoingEstimate, reasonsJSON)
		if err != nil {
			return domain.RecommendationResult{}, fmt.Errorf("save recommendation item: %w", err)
		}
	}
	if next != nil {
		if err = recorder.recordIssuedRecommendation(ctx, userID, result.StrategyCode, next, result.CreatedAt, "saved_next", result.RunID); err != nil {
			return domain.RecommendationResult{}, err
		}
	}
	if err := tx.Commit(ctx); err != nil {
		return domain.RecommendationResult{}, fmt.Errorf("commit recommendation: %w", err)
	}
	return result, nil
}

// applySubstitutions marks a strategy role covered only when the person already
// owns an explicitly approved replacement. It never advertises an unowned
// substitute and it keeps the original strategy card as the role identity.
func applySubstitutions(playbook *strategy.Playbook, wallet []domain.WalletCard, substitutions map[string][]domain.Substitution) {
	if len(substitutions) == 0 {
		return
	}
	ownedByName := map[string]string{}
	for _, item := range wallet {
		if item.Status == "active" && item.Card != nil {
			ownedByName[normalizeCardName(item.Card.Name)] = item.Card.Name
		}
	}
	used := map[string]bool{}
	for i := range playbook.Steps {
		step := &playbook.Steps[i]
		if step.Status == "have" {
			used[normalizeCardName(step.CoveredBy)] = true
			continue
		}
		for _, substitute := range substitutions[step.Name] {
			ownedName, ok := ownedByName[normalizeCardName(substitute.Name)]
			if !ok {
				continue
			}
			step.Status = "have"
			step.CoveredBy = ownedName
			step.Note = "Keep your " + ownedName + "; it covers the " + step.Name + " role in this strategy."
			used[normalizeCardName(ownedName)] = true
			break
		}
	}
	if len(used) > 0 {
		kept := playbook.Unused[:0]
		for _, card := range playbook.Unused {
			if !used[normalizeCardName(card.Name)] {
				kept = append(kept, card)
			}
		}
		playbook.Unused = kept
	}
}

func questionnaireProfile(input domain.RecommendationInput) ([]string, string) {
	type categorySpend struct {
		category string
		spend    int64
	}
	spending := make([]categorySpend, 0, len(input.MonthlyCategorySpend))
	for category, spend := range input.MonthlyCategorySpend {
		if spend > 0 {
			spending = append(spending, categorySpend{category: category, spend: spend})
		}
	}
	sort.Slice(spending, func(i, j int) bool {
		if spending[i].spend == spending[j].spend {
			return spending[i].category < spending[j].category
		}
		return spending[i].spend > spending[j].spend
	})
	if len(spending) > 3 {
		spending = spending[:3]
	}
	categories := make([]string, len(spending))
	for i, item := range spending {
		categories[i] = item.category
	}
	goal := "Build a stronger " + strings.ReplaceAll(input.RewardsGoal, "_", " ") + " wallet"
	return categories, goal
}

// ladderNext builds the member's ladder against their current wallet and
// returns its next card, exactly as Bootstrap would issue it.
func (p *Postgres) ladderNext(ctx context.Context, userID, code string, input domain.RecommendationInput) (*domain.RecommendationItem, error) {
	if _, ok := strategy.DefinitionFor(strategy.Code(code)); !ok {
		return nil, nil
	}
	wallet, err := p.ListWallet(ctx, userID)
	if err != nil {
		return nil, err
	}
	catalog, err := p.ListCatalog(ctx)
	if err != nil {
		return nil, err
	}
	substitutions, err := p.Substitutions(ctx)
	if err != nil {
		return nil, err
	}
	playbook := strategy.Build(code, walletNames(wallet), playbookPrefs(&input))
	applySubstitutions(&playbook, wallet, substitutions)
	bindPlaybookProducts(&playbook, catalog, wallet)
	return applyLadder(&playbook), nil
}

// applyLadder makes the strategy ladder, not the modeled ranking, choose the
// next application: the first ladder card the member does not hold. Spending
// amounts never reorder or remove ladder cards. The returned item is the
// issued next card, or nil when every ladder card is held or the next card is
// missing from the catalog.
func applyLadder(playbook *strategy.Playbook) *domain.RecommendationItem {
	playbook.NextCard = ""
	// A card outside the ladder may still be best for some spending.
	playbook.Unused = []strategy.UnusedCard{}
	var selected *domain.RecommendationItem
	for i := range playbook.Steps {
		step := &playbook.Steps[i]
		if step.Status == "have" {
			continue
		}
		if playbook.NextCard == "" {
			step.Status = "next"
			playbook.NextCard = step.Name
			if step.CardID != "" {
				selected = &domain.RecommendationItem{CardID: step.CardID, CardName: step.Name, Reasons: ladderReasons(*playbook, *step)}
			}
			continue
		}
		step.Status = "later"
	}
	strategy.RefreshPreStep(playbook)
	strategy.Schedule(playbook)
	return selected
}

// ladderReasons explains the next card in the ladder's own terms.
func ladderReasons(playbook strategy.Playbook, step strategy.PlaybookStep) []string {
	reasons := []string{"Card " + strconv.Itoa(step.Position) + " in your " + playbook.Title + " strategy ladder."}
	if step.Use != "" {
		reasons = append(reasons, step.Use)
	}
	if step.AddedFor == "housing" {
		reasons = append(reasons, "Added because you pay rent or a mortgage.")
	}
	return reasons
}

func normalizeCardName(value string) string {
	return strings.Map(func(r rune) rune {
		if unicode.IsLetter(r) || unicode.IsDigit(r) {
			return unicode.ToLower(r)
		}
		return -1
	}, value)
}

func walletNames(wallet []domain.WalletCard) []string {
	names := make([]string, 0, len(wallet))
	for _, item := range wallet {
		if item.Status != "active" || item.Card == nil {
			continue
		}
		names = append(names, strategy.HeldName(item.Card.Issuer, item.Card.Name))
	}
	return names
}

func playbookPrefs(input *domain.RecommendationInput) *strategy.Preferences {
	if input == nil {
		return nil
	}
	return &strategy.Preferences{
		CreditTier:   input.CreditTier,
		Goal:         strategy.Goal(input.RewardsGoal),
		TravelFocus:  strategy.TravelFocus(input.TravelFocus),
		HousingCents: housingCents(input.MonthlyCategorySpend),
	}
}

// housingCents is the monthly rent or mortgage. Both questionnaire keys count.
func housingCents(spend map[string]int64) int64 {
	return max(0, spend["housing"]) + max(0, spend["rent"])
}

func (p *Postgres) latestQuestionnaire(ctx context.Context, userID string) (*domain.RecommendationInput, error) {
	var input domain.RecommendationInput
	var spendJSON []byte
	err := p.pool.QueryRow(ctx, `
SELECT monthly_category_spend, fee_tolerance_cents, travel_scope, rewards_goal,
       credit_tier, existing_card_ids, life_stage, ideal_card_count, travel_focus
FROM revocred.questionnaire_responses
WHERE user_id = $1 ORDER BY created_at DESC, id DESC LIMIT 1`, userID).Scan(
		&spendJSON, &input.FeeToleranceCents, &input.TravelScope, &input.RewardsGoal,
		&input.CreditTier, &input.ExistingCardIDs, &input.LifeStage,
		&input.IdealCardCount, &input.TravelFocus,
	)
	if errors.Is(err, pgx.ErrNoRows) {
		return nil, nil
	}
	if err != nil {
		return nil, fmt.Errorf("get latest questionnaire: %w", err)
	}
	if err := json.Unmarshal(spendJSON, &input.MonthlyCategorySpend); err != nil {
		return nil, fmt.Errorf("decode latest questionnaire spend: %w", err)
	}
	return &input, nil
}

func (p *Postgres) latestRecommendation(ctx context.Context, userID string) (*domain.RecommendationResult, error) {
	var result domain.RecommendationResult
	var exclusionsJSON []byte
	err := p.pool.QueryRow(ctx, `
SELECT id::text, engine_version, dataset_version, exclusions, created_at
FROM revocred.recommendation_runs WHERE user_id = $1 ORDER BY created_at DESC, id DESC LIMIT 1`, userID).Scan(
		&result.RunID, &result.EngineVersion, &result.DatasetVersion, &exclusionsJSON, &result.CreatedAt,
	)
	if errors.Is(err, pgx.ErrNoRows) {
		return nil, nil
	}
	if err != nil {
		return nil, fmt.Errorf("get latest recommendation: %w", err)
	}
	if err := json.Unmarshal(exclusionsJSON, &result.Exclusions); err != nil {
		return nil, fmt.Errorf("decode recommendation exclusions: %w", err)
	}
	rows, err := p.pool.Query(ctx, `
SELECT ri.catalog_card_id::text, c.slug, c.name, ri.score,
       ri.first_year_estimate_cents, ri.ongoing_annual_estimate_cents, ri.reasons, ri.rank
FROM revocred.recommendation_items ri
JOIN revocred.catalog_cards c ON c.id = ri.catalog_card_id
WHERE ri.recommendation_run_id = $1 ORDER BY ri.rank`, result.RunID)
	if err != nil {
		return nil, fmt.Errorf("list recommendation items: %w", err)
	}
	defer rows.Close()
	result.Items = make([]domain.RecommendationItem, 0)
	for rows.Next() {
		var item domain.RecommendationItem
		var reasonsJSON []byte
		if err := rows.Scan(&item.CardID, &item.CardSlug, &item.CardName, &item.Score,
			&item.FirstYearEstimate, &item.OngoingEstimate, &reasonsJSON, &item.Rank); err != nil {
			return nil, fmt.Errorf("scan recommendation item: %w", err)
		}
		if err := json.Unmarshal(reasonsJSON, &item.Reasons); err != nil {
			return nil, fmt.Errorf("decode recommendation reasons: %w", err)
		}
		result.Items = append(result.Items, item)
	}
	if err := rows.Err(); err != nil {
		return nil, fmt.Errorf("iterate recommendation items: %w", err)
	}
	return &result, nil
}

func (p *Postgres) ListMessages(ctx context.Context, userID string, limit int) ([]domain.ChatMessage, error) {
	rows, err := p.pool.Query(ctx, `
SELECT id::text, role, content, blocks, COALESCE(mode, ''), created_at FROM (
    SELECT id, role, content, blocks, mode, created_at, sequence
    FROM revocred.chat_messages WHERE user_id = $1
    ORDER BY sequence DESC LIMIT $2
) recent ORDER BY sequence`, userID, limit)
	if err != nil {
		return nil, fmt.Errorf("list chat messages: %w", err)
	}
	defer rows.Close()
	messages := make([]domain.ChatMessage, 0)
	for rows.Next() {
		var message domain.ChatMessage
		if err := rows.Scan(&message.ID, &message.Role, &message.Content, &message.Blocks, &message.Mode, &message.CreatedAt); err != nil {
			return nil, fmt.Errorf("scan chat message: %w", err)
		}
		messages = append(messages, message)
	}
	if err := rows.Err(); err != nil {
		return nil, fmt.Errorf("iterate chat messages: %w", err)
	}
	return messages, nil
}

func (p *Postgres) AppendChatExchange(ctx context.Context, userID, prompt, reply string, blocks json.RawMessage, mode string) ([]domain.ChatMessage, error) {
	if mode != "ai" && mode != "basic" {
		return nil, fmt.Errorf("save chat exchange: invalid mode %q", mode)
	}
	tx, err := p.pool.BeginTx(ctx, pgx.TxOptions{})
	if err != nil {
		return nil, fmt.Errorf("begin chat transaction: %w", err)
	}
	defer func() { _ = tx.Rollback(ctx) }()

	messages := make([]domain.ChatMessage, 2)
	// Only the assistant reply carries blocks and a mode; the prompt stays plain text.
	messagesIn := []struct {
		role, content string
		blocks        json.RawMessage
		mode          *string
	}{{role: "user", content: prompt}, {role: "assistant", content: reply, blocks: blocks, mode: &mode}}
	for i, message := range messagesIn {
		err := tx.QueryRow(ctx, `
INSERT INTO revocred.chat_messages (user_id, role, content, blocks, mode)
VALUES ($1, $2, $3, $4, $5)
RETURNING id::text, role, content, blocks, COALESCE(mode, ''), created_at`, userID, message.role, message.content, message.blocks, message.mode).Scan(
			&messages[i].ID, &messages[i].Role, &messages[i].Content, &messages[i].Blocks, &messages[i].Mode, &messages[i].CreatedAt,
		)
		if err != nil {
			return nil, fmt.Errorf("save %s message: %w", message.role, err)
		}
	}
	if err := tx.Commit(ctx); err != nil {
		return nil, fmt.Errorf("commit chat exchange: %w", err)
	}
	return messages, nil
}
