-- +goose Up
-- Cell phone protection on Venture X, The Platinum Card and Bilt Blue
-- (client feedback 2026-12-19, item 2). Each line below was checked on
-- 2026-12-19 against the issuer's official product page and the Guide to
-- Benefits it links to; source URLs and terms are in each source disclaimer
-- below. Other cards checked the same day are listed in
-- docs/official-application-links.md (2026-12-19 note).
--
-- Rules preserved:
-- - card_catalog_versions and catalog_sources are immutable (trigger from
--   migration 6), so this publishes a new version per card instead of editing
--   the current one. Each new version copies the previous version exactly and
--   only changes the benefits list, summary and source.
-- - Scoring is unchanged: reward_rates, annual fee and
--   first_year_bonus_estimate_cents/annual_benefit_estimate_cents are copied.
--   Cell phone protection is insurance, not a credit, and has no cash value.
-- - A new catalog version hides offers pinned to the old one (see
--   docs/official-application-links.md), so this migration republishes each
--   card's official Apply link on its new version in the same step, keeping
--   the 2026-12-06 destination URL and expiry.

INSERT INTO revocred.catalog_sources (id, name, url, disclaimer, published_at) VALUES
(
    '10000000-0000-4000-8000-000000000018',
    'Capital One Venture X cell phone protection 2026-12-19',
    'https://www.capitalone.com/credit-cards/venture-x/',
    'Carries forward the 2026-11-23 issuer audit terms unchanged. Adds cell phone protection, verified 2026-12-19 on the official Capital One Venture X product page ("If it''s stolen or damaged, you''ll get reimbursed up to $800" when you pay your cell phone bill with the card) and in the Visa Infinite Guide to Benefits that page links to (https://ecm.capitalone.com/WCM/card/benefits-guide/visa-benefits-guides/visa-infinite-english.pdf): up to $800 per claim, two claims and $1,600 per 12 months, $50 deductible, monthly bill paid with the card for the billing cycle before the incident; lost or mysteriously disappeared phones excluded. Conservative scoring model: 1 cent per mile; protections, portal-only multipliers, welcome bonuses, conditional credits and anniversary miles excluded from recommendation rankings. Verify current terms with Capital One.',
    '2026-12-19T00:00:00Z'
),
(
    '10000000-0000-4000-8000-000000000019',
    'American Express Platinum cell phone protection 2026-12-19',
    'https://www.americanexpress.com/us/credit-cards/card/platinum/',
    'Carries forward the 2026-11-23 issuer audit terms unchanged. Adds Cell Phone Protection, verified 2026-12-19 on the official Platinum Card product page and the American Express Cell Phone Protection Guide to Benefits (https://www.americanexpress.com/content/dam/amex/us/credit-cards/features-benefits/CPP_GTB_3f1bed_a11y.pdf, which lists Platinum as an eligible account): the lesser of repair or replacement cost up to $800 per claim, $50 deductible per approved claim, two approved claims per 12 months, when the line is on a wireless bill and the prior month''s bill was paid with the card; lost phones excluded. Coverage is provided by New Hampshire Insurance Company, an AIG Company. Conservative scoring model: 1 cent per point; protections, capped/portal multipliers, welcome bonuses and conditional credits excluded from recommendation rankings. Verify current terms with American Express.',
    '2026-12-19T00:00:00Z'
),
(
    '10000000-0000-4000-8000-00000000001a',
    'Bilt Blue Card cell phone protection 2026-12-19',
    'https://www.bilt.com/card/blue',
    'Carries forward the 2026-12-05 issuer audit terms unchanged. Adds Cellular Wireless Telephone Protection, listed on the official Bilt Blue Card page and verified 2026-12-19 in the Bilt Blue Card Guide to Benefits it links to (https://www.bilt.com/terms/blue-card-guide-to-benefits, World Elite Mastercard): up to $800 per claim and $1,000 per 12 months, $50 deductible per claim, two claims per 12 months, monthly cell phone bill charged to the card; coverage is excess of other insurance and is provided by New Hampshire Insurance Company, an AIG company. Bilt does not publish a minimum credit score; RevoCred models "good" as a planning assumption. Conservative scoring model: 1 cent per point; protections, housing rewards, partner bonuses, portal uplift and welcome offers excluded from recommendation rankings. Verify current terms with Bilt.',
    '2026-12-19T00:00:00Z'
);

CREATE TEMP TABLE cell_phone_20261219 (
    slug TEXT PRIMARY KEY,
    previous_dataset TEXT NOT NULL,
    source_id UUID NOT NULL,
    summary TEXT NOT NULL,
    benefit TEXT NOT NULL,
    split_from TEXT,
    split_to TEXT
);
INSERT INTO cell_phone_20261219 VALUES
(
    'venture-x', 'conservative-2026-11-23-v1', '10000000-0000-4000-8000-000000000018',
    'Audited 2026-11-23 from https://www.capitalone.com/credit-cards/venture-x/; cell phone protection verified 2026-12-19',
    'Cell phone protection (insurance, not a credit): up to $800 per claim if your phone is stolen or damaged, $50 deductible, up to 2 claims and $1,600 per 12 months; pay your monthly cell phone bill with the card to be covered. Lost phones are excluded; terms apply',
    -- Migration 32 buried this benefit in a combined line; it now has its own.
    'Global Entry or TSA PreCheck application fee credit every 4 years; cell phone protection up to $800 (terms apply); transfer miles to 15+ travel loyalty programs',
    'Global Entry or TSA PreCheck application fee credit every 4 years; transfer miles to 15+ travel loyalty programs'
),
(
    'amex-platinum', 'conservative-2026-11-23-v1', '10000000-0000-4000-8000-000000000019',
    'Audited 2026-11-23 from https://www.americanexpress.com/us/credit-cards/card/platinum/; cell phone protection verified 2026-12-19',
    'Cell phone protection (insurance, not a credit): up to $800 per claim to repair or replace a stolen or damaged phone, $50 deductible, up to 2 approved claims per 12 months; your line must be on a wireless bill paid with the card the prior month. Lost phones are excluded; terms apply',
    NULL, NULL
),
(
    'bilt-blue', 'conservative-2026-12-05-v1', '10000000-0000-4000-8000-00000000001a',
    'Audited 2026-12-05 from https://www.bilt.com/card/blue; cell phone protection verified 2026-12-19',
    'Cell phone protection (insurance, not a credit): up to $800 per claim and $1,000 per 12 months if your phone is stolen or damaged, $50 deductible, up to 2 claims per 12 months; pay your monthly cell phone bill with the card to be covered. Terms apply',
    NULL, NULL
);

-- New version = previous version with the combined line split (Venture X) and
-- the protection line inserted just before the closing "Verify current terms"
-- line. Only cards whose newest version is the expected one are touched.
INSERT INTO revocred.card_catalog_versions (
    catalog_card_id, source_id, dataset_version, summary, best_use,
    annual_fee_cents, reward_rates, benefits, transferable_points,
    travel_scope, minimum_credit_tier, rewards_type,
    first_year_bonus_estimate_cents, annual_benefit_estimate_cents, created_at
)
SELECT c.id,
       t.source_id,
       'conservative-2026-12-19-v1',
       t.summary,
       v.best_use,
       v.annual_fee_cents,
       v.reward_rates,
       jsonb_insert(
           (SELECT jsonb_agg(CASE WHEN e.value = t.split_from THEN t.split_to ELSE e.value END ORDER BY e.ordinality)
            FROM jsonb_array_elements_text(v.benefits) WITH ORDINALITY e),
           '{-1}', to_jsonb(t.benefit)),
       v.transferable_points,
       v.travel_scope,
       v.minimum_credit_tier,
       v.rewards_type,
       v.first_year_bonus_estimate_cents,
       v.annual_benefit_estimate_cents,
       GREATEST(now(), v.created_at + interval '1 second')
FROM cell_phone_20261219 t
JOIN revocred.catalog_cards c
  ON c.slug = t.slug
 AND c.owner_user_id IS NULL
 AND c.data_kind = 'issuer_snapshot'
 AND c.is_active
JOIN LATERAL (
    SELECT * FROM revocred.card_catalog_versions
    WHERE catalog_card_id = c.id
    ORDER BY created_at DESC, id DESC
    LIMIT 1
) v ON v.dataset_version = t.previous_dataset
WHERE v.benefits ->> -1 LIKE 'Verify current terms%'
  AND (t.split_from IS NULL OR v.benefits ? t.split_from)
ON CONFLICT (catalog_card_id, dataset_version) DO NOTHING;

-- Republish each card's live official Apply link on its new version: retire
-- the offer pinned to the superseded version (click history stays attached to
-- it), then publish the same destination with the same window.
CREATE TEMP TABLE cell_phone_offers_20261219 AS
SELECT o.id AS old_offer_id, o.catalog_card_id, nv.id AS new_version_id,
       o.network, o.destination_url, o.starts_at, o.ends_at
FROM revocred.card_catalog_versions nv
JOIN revocred.catalog_sources s ON s.id = nv.source_id
JOIN cell_phone_20261219 t ON t.source_id = s.id
JOIN LATERAL (
    SELECT id FROM revocred.card_catalog_versions pv
    WHERE pv.catalog_card_id = nv.catalog_card_id AND pv.id <> nv.id
    ORDER BY pv.created_at DESC, pv.id DESC
    LIMIT 1
) pv ON true
JOIN revocred.affiliate_offers o
  ON o.catalog_card_id = nv.catalog_card_id
 AND o.catalog_version_id = pv.id
 AND o.approved
 AND o.kind = 'official'
WHERE nv.dataset_version = 'conservative-2026-12-19-v1';

UPDATE revocred.affiliate_offers o SET approved = false
FROM cell_phone_offers_20261219 r
WHERE o.id = r.old_offer_id;

INSERT INTO revocred.affiliate_offers (
    catalog_card_id, catalog_version_id, network, destination_url, approved,
    reviewed_by, reviewed_at, starts_at, ends_at, kind
)
SELECT catalog_card_id, new_version_id, network, destination_url, true,
       'Republished for cell phone protection catalog version 2026-12-19 (migration 39); see docs/official-application-links.md',
       '2026-12-19T00:00:00Z', starts_at, ends_at, 'official'
FROM cell_phone_offers_20261219;

DROP TABLE cell_phone_offers_20261219;
DROP TABLE cell_phone_20261219;

-- +goose Down
-- Map each republished offer back to the offer it replaced: the newest
-- official offer pinned to the version this migration superseded.
CREATE TEMP TABLE cell_phone_down_20261219 AS
SELECT n.id AS new_offer_id, n.catalog_card_id, n.approved AS was_approved,
       (SELECT o.id FROM revocred.affiliate_offers o
        WHERE o.catalog_card_id = n.catalog_card_id
          AND o.kind = 'official'
          AND o.catalog_version_id = (
              SELECT pv.id FROM revocred.card_catalog_versions pv
              WHERE pv.catalog_card_id = n.catalog_card_id
                AND pv.dataset_version <> 'conservative-2026-12-19-v1'
              ORDER BY pv.created_at DESC, pv.id DESC
              LIMIT 1)
        ORDER BY o.created_at DESC, o.id DESC
        LIMIT 1) AS old_offer_id
FROM revocred.affiliate_offers n
WHERE n.reviewed_by = 'Republished for cell phone protection catalog version 2026-12-19 (migration 39); see docs/official-application-links.md';

-- Keep aggregate click counts by folding them into the restored offer.
INSERT INTO revocred.affiliate_click_days (offer_id, day, placement, clicks)
SELECT m.old_offer_id, d.day, d.placement, d.clicks
FROM revocred.affiliate_click_days d
JOIN cell_phone_down_20261219 m ON m.new_offer_id = d.offer_id
WHERE m.old_offer_id IS NOT NULL
ON CONFLICT (offer_id, day, placement)
DO UPDATE SET clicks = revocred.affiliate_click_days.clicks + EXCLUDED.clicks;

DELETE FROM revocred.affiliate_click_days d
USING cell_phone_down_20261219 m
WHERE d.offer_id = m.new_offer_id;

DELETE FROM revocred.affiliate_offers o
USING cell_phone_down_20261219 m
WHERE o.id = m.new_offer_id;

UPDATE revocred.affiliate_offers o SET approved = true
FROM cell_phone_down_20261219 m
WHERE o.id = m.old_offer_id
  AND m.was_approved
  AND NOT EXISTS (
      SELECT 1 FROM revocred.affiliate_offers a
      WHERE a.catalog_card_id = m.catalog_card_id AND a.approved);

DROP TABLE cell_phone_down_20261219;

DELETE FROM revocred.card_catalog_versions
WHERE dataset_version = 'conservative-2026-12-19-v1'
  AND source_id IN (
      '10000000-0000-4000-8000-000000000018',
      '10000000-0000-4000-8000-000000000019',
      '10000000-0000-4000-8000-00000000001a');

DELETE FROM revocred.catalog_sources
WHERE id IN (
    '10000000-0000-4000-8000-000000000018',
    '10000000-0000-4000-8000-000000000019',
    '10000000-0000-4000-8000-00000000001a');
