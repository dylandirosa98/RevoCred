import '../models/app_models.dart';

const strategyOwnedCardsExplanation =
    'You already have these cards, so there is nothing to apply for. Some may not be part of this plan.';

const strategyRolesExplanation =
    'Apply in this order, one card at a time. A card you already own fills its step. How much you spend does not change the order. Paying rent or a mortgage adds Bilt Blue at the end.';
const strategyEligibilityExplanation =
    'Wait at least 4 months between card 1 and card 2, then at least 6 months before each later card. Check the issuer’s rules before each application. Approval is never guaranteed.';

String strategyValueExplanation(AppData data) => data.ongoingValue == null
    ? 'An estimate for the cards you have now, not for the finished plan. Annual fees of cards you do not have yet are left out. Nothing here is guaranteed.'
    : 'An estimate for the cards you have now, not for the finished plan: the rewards on your spending, plus 70% of the yearly credits you are likely to use, plus anniversary rewards, minus annual fees. One point counts as one cent. Welcome bonuses, better value from travel bookings and annual fees of cards you do not have yet are left out. Nothing here is guaranteed.';
