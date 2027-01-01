import '../models/app_models.dart';

const strategyOwnedCardsExplanation =
    'These cards are already in your wallet, including any outside this roadmap. No new application is needed for them.';

const strategyRolesExplanation =
    'Your strategy is a card ladder: apply in this order, one card at a time. A card you already own fills its step. Spending amounts do not change the ladder; paying rent or a mortgage adds Bilt Blue at the end.';
const strategyEligibilityExplanation =
    'Space applications at least 4 months apart between card 1 and card 2, then at least 6 months apart. Check issuer rules before each application; timing and approval are not guaranteed.';

String strategyValueExplanation(AppData data) => data.ongoingValue == null
    ? 'Current wallet estimate only, not the completed strategy. Annual fees for cards you don’t have yet are not included. No benefit breakdown is available; do not assume credits or bonuses are included. Not guaranteed.'
    : 'Current wallet only: spending rewards + conditional usable credits (70% for reviewed relevant credits) + recurring anniversary rewards - annual fees. One cent per point/mile. Enrollment, merchant use, caps and renewal eligibility apply; credited purchases may not earn points. Excludes welcome bonuses, travel redemption uplift and annual fees for cards you don’t have yet. Not guaranteed.';
