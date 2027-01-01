// Card terms as the API sends them: catalog benefits from migration 000032
// and OpenCard community lines in the format carddata/cache.go builds.
import 'package:revocred_flutter/core/models/app_models.dart';

const amexGoldId = '20000000-0000-4000-8000-000000000016';
const ventureXId = '20000000-0000-4000-8000-000000000015';

const amexGoldCommunityRates = [
  '1x — 1x on other eligible purchases',
  '4x — Restaurants worldwide',
  '4x — U.S. supermarkets · cap: {"amount":25000,"currency":"USD","period":"calendar_year"}',
  '3x — Flights booked directly with airlines or via Amex Travel',
];

const amexGoldCommunityBenefits = [
  'Uber Cash / dining credit bundle — Monthly Uber Cash and periodic dining statement credits when enrolled; exact amounts change with offer terms.',
  "Dunkin' statement credit — Monthly Dunkin' credit when enrolled; terms apply.",
  'Purchase Protection — Covers eligible purchases against accidental damage or theft for a limited period. · conditions: See American Express Guide to Benefits.',
  'Car Rental Loss and Damage Insurance — Secondary coverage on eligible rentals when paid with the card.',
];

const amexGoldCatalogBenefits = [
  r'$325 annual fee; no foreign transaction fees',
  r'4x at restaurants worldwide (up to $50,000 per calendar year, then 1x)',
  r'4x at U.S. supermarkets (up to $25,000 per calendar year, then 1x)',
  '5x on prepaid hotels booked through AmexTravel.com or Amex Travel App; 3x on flights booked direct or via Amex Travel; 2x on prepaid car rentals and cruises via AmexTravel.com',
  r'Up to $100 Resy credit per calendar year ($50 Jan-Jun and $50 Jul-Dec at qualifying U.S. Resy restaurants; enrollment required)',
  r'Up to $84 Dunkin credit per year ($7 monthly at U.S. Dunkin locations; enrollment required)',
  r'$120 Uber Cash per year ($10 monthly for U.S. rides and orders; add Gold to Uber account and pay with an Amex card)',
  r'Up to $120 dining credit per year ($10 monthly at Grubhub/Seamless, Buffalo Wild Wings, Five Guys, The Cheesecake Factory, and Wonder; enrollment required)',
  r'$100 property credit on eligible Hotel Collection stays booked through AmexTravel.com (two-night minimum)',
  'Transfer points to participating airline and hotel travel partners',
  'Verify current terms with American Express; conditional credits are excluded from recommendation rankings',
];

const ventureXCommunityRates = [
  '2x — Unlimited 2x miles on every purchase',
  '10x — Hotels and rental cars booked through Capital One Travel',
  '5x — Flights and vacation rentals booked through Capital One Travel',
  '5x — Capital One Entertainment purchases',
];

const ventureXCommunityBenefits = [
  r'$300 Capital One Travel credit — $300 annual credit for hotels, flights, vacation rentals and related Capital One Travel purchases.',
  '10,000 anniversary bonus miles — Earn 10,000 bonus miles after each account anniversary, starting with the first.',
  'Capital One Lounges and Landings access — Primary cardholders: access to Capital One Lounge and Landing locations subject to space; guest and authorized-user policies updated in 2026 — confirm current terms.',
  'Priority Pass lounges — Access to 1,300+ participating Priority Pass lounges worldwide after enrollment; guest rules may differ from Capital One Lounges.',
  'TSA PreCheck or Global Entry credit — Statement credit for TSA PreCheck or Global Entry application fee when charged to the card; amount/cadence per Capital One terms.',
];

const ventureXCatalogBenefits = [
  r'$395 annual fee; no foreign transaction fees',
  'Unlimited 2x miles on all other purchases, every day',
  '10x miles on hotels and rental cars and 5x miles on flights and vacation rentals via Capital One Travel; 5x miles on Capital One Entertainment',
  r'$300 annual Capital One Travel credit for bookings through Capital One Travel',
  '10,000 anniversary bonus miles each year starting with the first anniversary',
  'Capital One Lounge and Landing access plus 1,300+ Priority Pass lounges (primary cardholders)',
  r'Global Entry or TSA PreCheck application fee credit every 4 years; cell phone protection up to $800 (terms apply); transfer miles to 15+ travel loyalty programs',
  'Verify current terms with Capital One; portal multipliers, credits, and anniversary miles are excluded from recommendation rankings',
];

CreditCard amexGoldCard() => CreditCard.fromApiJson({
  'id': amexGoldId,
  'issuer': 'American Express',
  'name': 'American Express Gold Card',
  'annual_fee_cents': 32500,
  'reward_rates': {'dining': 4, 'groceries': 4, 'flights': 3, 'other': 1},
  'benefits': amexGoldCatalogBenefits,
  'community_data': {
    'id': 'us-amex-gold',
    'last_verified': '2026-07-25',
    'issuer_url':
        'https://www.americanexpress.com/us/credit-cards/card/gold-card/',
    'currency_label': 'Membership Rewards points',
    'reward_rates': amexGoldCommunityRates,
    'benefits': amexGoldCommunityBenefits,
    'rewards': {
      'redemption_notes':
          'Transfer partners and statement credits via Amex Travel; rates vary.',
    },
  },
});

CreditCard ventureXCard() => CreditCard.fromApiJson({
  'id': ventureXId,
  'issuer': 'Capital One',
  'name': 'Capital One Venture X Rewards Credit Card',
  'annual_fee_cents': 39500,
  'reward_rates': {'travel': 2, 'other': 2},
  'benefits': ventureXCatalogBenefits,
  'community_data': {
    'id': 'us-capital-one-venture-x',
    'last_verified': '2026-07-24',
    'issuer_url': 'https://www.capitalone.com/credit-cards/venture-x/',
    'currency_label': 'Capital One miles',
    'reward_rates': ventureXCommunityRates,
    'benefits': ventureXCommunityBenefits,
    'travel_perks': {
      'lounge_access': {
        'program': 'Priority Pass',
        'notes': 'Enrollment required',
      },
    },
    'rewards': {
      'redemption_notes':
          'Miles redeem via Capital One Travel or transfer partners; 10,000 anniversary bonus miles after each account anniversary.',
    },
  },
});
