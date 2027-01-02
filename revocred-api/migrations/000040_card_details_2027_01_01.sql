-- +goose Up
-- Card details and category picks from the client's "Credit Card information"
-- document (2027-01-01):
--   - The Platinum Card, Venture X, Sapphire Reserve, Sapphire Preferred and
--     Strata Premier: every dollar credit on its own line, 5x Platinum flights,
--     3x Sapphire Preferred streaming, "($100)" next to Venture X's anniversary
--     miles. Each line was re-read on 2027-01-01 on the issuer's product page
--     (see each source disclaimer).
--   - Blue Cash Everyday joins the catalog: it is the client's pick for Online
--     shopping.
--
-- Rules preserved (same as 000039):
-- - card_catalog_versions and catalog_sources are immutable, so each card gets
--   a new version; fee, tier and estimate columns are copied from the previous one.
-- - Scoring changes are limited to two issuer-published category rates that
--   were missing: Platinum flights 5x and Sapphire Preferred streaming 3x.
--   Credits stay outside scoring.
-- - A new version hides offers pinned to the old one, so each card's official
--   Apply link is republished on the new version with the same URL and window.

INSERT INTO revocred.catalog_sources (id, name, url, disclaimer, published_at) VALUES
(
    '10000000-0000-4000-8000-00000000001b',
    'American Express Platinum credits itemized 2027-01-01',
    'https://www.americanexpress.com/us/credit-cards/card/platinum/',
    'Re-read 2027-01-01 on the official Platinum Card product page: 5X on flights booked directly with airlines or through American Express Travel (up to $500,000 per calendar year) and on prepaid hotels booked on American Express Travel; every dollar credit is listed on its own line. The fee, Delta Sky Club visits and cell phone protection carry forward from the 2026-11-23 and 2026-12-19 audits. Conservative scoring model: 1 cent per point; 5x direct flights are counted (annual cap noted), while the prepaid-hotel portal rate, credits, protections and welcome bonuses are excluded from recommendation rankings. Verify current terms with American Express.',
    '2027-01-01T00:00:00Z'
),
(
    '10000000-0000-4000-8000-00000000001c',
    'Capital One Venture X anniversary miles value 2027-01-01',
    'https://www.capitalone.com/credit-cards/venture-x/',
    'Re-read 2027-01-01 on the official Venture X product page, which states 10,000 anniversary miles are "equal to $100 towards travel" and the Global Entry or TSA PreCheck application fee credit is up to $120. The four-year cadence and all other terms carry forward from the 2026-11-23 and 2026-12-19 audits. Conservative scoring model: 1 cent per mile; protections, portal-only multipliers, welcome bonuses, credits and anniversary miles excluded from recommendation rankings. Verify current terms with Capital One.',
    '2027-01-01T00:00:00Z'
),
(
    '10000000-0000-4000-8000-00000000001d',
    'Chase Sapphire Reserve credits itemized 2027-01-01',
    'https://creditcards.chase.com/rewards-credit-cards/sapphire/reserve',
    'Re-read 2027-01-01 on the official Sapphire Reserve product page and its offer details; every dollar credit is listed on its own line. The fee carries forward from the 2026-11-23 audit. Conservative scoring model: 1 cent per point; portal multipliers, credits and welcome bonuses are excluded from recommendation rankings. Verify current terms with Chase.',
    '2027-01-01T00:00:00Z'
),
(
    '10000000-0000-4000-8000-00000000001e',
    'Chase Sapphire Preferred streaming and credits 2027-01-01',
    'https://creditcards.chase.com/rewards-credit-cards/sapphire/preferred',
    'Re-read 2027-01-01 on the official Sapphire Preferred product page and its offer details: 3x on dining, gas stations and EV charging, and top streaming services (Chase lists the eligible services). The fee carries forward from the 2026-11-23 audit. Conservative scoring model: 1 cent per point; portal uplift, online-only grocery, vacation homes, credits and welcome bonuses are excluded from recommendation rankings. Verify current terms with Chase.',
    '2027-01-01T00:00:00Z'
),
(
    '10000000-0000-4000-8000-00000000001f',
    'Citi Strata Premier hotel credit 2027-01-01',
    'https://www.citi.com/credit-cards/citi-strata-premier-credit-card',
    'Re-read 2027-01-01 on the official Citi Strata Premier Card product page (3x on gas and EV charging stations; $100 Annual Hotel Benefit, shown as a hotel credit). Citi does not publish a minimum credit tier; RevoCred models "good" as a planning assumption. Conservative scoring model: 1 cent per point; cititravel.com portal uplift, the Annual Hotel Benefit, welcome bonuses and housing rewards are excluded from recommendation rankings. Verify current terms with Citi.',
    '2027-01-01T00:00:00Z'
),
(
    '10000000-0000-4000-8000-000000000020',
    'American Express Blue Cash Everyday issuer audit 2027-01-01',
    'https://www.americanexpress.com/us/credit-cards/card/blue-cash-everyday/',
    'Verified 2027-01-01 against the official Blue Cash Everyday Card product page and its FAQ: no annual fee; 3% cash back at U.S. supermarkets, on U.S. online retail purchases and at U.S. gas stations, each on up to $6,000 per year in purchases (then 1%); 2.7% foreign transaction fee; $84 Disney Streaming Credit. American Express does not publish a minimum credit tier; RevoCred models "good" as a planning assumption. The credit and welcome bonuses are excluded from recommendation rankings. Verify current terms with American Express.',
    '2027-01-01T00:00:00Z'
);

CREATE TEMP TABLE card_details_20270101 (
    slug TEXT PRIMARY KEY,
    previous_dataset TEXT NOT NULL,
    source_id UUID NOT NULL,
    best_use TEXT NOT NULL,
    reward_rates JSONB NOT NULL,
    benefits JSONB NOT NULL
);
INSERT INTO card_details_20270101 VALUES
(
    'amex-platinum', 'conservative-2026-12-19-v1', '10000000-0000-4000-8000-00000000001b',
    '5x flights, premium travel credits and lounge access',
    '{"flights": 5, "other": 1}'::jsonb,
    '[
     "$895 annual fee ($195 per Additional Platinum Card); no foreign transaction fees",
     "5x on flights booked directly with airlines or through Amex Travel (up to $500,000 per calendar year, then 1x)",
     "5x on prepaid hotels booked through Amex Travel",
     "1x on all other eligible purchases",
     "Up to $600 Hotel Credit per calendar year ($300 semi-annually on prepaid Fine Hotels + Resorts or The Hotel Collection bookings through Amex Travel; two-night minimum)",
     "Up to $400 Resy Credit per calendar year ($100 quarterly at qualifying U.S. Resy restaurants; enrollment required)",
     "Up to $300 Digital Entertainment Credit per calendar year ($25 monthly on Disney+, Hulu, ESPN, Paramount+, Peacock, YouTube Premium, YouTube TV, The New York Times and The Wall Street Journal; enrollment required)",
     "Up to $300 lululemon Credit per calendar year ($75 quarterly at U.S. stores and lululemon.com, outlets excluded; enrollment required)",
     "Up to $219 CLEAR+ Credit per calendar year on an auto-renewing membership (excludes taxes and fees)",
     "Up to $200 Uber Cash per year ($15 monthly plus $20 December bonus for U.S. rides and orders; add the card to your Uber account and pay with an Amex card)",
     "Up to $120 Uber One Credit per calendar year on an auto-renewing Uber One membership",
     "Up to $200 Airline Fee Credit per calendar year for incidental fees on one selected qualifying airline (enrollment required)",
     "Up to $200 Oura Ring Credit per calendar year (at ouraring.com; enrollment required)",
     "Up to $155 Walmart+ Credit per calendar year ($12.95 monthly plus applicable taxes on an auto-renewing monthly membership)",
     "Up to $120 Global Entry application fee credit every 4 years, or up to $85 for TSA PreCheck",
     "$100 property credit on eligible Fine Hotels + Resorts or The Hotel Collection stays booked through Amex Travel (two-night minimum)",
     "Global Lounge Collection: 1,550+ lounges including Centurion, 10 Delta Sky Club visits when flying Delta, and Priority Pass with enrollment",
     "Cell phone protection (insurance, not a credit): up to $800 per claim to repair or replace a stolen or damaged phone, $50 deductible, up to 2 approved claims per 12 months; your line must be on a wireless bill paid with the card the prior month. Lost phones are excluded; terms apply",
     "Verify current terms with American Express; credits, the flight cap and the prepaid-hotel rate are not modeled in recommendation rankings"
    ]'::jsonb
),
(
    'venture-x', 'conservative-2026-12-19-v1', '10000000-0000-4000-8000-00000000001c',
    'Premium transferable travel miles',
    '{"other": 2}'::jsonb,
    '[
     "$395 annual fee; no foreign transaction fees",
     "Unlimited 2x miles on all other purchases, every day",
     "10x miles on hotels and rental cars and 5x miles on flights and vacation rentals via Capital One Travel; 5x miles on Capital One Entertainment",
     "$300 annual Capital One Travel credit for bookings through Capital One Travel",
     "10,000 anniversary bonus miles ($100) each year, starting on your first anniversary",
     "Up to $120 Global Entry or TSA PreCheck application fee credit every 4 years",
     "Capital One Lounge and Landing access plus 1,300+ Priority Pass lounges (primary cardholders)",
     "Transfer miles to 15+ travel loyalty programs",
     "Cell phone protection (insurance, not a credit): up to $800 per claim if your phone is stolen or damaged, $50 deductible, up to 2 claims and $1,600 per 12 months; pay your monthly cell phone bill with the card to be covered. Lost phones are excluded; terms apply",
     "Verify current terms with Capital One; portal multipliers, credits, and anniversary miles are excluded from recommendation rankings"
    ]'::jsonb
),
(
    'sapphire-reserve', 'conservative-2026-11-23-v1', '10000000-0000-4000-8000-00000000001d',
    'Premium Chase travel hub',
    '{"dining": 3, "flights": 4, "hotels": 4, "other": 1}'::jsonb,
    '[
     "$795 annual fee ($195 per authorized user); no foreign transaction fees",
     "8x on all purchases through Chase Travel (including The Edit); 4x on flights booked direct; 4x on hotels booked direct; 3x on dining worldwide; 1x all other purchases",
     "Up to $500 annual credit for stays with The Edit (up to $250 per prepaid booking; two-night minimum; credited purchases do not earn points)",
     "$300 annual travel credit each account anniversary year (credited purchases do not earn points)",
     "Up to $300 annual dining credit ($150 Jan-Jun and $150 Jul-Dec) at Sapphire Reserve Exclusive Tables restaurants on OpenTable",
     "Up to $300 annual StubHub/viagogo credit ($150 Jan-Jun and $150 Jul-Dec through 12/31/2027; activation required)",
     "Up to $120 Lyft credit per year ($10 monthly in-app credit on rides through 9/30/2027)",
     "Up to $120 Peloton credit per calendar year ($10 monthly on eligible memberships through 12/31/2027; activation required)",
     "Up to $120 Global Entry, TSA PreCheck, or NEXUS application fee credit every four years",
     "Chase Sapphire Reserve Lounge Network: Sapphire Lounges by The Club and 1,300+ Priority Pass lounges worldwide with up to two guests",
     "Complimentary Apple TV and Apple Music for at least one year (activate by 6/22/2027)",
     "Complimentary DashPass (activate by 12/31/2029) with up to $35 in monthly DoorDash promos",
     "Transferable Ultimate Rewards points",
     "Verify current terms with Chase; conditional credits and portal multipliers are excluded from recommendation rankings"
    ]'::jsonb
),
(
    'sapphire-preferred', 'conservative-2026-11-23-v1', '10000000-0000-4000-8000-00000000001e',
    'Transferable travel points starter',
    '{"dining": 3, "gas": 3, "streaming": 3, "travel": 2, "other": 1}'::jsonb,
    '[
     "$95 annual fee; no foreign transaction fees",
     "5x on travel booked through Chase Travel",
     "3x on dining",
     "3x on gas stations, EV charging, and vacation homes at top brands",
     "3x on top streaming services",
     "3x on online grocery (excluding Target, Walmart, and wholesale clubs)",
     "2x on all other travel",
     "1x on all other purchases",
     "Up to $100 Chase Travel hotel credit each account anniversary year for hotel stays purchased through Chase Travel",
     "Up to $120 Global Entry, TSA PreCheck, or NEXUS application fee credit every four years",
     "Complimentary DashPass (activate by 12/31/2029) with a $10 monthly DoorDash promo on groceries and retail orders",
     "Transfer points to participating airline and hotel partners",
     "Primary rental-car coverage and trip cancellation, interruption, and delay coverage (terms, exclusions, and limits apply)",
     "Verify current terms with Chase; conditional credits, portal uplift and online-only grocery are excluded from recommendation rankings"
    ]'::jsonb
),
(
    'strata-premier', 'conservative-2026-12-05-v1', '10000000-0000-4000-8000-00000000001f',
    'Flights, hotels, dining, groceries and gas/EV',
    '{"flights": 3, "hotels": 3, "dining": 3, "groceries": 3, "gas": 3, "other": 1}'::jsonb,
    '[
     "$95 annual fee; no foreign transaction fees",
     "10x points on hotels, car rentals and attractions booked on cititravel.com",
     "3x points on air travel and other hotel purchases, at restaurants, at supermarkets, and at gas and EV charging stations; 1x on all other purchases",
     "$100 hotel credit once per calendar year ($100 off a single hotel stay of $500 or more, excluding taxes and fees, booked through cititravel.com)",
     "Transfer points to airline and hotel partners such as American Airlines, JetBlue and Choice Hotels (minimum transfer 1,000 points)",
     "Verify current terms with Citi; portal multipliers, the hotel credit and welcome bonuses are excluded from recommendation rankings"
    ]'::jsonb
);

-- Only cards whose newest version is the expected one are touched.
INSERT INTO revocred.card_catalog_versions (
    catalog_card_id, source_id, dataset_version, summary, best_use,
    annual_fee_cents, reward_rates, benefits, transferable_points,
    travel_scope, minimum_credit_tier, rewards_type,
    first_year_bonus_estimate_cents, annual_benefit_estimate_cents, created_at
)
SELECT c.id, t.source_id, 'conservative-2027-01-01-v1',
       'Audited 2027-01-01 from ' || s.url,
       t.best_use, v.annual_fee_cents, t.reward_rates, t.benefits,
       v.transferable_points, v.travel_scope, v.minimum_credit_tier, v.rewards_type,
       v.first_year_bonus_estimate_cents, v.annual_benefit_estimate_cents,
       GREATEST(now(), v.created_at + interval '1 second')
FROM card_details_20270101 t
JOIN revocred.catalog_sources s ON s.id = t.source_id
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
ON CONFLICT (catalog_card_id, dataset_version) DO NOTHING;

-- Republish each live official Apply link on its new version.
CREATE TEMP TABLE card_details_offers_20270101 AS
SELECT o.id AS old_offer_id, o.catalog_card_id, nv.id AS new_version_id,
       o.network, o.destination_url, o.starts_at, o.ends_at
FROM revocred.card_catalog_versions nv
JOIN card_details_20270101 t ON t.source_id = nv.source_id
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
WHERE nv.dataset_version = 'conservative-2027-01-01-v1';

UPDATE revocred.affiliate_offers o SET approved = false
FROM card_details_offers_20270101 r
WHERE o.id = r.old_offer_id;

INSERT INTO revocred.affiliate_offers (
    catalog_card_id, catalog_version_id, network, destination_url, approved,
    reviewed_by, reviewed_at, starts_at, ends_at, kind
)
SELECT catalog_card_id, new_version_id, network, destination_url, true,
       'Republished for card details catalog version 2027-01-01 (migration 40); see docs/official-application-links.md',
       '2027-01-01T00:00:00Z', starts_at, ends_at, 'official'
FROM card_details_offers_20270101;

DROP TABLE card_details_offers_20270101;
DROP TABLE card_details_20270101;

-- Blue Cash Everyday: catalog card, terms and official Apply link.
INSERT INTO revocred.catalog_cards (id, slug, issuer, network, name, data_kind) VALUES
    ('20000000-0000-4000-8000-000000000025', 'blue-cash-everyday', 'American Express', 'Amex', 'Blue Cash Everyday', 'issuer_snapshot');

INSERT INTO revocred.card_catalog_versions (
    catalog_card_id, source_id, dataset_version, summary, best_use, annual_fee_cents,
    reward_rates, benefits, transferable_points, travel_scope, minimum_credit_tier,
    rewards_type, first_year_bonus_estimate_cents, annual_benefit_estimate_cents
) VALUES (
    '20000000-0000-4000-8000-000000000025',
    '10000000-0000-4000-8000-000000000020',
    'conservative-2027-01-01-v1',
    'Audited 2027-01-01 from https://www.americanexpress.com/us/credit-cards/card/blue-cash-everyday/',
    'Online shopping, groceries and gas with no annual fee',
    0,
    '{"online_shopping": 3, "groceries": 3, "gas": 3, "other": 1}'::jsonb,
    '[
     "$0 annual fee; 2.7% foreign transaction fee",
     "3% cash back on U.S. online retail purchases (up to $6,000 per year, then 1%)",
     "3% cash back at U.S. supermarkets (up to $6,000 per year, then 1%)",
     "3% cash back at U.S. gas stations (up to $6,000 per year, then 1%)",
     "1% cash back on other eligible purchases",
     "Up to $84 Disney Streaming Credit per year ($7 monthly on an auto-renewing Disney+, Hulu or ESPN subscription; enrollment required)",
     "Cash back is received as Reward Dollars, redeemable as a statement credit or at Amazon.com checkout",
     "Verify current terms with American Express; the spending caps and streaming credit are not modeled in recommendation rankings"
    ]'::jsonb,
    false, 'none', 'good', 'cash_back', 0, 0
);

INSERT INTO revocred.affiliate_offers (
    catalog_card_id, catalog_version_id, network, destination_url, approved,
    reviewed_by, reviewed_at, starts_at, ends_at, kind
)
SELECT v.catalog_card_id, v.id, 'Issuer direct', 'https://www.americanexpress.com/us/credit-cards/card/blue-cash-everyday/', true,
       'Republished for card details catalog version 2027-01-01 (migration 40); see docs/official-application-links.md',
       '2027-01-01T00:00:00Z', '2027-01-01T00:00:00Z', '2027-04-01T00:00:00Z', 'official'
FROM revocred.card_catalog_versions v
WHERE v.catalog_card_id = '20000000-0000-4000-8000-000000000025';

-- The search row mirrors the catalog card, so members who hold it pick the
-- vetted card instead of typing terms (same as migration 37).
UPDATE revocred.card_reference_index r
SET issuer = c.issuer, name = c.name, network = c.network,
    rewards_type = v.rewards_type, annual_fee_cents = v.annual_fee_cents,
    reward_rates = v.reward_rates, terms_status = 'verified',
    source_url = s.url, source_captured_on = '2027-01-01', disclaimer = s.disclaimer
FROM revocred.catalog_cards c
JOIN revocred.card_catalog_versions v ON v.catalog_card_id = c.id
JOIN revocred.catalog_sources s ON s.id = v.source_id
WHERE r.slug = 'amex-blue-cash-everyday'
  AND c.id = '20000000-0000-4000-8000-000000000025';

-- +goose Down
UPDATE revocred.card_reference_index
SET network = 'American Express', rewards_type = 'unknown', annual_fee_cents = 0,
    reward_rates = '{}'::jsonb, terms_status = 'partial', source_captured_on = '2026-10-13',
    disclaimer = 'Issuer identity verified 2026-10-13. Supply your own terms before scoring; fees and rewards are not modeled.'
WHERE slug = 'amex-blue-cash-everyday';

-- Map each republished offer back to the offer it replaced.
CREATE TEMP TABLE card_details_down_20270101 AS
SELECT n.id AS new_offer_id, n.catalog_card_id, n.approved AS was_approved,
       (SELECT o.id FROM revocred.affiliate_offers o
        WHERE o.catalog_card_id = n.catalog_card_id
          AND o.kind = 'official'
          AND o.catalog_version_id = (
              SELECT pv.id FROM revocred.card_catalog_versions pv
              WHERE pv.catalog_card_id = n.catalog_card_id
                AND pv.dataset_version <> 'conservative-2027-01-01-v1'
              ORDER BY pv.created_at DESC, pv.id DESC
              LIMIT 1)
        ORDER BY o.created_at DESC, o.id DESC
        LIMIT 1) AS old_offer_id
FROM revocred.affiliate_offers n
WHERE n.reviewed_by = 'Republished for card details catalog version 2027-01-01 (migration 40); see docs/official-application-links.md';

INSERT INTO revocred.affiliate_click_days (offer_id, day, placement, clicks)
SELECT m.old_offer_id, d.day, d.placement, d.clicks
FROM revocred.affiliate_click_days d
JOIN card_details_down_20270101 m ON m.new_offer_id = d.offer_id
WHERE m.old_offer_id IS NOT NULL
ON CONFLICT (offer_id, day, placement)
DO UPDATE SET clicks = revocred.affiliate_click_days.clicks + EXCLUDED.clicks;

DELETE FROM revocred.affiliate_click_days d
USING card_details_down_20270101 m
WHERE d.offer_id = m.new_offer_id;

DELETE FROM revocred.affiliate_offers o
USING card_details_down_20270101 m
WHERE o.id = m.new_offer_id;

UPDATE revocred.affiliate_offers o SET approved = true
FROM card_details_down_20270101 m
WHERE o.id = m.old_offer_id
  AND m.was_approved
  AND NOT EXISTS (
      SELECT 1 FROM revocred.affiliate_offers a
      WHERE a.catalog_card_id = m.catalog_card_id AND a.approved);

DROP TABLE card_details_down_20270101;

DELETE FROM revocred.card_catalog_versions
WHERE dataset_version = 'conservative-2027-01-01-v1'
  AND source_id IN (
      '10000000-0000-4000-8000-00000000001b',
      '10000000-0000-4000-8000-00000000001c',
      '10000000-0000-4000-8000-00000000001d',
      '10000000-0000-4000-8000-00000000001e',
      '10000000-0000-4000-8000-00000000001f',
      '10000000-0000-4000-8000-000000000020');

DELETE FROM revocred.catalog_cards WHERE id = '20000000-0000-4000-8000-000000000025';

DELETE FROM revocred.catalog_sources
WHERE id IN (
    '10000000-0000-4000-8000-00000000001b',
    '10000000-0000-4000-8000-00000000001c',
    '10000000-0000-4000-8000-00000000001d',
    '10000000-0000-4000-8000-00000000001e',
    '10000000-0000-4000-8000-00000000001f',
    '10000000-0000-4000-8000-000000000020');
