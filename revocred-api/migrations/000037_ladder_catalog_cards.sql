-- +goose Up
-- Catalog cards the client's ladder strategy names that were missing:
-- Citi Strata Premier (ladder card), Bilt Blue (housing rule) and Capital One
-- Savor (category guide). Terms were read from each issuer's official pages on
-- 2026-12-05; see docs/recommendation-engine.html for the evidence summary.
--
-- Rules preserved (same as 000032):
-- - Historical migrations, catalog_sources and card_catalog_versions are never
--   edited in place.
-- - Conservative scoring model: 1 cent per point; portal-only multipliers,
--   welcome bonuses, conditional credits and housing rewards are excluded
--   (first_year_bonus_estimate_cents = 0, annual_benefit_estimate_cents = 0).
-- - Issuers do not publish a minimum credit tier for Strata Premier or Bilt
--   Blue. minimum_credit_tier 'good' for those two is a RevoCred planning
--   assumption, stated in each source disclaimer; Savor's 'excellent' is the
--   issuer's own stated credit level.
-- - No official application links are added here: operators review and publish
--   revocred.affiliate_offers rows for these catalog versions separately.

INSERT INTO revocred.catalog_sources (id, name, url, disclaimer, published_at) VALUES
(
    '10000000-0000-4000-8000-000000000015',
    'Citi Strata Premier issuer audit 2026-12-05',
    'https://www.citi.com/credit-cards/citi-strata-premier-credit-card',
    'Verified 2026-12-05 against the official Citi Strata Premier Card product page ($95 annual fee and no foreign purchase fee from its Pricing Details; network from its FAQ). Citi does not publish a minimum credit tier; RevoCred models "good" as a planning assumption. Conservative scoring model: 1 cent per point; cititravel.com portal uplift, the Annual Hotel Benefit, welcome bonuses and housing rewards are excluded from recommendation rankings. Verify current terms with Citi.',
    '2026-12-05T00:00:00Z'
),
(
    '10000000-0000-4000-8000-000000000016',
    'Capital One Savor issuer audit 2026-12-05',
    'https://www.capitalone.com/credit-cards/savor/',
    'Verified 2026-12-05 against the official Capital One Savor Rewards product page (excellent credit, $0 annual fee). The product page does not state the card network; Mastercard is from the issuer''s public card list captured 2026-09-26. Conservative scoring model: portal-only multipliers, welcome bonuses and housing rewards are excluded from recommendation rankings. Grocery rate excludes superstores like Walmart and Target. Verify current terms with Capital One.',
    '2026-12-05T00:00:00Z'
),
(
    '10000000-0000-4000-8000-000000000017',
    'Bilt Blue Card issuer audit 2026-12-05',
    'https://www.bilt.com/card/blue',
    'Verified 2026-12-05 against the official Bilt Blue Card pages (bilt.com/card, bilt.com/card/blue), the Bilt Blue Card Rates & Fees disclosure ($0 annual fee, no foreign transaction fee) and the Bilt Rewards Card Offer Terms dated 2026-10-27. Issued by Column N.A., Member FDIC; serviced by Cardless. Bilt does not publish a minimum credit score; RevoCred models "good" as a planning assumption. Conservative scoring model: 1 cent per point; housing rewards, partner bonuses, portal uplift and welcome offers are excluded from recommendation rankings. Verify current terms with Bilt.',
    '2026-12-05T00:00:00Z'
);

INSERT INTO revocred.catalog_cards (id, slug, issuer, network, name, data_kind) VALUES
    ('20000000-0000-4000-8000-000000000022', 'strata-premier', 'Citi', 'Mastercard', 'Strata Premier', 'issuer_snapshot'),
    ('20000000-0000-4000-8000-000000000023', 'savor', 'Capital One', 'Mastercard', 'Savor', 'issuer_snapshot'),
    ('20000000-0000-4000-8000-000000000024', 'bilt-blue', 'Bilt', 'Mastercard', 'Bilt Blue', 'issuer_snapshot');

INSERT INTO revocred.card_catalog_versions (
    catalog_card_id, source_id, dataset_version, summary, best_use, annual_fee_cents,
    reward_rates, benefits, transferable_points, travel_scope, minimum_credit_tier,
    rewards_type, first_year_bonus_estimate_cents, annual_benefit_estimate_cents
) VALUES
(
    '20000000-0000-4000-8000-000000000022',
    '10000000-0000-4000-8000-000000000015',
    'conservative-2026-12-05-v1',
    'Audited 2026-12-05 from https://www.citi.com/credit-cards/citi-strata-premier-credit-card',
    'Flights, hotels, dining, groceries and gas',
    9500,
    '{"flights": 3, "hotels": 3, "dining": 3, "groceries": 3, "gas": 3, "other": 1}'::jsonb,
    '["$95 annual fee; no foreign transaction fees", "10x points on hotels, car rentals and attractions booked on cititravel.com", "3x points on air travel and other hotel purchases, at restaurants, at supermarkets, and at gas and EV charging stations; 1x on all other purchases", "$100 Annual Hotel Benefit: once per calendar year, $100 off a single hotel stay of $500 or more (excluding taxes and fees) booked through cititravel.com", "Transfer points to airline and hotel partners such as American Airlines, JetBlue and Choice Hotels (minimum transfer 1,000 points)", "Verify current terms with Citi; portal multipliers, the hotel benefit and welcome bonuses are excluded from recommendation rankings"]'::jsonb,
    true, 'both', 'good', 'travel', 0, 0
),
(
    '20000000-0000-4000-8000-000000000023',
    '10000000-0000-4000-8000-000000000016',
    'conservative-2026-12-05-v1',
    'Audited 2026-12-05 from https://www.capitalone.com/credit-cards/savor/',
    'Dining, groceries, entertainment and streaming',
    0,
    '{"dining": 3, "groceries": 3, "entertainment": 3, "streaming": 3, "other": 1}'::jsonb,
    '["$0 annual fee; no foreign transaction fees", "Unlimited 3% cash back at grocery stores (superstores like Walmart and Target excluded), on dining, entertainment and popular streaming services", "1% cash back on all other purchases", "8% cash back on Capital One Entertainment purchases and 5% on hotels, vacation rentals and rental cars booked through Capital One Travel", "For excellent credit; verify eligibility with Capital One", "Verify current terms with Capital One; portal multipliers and welcome bonuses are excluded from recommendation rankings"]'::jsonb,
    false, 'none', 'excellent', 'cash_back', 0, 0
),
(
    '20000000-0000-4000-8000-000000000024',
    '10000000-0000-4000-8000-000000000017',
    'conservative-2026-12-05-v1',
    'Audited 2026-12-05 from https://www.bilt.com/card/blue',
    'Rent or mortgage paid through Bilt',
    0,
    '{"other": 1}'::jsonb,
    '["$0 annual fee; no foreign transaction fees", "Issued by Column N.A., Member FDIC; serviced by Cardless", "1X Bilt Points on other eligible purchases", "Pay rent or mortgage through Bilt with no transaction fee; points on housing depend on your everyday card spending and the rewards option you choose, and terms differ for accounts opened on or after January 1, 2027", "Bonus points at participating Bilt Dining restaurants (varies by restaurant), on Bilt Travel portal bookings and on linked Lyft rides", "Transfer points 1:1 to Bilt airline and hotel partners", "Bilt does not publish a minimum credit score", "Verify current terms with Bilt; housing rewards, partner bonuses and welcome offers are excluded from recommendation rankings"]'::jsonb,
    true, 'both', 'good', 'travel', 0, 0
);

-- Search rows for these products become verified mirrors of the catalog, so a
-- member who already holds one picks the vetted catalog card (exact issuer and
-- name match) instead of re-entering terms.
UPDATE revocred.card_reference_index r
SET issuer = c.issuer,
    name = c.name,
    network = c.network,
    rewards_type = CASE WHEN v.rewards_type = 'travel' THEN 'points' ELSE v.rewards_type END,
    annual_fee_cents = v.annual_fee_cents,
    reward_rates = v.reward_rates,
    terms_status = 'verified',
    source_url = s.url,
    source_captured_on = '2026-12-05',
    disclaimer = s.disclaimer
FROM revocred.catalog_cards c
JOIN revocred.card_catalog_versions v
  ON v.catalog_card_id = c.id AND v.dataset_version = 'conservative-2026-12-05-v1'
JOIN revocred.catalog_sources s ON s.id = v.source_id
WHERE r.is_active
  AND ((r.slug = 'citi-strata-premier' AND c.slug = 'strata-premier')
    OR (r.slug = 'capital-one-savor-rewards' AND c.slug = 'savor')
    OR (r.slug = 'opencard-us-column-bilt-blue' AND c.slug = 'bilt-blue'));

-- +goose Down
UPDATE revocred.card_reference_index
SET issuer = 'Citi', name = 'Strata Premier', network = 'Mastercard', rewards_type = 'unknown',
    annual_fee_cents = 0, reward_rates = '{}'::jsonb, terms_status = 'partial',
    source_url = 'https://www.citi.com/credit-cards/compare/view-all-credit-cards',
    source_captured_on = '2026-09-26',
    disclaimer = 'Card identity only, captured from the issuer''s public card list on 2026-09-26. This row carries no reward rates or annual fee, so RevoCred cannot score it until you supply your own terms. Product pages, fees and rewards change: verify with Citi.'
WHERE slug = 'citi-strata-premier';

UPDATE revocred.card_reference_index
SET issuer = 'Capital One', name = 'Savor Rewards', network = 'Mastercard', rewards_type = 'unknown',
    annual_fee_cents = 0, reward_rates = '{}'::jsonb, terms_status = 'partial',
    source_url = 'https://www.capitalone.com/credit-cards/',
    source_captured_on = '2026-09-26',
    disclaimer = 'Card identity only, captured from the issuer''s public card list on 2026-09-26. This row carries no reward rates or annual fee, so RevoCred cannot score it until you supply your own terms. Product pages, fees and rewards change: verify with Capital One.'
WHERE slug = 'capital-one-savor-rewards';

UPDATE revocred.card_reference_index
SET issuer = 'Column N.A.', name = 'Bilt Blue Card', network = 'mastercard', rewards_type = 'unknown',
    annual_fee_cents = 0, reward_rates = '{}'::jsonb, terms_status = 'partial',
    source_url = 'https://github.com/thedavidweng/opencard-db',
    source_captured_on = '2026-11-09',
    disclaimer = 'OpenCard DB community data (CC BY 4.0), captured 2026-11-09. Identity only; not issuer-verified. Rates depend on the cached feed.'
WHERE slug = 'opencard-us-column-bilt-blue';

DELETE FROM revocred.card_catalog_versions
WHERE catalog_card_id IN (
    '20000000-0000-4000-8000-000000000022',
    '20000000-0000-4000-8000-000000000023',
    '20000000-0000-4000-8000-000000000024'
);
DELETE FROM revocred.catalog_cards
WHERE id IN (
    '20000000-0000-4000-8000-000000000022',
    '20000000-0000-4000-8000-000000000023',
    '20000000-0000-4000-8000-000000000024'
);
DELETE FROM revocred.catalog_sources
WHERE id IN (
    '10000000-0000-4000-8000-000000000015',
    '10000000-0000-4000-8000-000000000016',
    '10000000-0000-4000-8000-000000000017'
);
