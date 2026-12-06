-- +goose Up
-- Official issuer links, re-checked 2026-12-06 (HTTP 200 product pages, no
-- RevoCred referral ID or affiliate parameter). Two problems are fixed here:
--   1. Migration 32 published new catalog versions for every card, which hid
--      all of migration 11's offers (they point at superseded versions), and
--      those offers also expire on 2026-12-25.
--   2. The three ladder cards from migration 37 had no Apply link.
-- Capital One moves to stable product pages instead of rotating
-- marketableOfferId links. Each offer is pinned to the card's newest catalog
-- version, so publishing a newer version later hides it again until
-- republished (see docs/official-application-links.md). Review within 90 days.
CREATE TEMP TABLE official_links_20261206(slug TEXT PRIMARY KEY, url TEXT NOT NULL);
INSERT INTO official_links_20261206(slug,url) VALUES
 ('freedom-rise','https://creditcards.chase.com/cash-back-credit-cards/freedom/rise'),
 ('freedom-flex','https://creditcards.chase.com/cash-back-credit-cards/freedom/flex'),
 ('freedom-unlimited','https://creditcards.chase.com/cash-back-credit-cards/freedom/unlimited'),
 ('sapphire-preferred','https://creditcards.chase.com/rewards-credit-cards/sapphire/preferred'),
 ('sapphire-reserve','https://creditcards.chase.com/rewards-credit-cards/sapphire/reserve'),
 ('savor-for-students','https://www.capitalone.com/credit-cards/savor-student/'),
 ('quicksilver','https://www.capitalone.com/credit-cards/quicksilver/'),
 ('savorone','https://www.capitalone.com/credit-cards/savorone/'),
 ('venture-x','https://www.capitalone.com/credit-cards/venture-x/'),
 ('savor','https://www.capitalone.com/credit-cards/savor/'),
 ('amex-gold','https://www.americanexpress.com/us/credit-cards/card/gold-card/'),
 ('amex-platinum','https://www.americanexpress.com/us/credit-cards/card/platinum/'),
 ('double-cash','https://www.citi.com/credit-cards/citi-double-cash-credit-card'),
 ('strata','https://www.citi.com/credit-cards/citi-strata-credit-card'),
 ('strata-premier','https://www.citi.com/credit-cards/citi-strata-premier-credit-card'),
 ('strata-elite','https://www.citi.com/credit-cards/citi-strata-elite-credit-card'),
 ('bilt-blue','https://www.bilt.com/card/blue');

-- Retire the stale official offers (affiliate offers are left alone).
UPDATE revocred.affiliate_offers o SET approved=false
FROM revocred.catalog_cards c JOIN official_links_20261206 l USING(slug)
WHERE o.catalog_card_id=c.id AND o.approved AND o.kind='official';

INSERT INTO revocred.affiliate_offers(catalog_card_id,catalog_version_id,network,destination_url,approved,reviewed_by,reviewed_at,starts_at,ends_at,kind)
SELECT c.id,v.id,'Issuer direct',l.url,true,'Official link refresh 2026-12-06; see docs/official-application-links.md','2026-12-06T00:00:00Z','2026-12-06T00:00:00Z','2027-03-06T00:00:00Z','official'
FROM official_links_20261206 l JOIN revocred.catalog_cards c USING(slug)
JOIN LATERAL (SELECT id FROM revocred.card_catalog_versions WHERE catalog_card_id=c.id ORDER BY created_at DESC,id DESC LIMIT 1) v ON true
WHERE c.is_active AND c.owner_user_id IS NULL AND c.data_kind='issuer_snapshot'
AND NOT EXISTS(SELECT 1 FROM revocred.affiliate_offers o WHERE o.catalog_card_id=c.id AND o.approved);
DROP TABLE official_links_20261206;

-- +goose Down
-- Click history references these offers, so retire them instead of deleting,
-- then restore migration 11's offers for cards that have no approved offer.
UPDATE revocred.affiliate_offers SET approved=false
WHERE approved AND kind='official'
AND reviewed_by='Official link refresh 2026-12-06; see docs/official-application-links.md';

UPDATE revocred.affiliate_offers o SET approved=true
WHERE o.kind='official' AND NOT o.approved AND o.reviewed_at='2026-09-25T00:00:00Z'
AND NOT EXISTS(SELECT 1 FROM revocred.affiliate_offers a WHERE a.catalog_card_id=o.catalog_card_id AND a.approved)
AND o.id=(SELECT id FROM revocred.affiliate_offers x WHERE x.catalog_card_id=o.catalog_card_id AND x.kind='official'
          AND x.reviewed_at='2026-09-25T00:00:00Z' ORDER BY x.created_at DESC NULLS LAST, x.id DESC LIMIT 1);
