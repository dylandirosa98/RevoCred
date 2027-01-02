# Official application links

Until an affiliate network is approved, every Apply button points at the
issuer's own product or application page. Migration 11 seeds one `official`
offer per active issuer-snapshot card (14 total). These earn no commission and
the UI says so ("Official issuer link. RevoCred earns no commission from this
link."). The commission disclosure appears only for `kind = 'affiliate'`.

The links were originally checked on 2026-09-25 against issuer listing pages
and expire on 2026-12-25 so a stale link cannot linger. An independent
re-audit on 2026-11-23 ([card data audit 2026-11-23](card-data-audit-2026-11-23/README.md))
verified:

- All 10 Chase, American Express, and Citi product URLs from migration 11
  continue to return HTTP 200 live product pages.
- All 4 Capital One `marketableOfferId` links (`48308`, `48321`, `47672`,
  `48137`) still return HTTP 200 (client-side SPA shell), but Capital One's
  live product pages now embed rotated offer IDs (`42214` Savor Student,
  `42700` Quicksilver, `42144` SavorOne, `42623` Venture X). Verify these in a
  browser — or switch to the stable product page URLs (`/credit-cards/...`) —
  when republishing before 2026-12-25.
- Migration `000032_catalog_audit_2026_11_23.sql` publishes new immutable
  `card_catalog_versions` (`conservative-2026-11-23-v1`) for all 14 cards. By
  design (`revocred-api/internal/store/affiliate.go`), publishing a newer
  catalog version hides superseded offers until an operator revokes the old
  offers and republishes against the new `catalog_version_id` via
  `go run ./cmd/offers -publish` with `"kind": "official"`. Issuer pages change
  product URLs without notice.

**2026-12-06 refresh (migration 38).** Migration 32's new catalog versions had
hidden all 14 offers in production (no Apply buttons showed). Migration 38
retires them and republishes 17 official links (the 14 plus Strata Premier,
Savor and Bilt Blue) on each card's newest catalog version, valid until
2027-03-06. Capital One now uses stable product pages
(`/credit-cards/<card>/`) instead of rotating `marketableOfferId` links. Any
future migration that publishes a new catalog version for a card must
republish that card's offer in the same release.

**2026-12-19 cell phone protection (migration 39).** Venture X, The Platinum
Card and Bilt Blue get a new catalog version (`conservative-2026-12-19-v1`)
that adds a cell phone protection line, so the migration also retires each
card's 2026-12-06 offer and republishes the same link on the new version
(same window, ends 2027-03-06). Scoring inputs are copied unchanged. Terms
checked on 2026-12-19:

- Venture X: product page ("reimbursed up to $800") and the Visa Infinite
  Guide to Benefits it links to
  (`ecm.capitalone.com/WCM/card/benefits-guide/visa-benefits-guides/visa-infinite-english.pdf`):
  $800 per claim, 2 claims and $1,600 per 12 months, $50 deductible, bill paid
  with the card.
- Platinum: product page and the Amex Cell Phone Protection Guide to Benefits
  (`americanexpress.com/.../CPP_GTB_3f1bed_a11y.pdf`): $800 per claim, $50
  deductible, 2 approved claims per 12 months, prior month's wireless bill paid
  with the card.
- Bilt Blue: product page and the Blue Card Guide to Benefits
  (`bilt.com/terms/blue-card-guide-to-benefits`): $800 per claim, $1,000 and 2
  claims per 12 months, $50 deductible.
- Not listed on the official page or current guide, so no row was added:
  Freedom Flex (Chase guide in effect 09/20/2026 has no cell phone
  protection), Sapphire Preferred, Sapphire Reserve, Amex Gold (not an
  eligible account in the Amex guide), Strata Premier, Strata Elite, Savor.
  The Citi and Capital One Savor guides are not linked from their product
  pages; confirm with the issuer if this comes up again.

**2027-01-01 card details (migration 40).** From the client's "Credit Card
information" document. Platinum, Venture X, Sapphire Reserve, Sapphire
Preferred and Strata Premier get a new catalog version
(`conservative-2027-01-01-v1`) with each dollar credit on its own line, re-read
that day on the product pages linked above; their links are republished with the
same window (ends 2027-03-06). Blue Cash Everyday joins the catalog with
`americanexpress.com/us/credit-cards/card/blue-cash-everyday/` (ends
2027-04-01). Two category rates the issuers publish were missing and are now
scored: Platinum 5x direct flights (capped at $500,000 a year) and Sapphire
Preferred 3x streaming. Not listed on the Platinum page that day, so not added:
Equinox, Saks Fifth Avenue and SoulCycle credits.

**2027-01-02 plain card details (migration 41).** Every catalog card (19) gets a
new catalog version (`conservative-2027-01-02-v1`) written for members: one
earning rate per line, each with its limit, no "verify" or ranking remarks, and
the foreign transaction fee stated on every card. Each line was read that day on
the card's product page. The exceptions are Discover it Cash Back's quarterly
limit and foreign transaction fee, which come from Discover's other published
pages because the product page does not state them. Streaming is now 3% for Savor
and Savor for Students, as Capital One publishes. All offers are retired and
republished on the new versions, plus Discover it Cash Back for the first time
(`discover.com/credit-cards/cash-back/it-card/`). **All 19 links end on
2027-07-01**: re-check the pages and publish again before then, or every Apply
button disappears that day.

When an affiliate partner is approved, revoke the card's official offer and
publish the partner link with `"kind": "affiliate"`; the disclosure switches
automatically. See [affiliate operations](affiliate-operations.md).

Placements counted: `recommendation`, `strategy`, `report`, `card_details`.
Apply is offered on any browsed card the user does not own, but the top
recommendation keeps the primary button and a "Recommended next move" label;
other cards show an outlined button that reminds the user which card their
strategy prioritizes. When the plan asks for a wait before the next card, the
wait is shown first and its button is outlined too. Rankings never read offer data.
