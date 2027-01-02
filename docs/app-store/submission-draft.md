# App Store submission: text and answers

**Ready to paste, not submitted.** Written on 2027-01-02 against the release
candidate on `main`. Items in `[[...]]` are the only blanks. Submitting needs the
owner's go-ahead. Apple's limits: name and subtitle 30 characters, promotional
text 170, description 4,000, keywords 100 bytes, review notes 4,000 bytes.

## App information

| Field | Value |
| --- | --- |
| Name | RevoCred |
| Subtitle | Plan your card rewards |
| Primary language | English (U.S.) |
| Bundle ID | com.revocred.mobile |
| Category | Finance; secondary Education |
| Content rights | Yes, it contains third-party content (card names and facts), used to identify the cards |
| License agreement | Apple's standard EULA. Do not paste our terms as a custom EULA: they miss clauses Apple requires there |
| Privacy Policy URL | https://api.revocred.com/privacy |
| Support URL | https://api.revocred.com/support |
| Marketing URL | Blank. revocred.com still says early access, 13+ and another support address |
| Price | Free |
| Availability | United States only |
| Mac with Apple silicon / Apple Vision Pro | Both off |
| Copyright | 2026 RevoCred LLC |
| Version | 1.0.0 |

Seller: the individual Apple Developer account, so the store shows the account
holder's name. Decided 2027-01-01: submit from it first, and move to an
organization account only if Apple asks (guideline 5.1.1(ix)).

## Listing text

### Promotional text

```
Answer five quick steps and get a personalized credit card rewards plan, no account needed. Then see which card in your wallet fits dining, groceries, gas and travel.
```

### Description

```
Know which credit card to use, and what to do next.

RevoCred turns your goals, spending and current cards into a clear rewards plan. You enter everything yourself. RevoCred never connects to your bank, pulls your credit or asks for card numbers.

START WITHOUT AN ACCOUNT
Answer five short steps and see your full strategy report: a suggested order of cards, suggested timing between applications, and how the cards work together. Save or share it as a PDF. The Points Simulator and the plain-language cheat sheet are open to everyone too.

CREATE A FREE ACCOUNT TO
• Save your wallet and your plan
• See which of your own cards fits dining, groceries, gas, travel and other purchases
• Compare rewards, annual fees and credits
• Get in-app reminders about card credits, and about annual fees once you add your renewal month
• Ask REVO about your own cards

ASK REVO
REVO is an assistant that explains your cards and your plan. AI answers are optional. Before the first one, the app names the outside AI service, lists exactly what is shared and asks for your permission. You can choose basic answers from our own server instead, and you can turn AI off at any time in Profile. AI answers have a daily limit and can be wrong.

HOW CARDS ARE PICKED
Card suggestions come from fixed rules on our server. AI never picks or scores cards. Links to card issuers open in your browser.

YOUR DATA
Export your data or permanently delete your account inside the app. We do not sell your personal information or track you across other companies' apps and websites.

PLEASE NOTE
RevoCred is an educational tool for adults 18 and older in the United States. It is not a lender, card issuer or financial adviser, and it does not submit applications. Estimates and example trips are illustrations. Approval, rewards and savings are not guaranteed. Card terms change, so check the issuer's current terms before you apply. Never spend or borrow just to earn rewards.

RevoCred is independent and is not endorsed by any card issuer, payment network, airline or hotel. Card and company names belong to their owners.

Terms of Use: https://api.revocred.com/terms
Privacy Policy: https://api.revocred.com/privacy
```

### Keywords

```
credit,points,miles,cashback,wallet,travel,annual fee,strategy,perks,benefits,spending,groceries
```

No issuer, network, airline or hotel names: Apple does not allow other
companies' names here (2.3.7).

### What's New

Apple does not offer this field for the first version.

### Screenshots

Portrait PNG, no transparency, at 6.9 inch (1320 x 2868) and 6.3 inch
(1206 x 2622). iPhone only, so no iPad set. Made-up name and numbers.

## App Privacy answers

Data collected: **Yes**. Used for tracking: **No** for every type. These match
`revocred_flutter/ios/Runner/PrivacyInfo.xcprivacy`, checked by
`scripts/test_privacy_manifest.py`.

| Data type | Linked to the user | Purposes |
| --- | --- | --- |
| Contact Info: Name | Yes | App Functionality |
| Contact Info: Email Address | Yes | App Functionality; Developer's Advertising or Marketing (optional update emails) |
| Financial Info: Credit Info | Yes | App Functionality; Product Personalization |
| Financial Info: Other Financial Info | Yes | App Functionality; Product Personalization |
| User Content: Other User Content | Yes | App Functionality; Product Personalization |
| Identifiers: User ID | Yes | App Functionality |
| Usage Data: Product Interaction | Yes | App Functionality; Analytics |
| Diagnostics: Other Diagnostic Data | No | App Functionality |

Everything else is not collected. **Purchase History: not collected** in this
version, because the purchase library never starts without its key. Add it back
with the version that sells a subscription. Product Interaction is linked
because the daily AI count is stored with the account.

## Age rating

Answer **No** or **None** to every question, then use **Override to Higher Age
Rating: 18+** (our terms set a minimum age of 18). Two answers to remember:

- User-Generated Content and Messaging and Chat: No. REVO is a private
  assistant; people cannot reach each other.
- Advertising: No. Change it to Yes before any paid placement or paid partner
  link goes live.

## Export compliance

Already answered in the app (`ITSAppUsesNonExemptEncryption` is false): standard
HTTPS only.

## App Review information

Sign-in required: **Yes**. Passwords are never in Git. They are on the owner's
computer in `~/.config/revocred/app_review_account` and
`~/.config/revocred/app_review_delete_account`.

- Main account: the one in `app_review_account`. Confirmed, finished plan,
  sample wallet, AI permission off (so Apple sees the sharing notice) and a
  higher daily AI limit. The app shows only the count, never a paid plan.
- Deletion account: `appreview-delete@revocred.com`.
- Contact: `[[CONTACT FIRST AND LAST NAME]]`, `[[CONTACT PHONE]]`,
  support@revocred.com
- Attachment (recommended): a short signed letter from RevoCred LLC allowing the
  account holder to publish the app.

### Notes

```
RevoCred is an educational credit card rewards planner for adults in the United States. Users type in their own goals, spending and cards. The app does not connect to banks, pull credit, issue or broker credit, submit applications, hold or move money, or ask for card numbers. Card suggestions come from fixed rules on our server; AI never picks or scores cards.

PUBLISHER: The app is owned by RevoCred LLC and submitted by [[ACCOUNT HOLDER NAME]], its [[ROLE AT THE LLC]]. The service is informational only and provides no regulated financial service.

WITHOUT AN ACCOUNT: On the first screen tap "Build my strategy", answer five steps and see the full strategy report. You can save or share it as a PDF. The report also links to the cheat sheet and the Points Simulator. An account is needed only for saved data: wallet, reminders and REVO.

SIGN-IN: Use the account in the sign-in fields. It is confirmed and has a completed plan and sample wallet. To test account deletion, please use this second account so the first stays available:
appreview-delete@revocred.com / [[DELETION TEST PASSWORD]]

REVO (AI ASSISTANT): Tap the "Ask REVO" tab and send a question. Before the first AI answer a sheet names the AI service (OpenAI) and lists what is shared: the question, up to eight recent messages, first name, life stage, credit level, spending, cards, strategy and card ranking. "Agree and continue" turns on AI answers, "Basic answer instead" uses only our server, and "Cancel" sends nothing. Permission can be turned off in Profile > AI answers (REVO). REVO covers cards, rewards, travel and money. Messages and answers go through a moderation check, and each answer has a Report button. There is a daily limit on AI answers; after that, basic answers still work.

POINTS SIMULATOR: On Home, scroll to "Points Simulator". Flights and hotel stays are labeled examples from fixed tables, not live prices. Nothing can be booked.

ACCOUNT DELETION: Profile > Account settings, export and deletion. Enter the password, tap "Delete my account", then confirm. Data export is on the same screen.

PURCHASES: This version has no in-app purchases, subscriptions or paid features. The app file contains the RevenueCat library for a possible later version. It is not configured, and no product is offered.

LINKS: Apply links open the card issuer's own website in the browser. They earn us no commission and unlock nothing in the app. Profile > Expert help opens the website of a separate one-to-one consultation service, which is optional and unlocks nothing in the app.

CARD NAMES AND PICTURES: Names are used only to identify the cards people own or compare. The pictures are our own illustrations, not issuer artwork. We claim no endorsement.

PERMISSIONS: The app does not ask for camera, microphone, photos, contacts, location, notifications or tracking. Reminders appear only inside the app.

Privacy: https://api.revocred.com/privacy
Support: https://api.revocred.com/support, support@revocred.com
```

## Before pressing Submit

1. Fill the `[[...]]` blanks above in App Store Connect, not in Git.
2. Open the privacy, terms and support pages on a phone. No `[[` may remain.
3. Sign in once with each review account on the exact build, then sign out.
4. Check that REVO's sharing notice names OpenAI.
5. Do the ten real-iPhone checks: sign-up email and code, password reset link,
   share sheet, swipe back, VoiceOver, large text, no signal, and delete account.

The subscription stays off. When it ships, see [subscription.md](subscription.md),
add Purchase History to the privacy answers and rewrite the PURCHASES note.
