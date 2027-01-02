-- +goose Up
-- Plain card details, re-checked on 2027-01-02.
--
-- Every catalog card was compared line by line with its issuer's product page
-- on 2027-01-02. This migration publishes the result as a new version of each
-- card, because card_catalog_versions and catalog_sources are immutable:
--   - Bilt Blue no longer says every partner transfers at 1:1. World of Hyatt
--     became 4:3 on 2027-01-01 (bilt.com/learn/transfer-bilt-points-to-hyatt).
--   - Double Cash, Strata, Freedom Unlimited and Freedom Rise state their 3%
--     foreign transaction fee.
--   - Savor for Students and SavorOne score the 3% streaming rate their
--     issuer pages publish, like Savor already does. No other rate changes.
--   - Each earning rate is on its own line, and notes about how RevoCred ranks
--     cards are gone from the benefit lists and source notes.
--   - Discover it Cash Back gets its official Apply link. The other links are
--     republished on the new versions, and all run until 2027-07-01.

CREATE TEMP TABLE plain_details_20270102 (
    slug TEXT PRIMARY KEY,
    source_id UUID NOT NULL,
    issuer TEXT NOT NULL,
    disclaimer TEXT NOT NULL,
    best_use TEXT,
    reward_rates JSONB NOT NULL,
    benefits JSONB NOT NULL
);
INSERT INTO plain_details_20270102 VALUES
(
    'amex-gold', '10000000-0000-4000-8000-000000000021', 'American Express',
    'Checked against American Express''s card page on January 2, 2027. Terms can change, so check with American Express before you apply.',
    NULL,
    '{"dining": 4, "groceries": 4, "flights": 3, "other": 1}'::jsonb,
    '[
     "$325 annual fee; no foreign transaction fees",
     "5x on prepaid hotels booked through Amex Travel",
     "4x at restaurants worldwide (up to $50,000 per calendar year, then 1x)",
     "4x at U.S. supermarkets (up to $25,000 per calendar year, then 1x)",
     "3x on flights booked with airlines or through Amex Travel",
     "2x on prepaid car rentals and cruises booked through Amex Travel",
     "1x on all other eligible purchases",
     "$120 Uber Cash per year ($10 monthly for U.S. rides and orders; add Gold to your Uber account and pay with an Amex card)",
     "Up to $120 dining credit per year ($10 monthly at Grubhub/Seamless, Buffalo Wild Wings, Five Guys, The Cheesecake Factory, and Wonder; enrollment required)",
     "Up to $100 Resy credit per calendar year ($50 Jan-Jun and $50 Jul-Dec at qualifying U.S. Resy restaurants; enrollment required)",
     "Up to $84 Dunkin credit per year ($7 monthly at U.S. Dunkin locations; enrollment required)",
     "$100 property credit on eligible Hotel Collection stays booked through Amex Travel (two-night minimum)",
     "Transfer points to participating airline and hotel partners"
    ]'::jsonb
),
(
    'amex-platinum', '10000000-0000-4000-8000-000000000022', 'American Express',
    'Checked against American Express''s card page on January 2, 2027. Terms can change, so check with American Express before you apply.',
    NULL,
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
     "Cell phone protection (insurance, not a credit): up to $800 per claim to repair or replace a stolen or damaged phone, $50 deductible, up to 2 approved claims per 12 months; your line must be on a wireless bill paid with the card the prior month. Lost phones are excluded; terms apply"
    ]'::jsonb
),
(
    'bilt-blue', '10000000-0000-4000-8000-000000000023', 'Bilt',
    'Checked against Bilt''s card page on January 2, 2027. Terms can change, so check with Bilt before you apply.',
    NULL,
    '{"other": 1}'::jsonb,
    '[
     "$0 annual fee; no foreign transaction fees",
     "1x on everyday purchases",
     "Pay rent or mortgage through Bilt with no transaction fee; points on housing depend on your everyday card spending and the rewards option you choose, and terms differ for accounts opened on or after January 1, 2027",
     "Bonus points at participating Bilt Dining restaurants (varies by restaurant), on Bilt Travel portal bookings and on linked Lyft rides",
     "Transfer points to airline and hotel partners, most at 1:1 (World of Hyatt is 4:3)",
     "Cell phone protection (insurance, not a credit): up to $800 per claim and $1,000 per 12 months if your phone is stolen or damaged, $50 deductible, up to 2 claims per 12 months; pay your monthly cell phone bill with the card to be covered. Terms apply",
     "Bilt does not publish a minimum credit score",
     "Issued by Column N.A., Member FDIC; serviced by Cardless"
    ]'::jsonb
),
(
    'blue-cash-everyday', '10000000-0000-4000-8000-000000000024', 'American Express',
    'Checked against American Express''s card page on January 2, 2027. Terms can change, so check with American Express before you apply.',
    NULL,
    '{"online_shopping": 3, "groceries": 3, "gas": 3, "other": 1}'::jsonb,
    '[
     "$0 annual fee; 2.7% foreign transaction fee",
     "3% cash back on U.S. online retail purchases (up to $6,000 per year, then 1%)",
     "3% cash back at U.S. supermarkets (up to $6,000 per year, then 1%)",
     "3% cash back at U.S. gas stations (up to $6,000 per year, then 1%)",
     "1% cash back on other eligible purchases",
     "Up to $84 Disney Streaming Credit per year ($7 monthly on an auto-renewing Disney+, Hulu or ESPN subscription; enrollment required)",
     "Cash back is received as Reward Dollars, redeemable as a statement credit or at Amazon.com checkout"
    ]'::jsonb
),
(
    'discover-it-cash-back', '10000000-0000-4000-8000-000000000025', 'Discover',
    'Checked against Discover''s card page on January 2, 2027. The $1,500 quarterly limit and the foreign fee come from other published sources. Terms can change, so check with Discover before you apply.',
    '5% in categories that change each quarter, 1% on the rest',
    '{"other": 1}'::jsonb,
    '[
     "$0 annual fee; no foreign transaction fees",
     "5% cash back in categories that change each quarter (up to $1,500 in purchases per quarter; activate each quarter)",
     "1% cash back on all other purchases",
     "Cashback Match: Discover matches all the cash back you earn in your first year",
     "Good credit is usually needed"
    ]'::jsonb
),
(
    'double-cash', '10000000-0000-4000-8000-000000000026', 'Citi',
    'Checked against Citi''s card page on January 2, 2027. Terms can change, so check with Citi before you apply.',
    NULL,
    '{"other": 2}'::jsonb,
    '[
     "$0 annual fee; no authorized user fee; 3% foreign transaction fee",
     "5% total cash back on hotels, car rentals and attractions booked through Citi Travel",
     "2% cash back on every purchase: 1% when you buy and 1% as you pay (earned as ThankYou Points)"
    ]'::jsonb
),
(
    'freedom-flex', '10000000-0000-4000-8000-000000000027', 'Chase',
    'Checked against Chase''s card page on January 2, 2027. Terms can change, so check with Chase before you apply.',
    NULL,
    '{"dining": 3, "drugstores": 3, "other": 1}'::jsonb,
    '[
     "$0 annual fee; no foreign transaction fees",
     "5% cash back in categories that change each quarter (up to $1,500 in purchases per quarter; activate each quarter)",
     "5% cash back on travel booked through Chase Travel",
     "3% cash back on dining, including takeout and eligible delivery",
     "3% cash back at drugstores",
     "1% cash back on all other purchases"
    ]'::jsonb
),
(
    'freedom-rise', '10000000-0000-4000-8000-000000000028', 'Chase',
    'Checked against Chase''s card page on January 2, 2027. Terms can change, so check with Chase before you apply.',
    NULL,
    '{"other": 1.5}'::jsonb,
    '[
     "$0 annual fee; 3% foreign transaction fee",
     "1.5% cash back on all purchases",
     "Made for students and people new to credit",
     "Holding at least $250 in Chase checking or savings can raise your approval odds"
    ]'::jsonb
),
(
    'freedom-unlimited', '10000000-0000-4000-8000-000000000029', 'Chase',
    'Checked against Chase''s card page on January 2, 2027. Terms can change, so check with Chase before you apply.',
    NULL,
    '{"dining": 3, "drugstores": 3, "other": 1.5}'::jsonb,
    '[
     "$0 annual fee; 3% foreign transaction fee",
     "5% cash back on travel booked through Chase Travel",
     "3% cash back on dining, including takeout and eligible delivery",
     "3% cash back at drugstores",
     "1.5% cash back on all other purchases"
    ]'::jsonb
),
(
    'quicksilver', '10000000-0000-4000-8000-00000000002a', 'Capital One',
    'Checked against Capital One''s card page on January 2, 2027. Terms can change, so check with Capital One before you apply.',
    NULL,
    '{"other": 1.5}'::jsonb,
    '[
     "$0 annual fee; no foreign transaction fees",
     "5% cash back on hotels, vacation rentals and rental cars booked through Capital One Travel",
     "5% cash back on Capital One Entertainment purchases",
     "1.5% cash back on every other purchase",
     "For excellent credit"
    ]'::jsonb
),
(
    'sapphire-preferred', '10000000-0000-4000-8000-00000000002b', 'Chase',
    'Checked against Chase''s card page on January 2, 2027. Terms can change, so check with Chase before you apply.',
    NULL,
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
     "Primary rental-car coverage and trip cancellation, interruption, and delay coverage (terms, exclusions, and limits apply)"
    ]'::jsonb
),
(
    'sapphire-reserve', '10000000-0000-4000-8000-00000000002c', 'Chase',
    'Checked against Chase''s card page on January 2, 2027. Terms can change, so check with Chase before you apply.',
    NULL,
    '{"dining": 3, "flights": 4, "hotels": 4, "other": 1}'::jsonb,
    '[
     "$795 annual fee ($195 per authorized user); no foreign transaction fees",
     "8x on purchases through Chase Travel, including The Edit",
     "4x on flights booked direct with the airline",
     "4x on hotels booked direct with the hotel",
     "3x on dining worldwide",
     "1x on all other purchases",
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
     "Transfer points to participating airline and hotel partners"
    ]'::jsonb
),
(
    'savor', '10000000-0000-4000-8000-00000000002d', 'Capital One',
    'Checked against Capital One''s card page on January 2, 2027. Terms can change, so check with Capital One before you apply.',
    NULL,
    '{"dining": 3, "groceries": 3, "entertainment": 3, "streaming": 3, "other": 1}'::jsonb,
    '[
     "$0 annual fee; no foreign transaction fees",
     "8% cash back on Capital One Entertainment purchases",
     "5% cash back on hotels, vacation rentals and rental cars booked through Capital One Travel",
     "3% cash back on dining, entertainment and popular streaming services",
     "3% cash back at grocery stores (not superstores like Walmart and Target)",
     "1% cash back on all other purchases",
     "For excellent credit"
    ]'::jsonb
),
(
    'savor-for-students', '10000000-0000-4000-8000-00000000002e', 'Capital One',
    'Checked against Capital One''s card page on January 2, 2027. Terms can change, so check with Capital One before you apply.',
    NULL,
    '{"dining": 3, "groceries": 3, "entertainment": 3, "streaming": 3, "other": 1}'::jsonb,
    '[
     "$0 annual fee; no foreign transaction fees",
     "8% cash back on Capital One Entertainment purchases",
     "5% cash back on hotels, vacation rentals and rental cars booked through Capital One Travel",
     "3% cash back on dining, entertainment and popular streaming services",
     "3% cash back at grocery stores (not superstores like Walmart and Target)",
     "1% cash back on all other purchases",
     "For students; no credit score needed to apply"
    ]'::jsonb
),
(
    'savorone', '10000000-0000-4000-8000-00000000002f', 'Capital One',
    'Checked against Capital One''s card page on January 2, 2027. Terms can change, so check with Capital One before you apply.',
    NULL,
    '{"dining": 3, "groceries": 3, "entertainment": 3, "streaming": 3, "other": 1}'::jsonb,
    '[
     "$39 annual fee; no foreign transaction fees",
     "8% cash back on Capital One Entertainment purchases",
     "5% cash back through Capital One Travel",
     "3% cash back on dining, entertainment and popular streaming services",
     "3% cash back at grocery stores (not superstores like Walmart and Target)",
     "1% cash back on all other purchases",
     "For fair credit; with excellent credit, Capital One''s Savor card has no annual fee"
    ]'::jsonb
),
(
    'strata', '10000000-0000-4000-8000-000000000030', 'Citi',
    'Checked against Citi''s card page on January 2, 2027. Terms can change, so check with Citi before you apply.',
    NULL,
    '{"groceries": 3, "gas": 3, "dining": 2, "other": 1}'::jsonb,
    '[
     "$0 annual fee; no authorized user fee; 3% foreign transaction fee",
     "5x on hotels, car rentals and attractions booked on cititravel.com",
     "3x at supermarkets",
     "3x at gas and EV charging stations and on select transit",
     "3x on one category you choose (fitness clubs, select streaming services, live entertainment, cosmetic stores, barber shops and hair salons, or pet supply stores)",
     "2x at restaurants",
     "1x on all other purchases",
     "Transferable ThankYou Points"
    ]'::jsonb
),
(
    'strata-elite', '10000000-0000-4000-8000-000000000031', 'Citi',
    'Checked against Citi''s card page on January 2, 2027. Terms can change, so check with Citi before you apply.',
    NULL,
    '{"dining": 3, "other": 1.5}'::jsonb,
    '[
     "$595 annual fee; no foreign transaction fees",
     "12x on hotels, car rentals and attractions booked on cititravel.com",
     "6x on air travel booked on cititravel.com",
     "6x at restaurants on Citi Nights (Friday and Saturday, 6 PM to 6 AM ET)",
     "3x at restaurants at any other time",
     "1.5x on all other purchases",
     "Up to $300 Annual Hotel Benefit each calendar year on a hotel stay of 2 nights or more booked through cititravel.com",
     "Up to $200 Annual Splurge Credit each calendar year on your choice of up to 2 participating brands (1stDibs, American Airlines, Best Buy, Future Personal Training, Live Nation; exclusions apply)",
     "Up to $200 Annual Blacklane Credit each calendar year ($100 Jan-Jun and $100 Jul-Dec)",
     "Up to $120 Global Entry or TSA PreCheck application fee credit every four years",
     "Priority Pass Select membership (1,500+ lounges) plus 4 American Airlines Admirals Club access passes per calendar year",
     "Transferable ThankYou Points",
     "Travel and shopping protections (terms apply)"
    ]'::jsonb
),
(
    'strata-premier', '10000000-0000-4000-8000-000000000032', 'Citi',
    'Checked against Citi''s card page on January 2, 2027. Terms can change, so check with Citi before you apply.',
    NULL,
    '{"flights": 3, "hotels": 3, "dining": 3, "groceries": 3, "gas": 3, "other": 1}'::jsonb,
    '[
     "$95 annual fee; no foreign transaction fees",
     "10x on hotels, car rentals and attractions booked on cititravel.com",
     "3x on air travel and other hotels",
     "3x at restaurants",
     "3x at supermarkets",
     "3x at gas and EV charging stations",
     "1x on all other purchases",
     "$100 hotel credit once per calendar year ($100 off a single hotel stay of $500 or more, excluding taxes and fees, booked through cititravel.com)",
     "Transfer points to airline and hotel partners such as American Airlines, JetBlue and Choice Hotels (minimum transfer 1,000 points)"
    ]'::jsonb
),
(
    'venture-x', '10000000-0000-4000-8000-000000000033', 'Capital One',
    'Checked against Capital One''s card page on January 2, 2027. Terms can change, so check with Capital One before you apply.',
    NULL,
    '{"other": 2}'::jsonb,
    '[
     "$395 annual fee; no foreign transaction fees",
     "10x miles on hotels and rental cars booked through Capital One Travel",
     "5x miles on flights and vacation rentals booked through Capital One Travel",
     "5x miles on Capital One Entertainment purchases",
     "2x miles on all other purchases",
     "$300 annual Capital One Travel credit for bookings through Capital One Travel",
     "10,000 anniversary bonus miles ($100) each year, starting on your first anniversary",
     "Up to $120 Global Entry or TSA PreCheck application fee credit every 4 years",
     "Capital One Lounge and Landing access plus 1,300+ Priority Pass lounges (primary cardholders)",
     "Transfer miles to 15+ travel loyalty programs",
     "Cell phone protection (insurance, not a credit): up to $800 per claim if your phone is stolen or damaged, $50 deductible, up to 2 claims and $1,600 per 12 months; pay your monthly cell phone bill with the card to be covered. Lost phones are excluded; terms apply"
    ]'::jsonb
);

-- The source keeps the product page each card already points at.
INSERT INTO revocred.catalog_sources (id, name, url, disclaimer, published_at)
SELECT t.source_id, t.issuer || ' ' || c.name || ' issuer page check 2027-01-02',
       CASE WHEN t.slug = 'discover-it-cash-back'
            THEN 'https://www.discover.com/credit-cards/cash-back/it-card/'
            ELSE s.url END,
       t.disclaimer, '2027-01-02T00:00:00Z'
FROM plain_details_20270102 t
JOIN revocred.catalog_cards c
  ON c.slug = t.slug AND c.owner_user_id IS NULL AND c.data_kind = 'issuer_snapshot'
JOIN LATERAL (
    SELECT source_id FROM revocred.card_catalog_versions
    WHERE catalog_card_id = c.id
    ORDER BY created_at DESC, id DESC
    LIMIT 1
) v ON true
JOIN revocred.catalog_sources s ON s.id = v.source_id;

-- Fees, tiers, card type and estimates are copied from the previous version.
INSERT INTO revocred.card_catalog_versions (
    catalog_card_id, source_id, dataset_version, summary, best_use,
    annual_fee_cents, reward_rates, benefits, transferable_points,
    travel_scope, minimum_credit_tier, rewards_type,
    first_year_bonus_estimate_cents, annual_benefit_estimate_cents, created_at
)
SELECT c.id, t.source_id, 'conservative-2027-01-02-v1', 'Source: ' || s.url,
       COALESCE(t.best_use, v.best_use), v.annual_fee_cents, t.reward_rates, t.benefits,
       v.transferable_points, v.travel_scope, v.minimum_credit_tier, v.rewards_type,
       v.first_year_bonus_estimate_cents, v.annual_benefit_estimate_cents,
       GREATEST(now(), v.created_at + interval '1 second')
FROM plain_details_20270102 t
JOIN revocred.catalog_sources s ON s.id = t.source_id
JOIN revocred.catalog_cards c
  ON c.slug = t.slug AND c.owner_user_id IS NULL AND c.data_kind = 'issuer_snapshot'
JOIN LATERAL (
    SELECT * FROM revocred.card_catalog_versions
    WHERE catalog_card_id = c.id
    ORDER BY created_at DESC, id DESC
    LIMIT 1
) v ON true;

-- A new version hides offers pinned to the old one, so each card's approved
-- official link moves to the new version. Affiliate offers are left alone.
CREATE TEMP TABLE plain_details_offers_20270102 AS
SELECT o.id AS old_offer_id, o.catalog_card_id, nv.id AS new_version_id,
       o.network, o.destination_url, o.starts_at
FROM revocred.card_catalog_versions nv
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
WHERE nv.dataset_version = 'conservative-2027-01-02-v1';

UPDATE revocred.affiliate_offers o SET approved = false
FROM plain_details_offers_20270102 r
WHERE o.id = r.old_offer_id;

INSERT INTO revocred.affiliate_offers (
    catalog_card_id, catalog_version_id, network, destination_url, approved,
    reviewed_by, reviewed_at, starts_at, ends_at, kind
)
SELECT catalog_card_id, new_version_id, network, destination_url, true,
       'Republished for plain card details catalog version 2027-01-02 (migration 41); see docs/official-application-links.md',
       '2027-01-02T00:00:00Z'::timestamptz, starts_at, '2027-07-01T00:00:00Z'::timestamptz, 'official'
FROM plain_details_offers_20270102
UNION ALL
SELECT v.catalog_card_id, v.id, 'Issuer direct',
       'https://www.discover.com/credit-cards/cash-back/it-card/', true,
       'Republished for plain card details catalog version 2027-01-02 (migration 41); see docs/official-application-links.md',
       '2027-01-02T00:00:00Z'::timestamptz, '2027-01-02T00:00:00Z'::timestamptz, '2027-07-01T00:00:00Z'::timestamptz, 'official'
FROM revocred.card_catalog_versions v
JOIN revocred.catalog_cards c ON c.id = v.catalog_card_id AND c.slug = 'discover-it-cash-back'
WHERE v.dataset_version = 'conservative-2027-01-02-v1';

-- The search index mirrors each catalog card's terms.
UPDATE revocred.card_reference_index r
SET rewards_type = CASE v.rewards_type WHEN 'travel' THEN 'points' ELSE v.rewards_type END,
    annual_fee_cents = v.annual_fee_cents,
    reward_rates = v.reward_rates, terms_status = 'verified',
    source_url = s.url, source_captured_on = '2027-01-02', disclaimer = s.disclaimer
FROM revocred.catalog_cards c
JOIN revocred.card_catalog_versions v
  ON v.catalog_card_id = c.id AND v.dataset_version = 'conservative-2027-01-02-v1'
JOIN revocred.catalog_sources s ON s.id = v.source_id
WHERE c.owner_user_id IS NULL AND c.data_kind = 'issuer_snapshot'
  AND lower(c.name) = lower(r.name) AND lower(c.issuer) = lower(r.issuer);

DROP TABLE plain_details_offers_20270102;
DROP TABLE plain_details_20270102;

-- +goose Down
-- Search rows return to the previous catalog version's terms and source.
UPDATE revocred.card_reference_index r
SET annual_fee_cents = v.annual_fee_cents,
    reward_rates = v.reward_rates, source_url = s.url,
    source_captured_on = COALESCE(s.published_at, now())::date, disclaimer = s.disclaimer
FROM revocred.catalog_cards c
JOIN LATERAL (
    SELECT * FROM revocred.card_catalog_versions
    WHERE catalog_card_id = c.id AND dataset_version <> 'conservative-2027-01-02-v1'
    ORDER BY created_at DESC, id DESC
    LIMIT 1
) v ON true
JOIN revocred.catalog_sources s ON s.id = v.source_id
WHERE c.owner_user_id IS NULL AND c.data_kind = 'issuer_snapshot'
  AND lower(c.name) = lower(r.name) AND lower(c.issuer) = lower(r.issuer)
  AND r.source_captured_on = '2027-01-02';
UPDATE revocred.card_reference_index
SET rewards_type = 'unknown', reward_rates = '{}'::jsonb, terms_status = 'partial'
WHERE slug = 'discover-discover-it-cash-back';

-- Map each republished offer back to the offer it replaced.
CREATE TEMP TABLE plain_details_down_20270102 AS
SELECT n.id AS new_offer_id, n.catalog_card_id, n.approved AS was_approved,
       (SELECT o.id FROM revocred.affiliate_offers o
        WHERE o.catalog_card_id = n.catalog_card_id
          AND o.kind = 'official'
          AND o.catalog_version_id = (
              SELECT pv.id FROM revocred.card_catalog_versions pv
              WHERE pv.catalog_card_id = n.catalog_card_id
                AND pv.dataset_version <> 'conservative-2027-01-02-v1'
              ORDER BY pv.created_at DESC, pv.id DESC
              LIMIT 1)
        ORDER BY o.created_at DESC, o.id DESC
        LIMIT 1) AS old_offer_id
FROM revocred.affiliate_offers n
WHERE n.reviewed_by = 'Republished for plain card details catalog version 2027-01-02 (migration 41); see docs/official-application-links.md';

INSERT INTO revocred.affiliate_click_days (offer_id, day, placement, clicks)
SELECT m.old_offer_id, d.day, d.placement, d.clicks
FROM revocred.affiliate_click_days d
JOIN plain_details_down_20270102 m ON m.new_offer_id = d.offer_id
WHERE m.old_offer_id IS NOT NULL
ON CONFLICT (offer_id, day, placement)
DO UPDATE SET clicks = revocred.affiliate_click_days.clicks + EXCLUDED.clicks;

DELETE FROM revocred.affiliate_click_days d
USING plain_details_down_20270102 m
WHERE d.offer_id = m.new_offer_id;

DELETE FROM revocred.affiliate_offers o
USING plain_details_down_20270102 m
WHERE o.id = m.new_offer_id;

UPDATE revocred.affiliate_offers o SET approved = true
FROM plain_details_down_20270102 m
WHERE o.id = m.old_offer_id
  AND m.was_approved
  AND NOT EXISTS (
      SELECT 1 FROM revocred.affiliate_offers a
      WHERE a.catalog_card_id = m.catalog_card_id AND a.approved);

DROP TABLE plain_details_down_20270102;

DELETE FROM revocred.card_catalog_versions WHERE dataset_version = 'conservative-2027-01-02-v1';
DELETE FROM revocred.catalog_sources WHERE name LIKE '% issuer page check 2027-01-02';
