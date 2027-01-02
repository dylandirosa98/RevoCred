// Card terms as the API sends them, in the wording of migration 000032.
import 'package:revocred_flutter/core/models/app_models.dart';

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
  'id': '20000000-0000-4000-8000-000000000016',
  'issuer': 'American Express',
  'name': 'American Express Gold Card',
  'annual_fee_cents': 32500,
  'reward_rates': {'dining': 4, 'groceries': 4, 'flights': 3, 'other': 1},
  'benefits': amexGoldCatalogBenefits,
});

CreditCard ventureXCard() => CreditCard.fromApiJson({
  'id': '20000000-0000-4000-8000-000000000015',
  'issuer': 'Capital One',
  'name': 'Capital One Venture X Rewards Credit Card',
  'annual_fee_cents': 39500,
  'reward_rates': {'travel': 2, 'other': 2},
  'benefits': ventureXCatalogBenefits,
});
