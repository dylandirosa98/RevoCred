# RevoCred → TestFlight

The repository can validate public iOS configuration on Linux, build a signed
IPA on a configured Mac, or build, sign and upload to TestFlight from GitHub's
macOS runners ([automated upload](#automated-testflight-upload-no-mac-needed)).
It does **not** submit for App Review, prove hosted readiness or guarantee
approval. Resolve the findings in
[iOS review readiness](ios-review-readiness.md) before distributing real-user
builds. Account-scoped, revocable AI permission is implemented locally but still needs native
acceptance testing; final legal/support facts remain open.

## 1. Apple setup (operator, once)

- This is a client-owned app: use the **client's** membership, team, bundle ID
  and App Store Connect record. A separate paid membership for the contractor
  is not required to publish through the client's account.
- If the client is enrolled as an **organization**, ask their Account Holder
  or Admin to invite your Apple Account through App Store Connect → Users and
  Access with Developer access and the appropriate signing-resource permission.
  Use your own login with two-factor authentication, never the client's password.
- If the client is enrolled as an **individual**, an App Store Connect invitation
  does not grant Developer Program/signing membership. The client must handle
  signing/provisioning, or establish an appropriate organization/team setup.
  Confirm the enrollment type before assuming the team will appear in Xcode.
  See Apple's [user-access guidance](https://developer.apple.com/help/app-store-connect/manage-your-team/add-and-edit-users/).
- Active Apple Developer membership; accepted current agreements and an
  appropriate seller/legal entity for the app's sensitive financial information.
- Register the final bundle ID and create the matching App Store Connect app.
  Runner ID: `com.revocred.mobile` (changed 2026-12-04 to match the existing App
  Store Connect record, Apple ID 6764402700; permanent after the first upload).
  The release script rejects any other ID and checks that Debug/Profile/Release
  agree. The auth URL scheme stays `com.revocred.app` (it need not match the
  bundle ID), and so does the product ID `com.revocred.app.revo_ai_monthly`.
- Version 1 is iPhone-only (`TARGETED_DEVICE_FAMILY = 1`). iPads run it in
  iPhone mode; shipping iPad support later is allowed, removing it is not.
- Install full Xcode **26+**, iOS **26+** SDK and compatible macOS. Complete
  Xcode's first-launch setup and select it with `xcode-select`. These are the
  upload requirements checked on 2026-10-19; recheck Apple's requirements before
  submission. The app's minimum deployment target is iOS 15.
  **From April 2027 uploads need Xcode 27 and the iOS 27 SDK** (ITMS-90725).
  GitHub has an `xcode-27` runner, but on 2027-01-01 it was dropping jobs
  (actions/runner-images#15616) and Flutter's Xcode 27 fixes were not yet in the
  pinned stable release (flutter/flutter#194488). Switch both iOS workflows
  before the end of March.
- Install the same Flutter revision as CI:
  `6b182d2c7585eba26d4edce0f97630effd256c33` (see `.github/workflows/check.yml`).
  Put that SDK's `bin` on PATH. Do not silently upgrade the SDK for release.
- Run `flutter pub get --enforce-lockfile` in `revocred_flutter`, open
  `revocred_flutter/ios/Runner.xcworkspace`, select Runner → Signing &
  Capabilities, choose your team and configure automatic signing. No team is
  committed yet. Confirm the final identifier and signing for Release.
- Keep certificates, private keys, profiles and passwords out of Git/chat. Use
  Xcode's account/keychain tools; do not put signing secrets in Dart defines.

## 2. Configure the installed app (public values only)

From the repository root, stage known public service inputs from the gitignored
production preview without sourcing shell code or copying backend secrets:

```sh
python3 scripts/ios_release.py --prepare
```

This creates gitignored `.local/ios/public-config.incomplete.json` exclusively
(no overwrite). It copies only the API URL, Supabase URL and public publishable/anon
key from `.env.prod-preview`, sets production/no-mocks flags and preserves the native
callback below. It deliberately leaves six fields empty: legal entity, monitored
support email, jurisdiction, effective date, privacy URL and terms URL. The staged
file **fails release validation** until the owner supplies those approved facts and
published policy destinations. Preparation is offline and establishes no hosted,
legal or signing acceptance. Never substitute guessed facts or placeholder URLs.

After those inputs are approved, copy the staged file to `.env.ios.json`, fill the
six empty fields, and run the validation below. Alternatively start from
`config/ios-release.example.json` and replace every empty/template value. Keep JSON
values as strings, including `"false"` and `"true"`. Never copy the server `.env`;
the validator rejects extra keys. Both local files are gitignored, but **everything
in them is embedded in the app and readable by users**.

Outside explicit `--prepare`, the release script does not read `.env.prod-preview`.
It does not read `.env`, `.env.local`, `.env.share`, Railway secrets or
production database credentials. It does not contact any services for preflight.
Configure the exact Supabase redirect allowlist entry:

```text
com.revocred.app://auth-callback/
```

Verify production SMTP, confirmation, recovery and email changes on a device.
Use a stable API domain, not a temporary tunnel or local address. Configure the
API/runtime role, apply migrations with the migration owner, confirm `/readyz`,
backup/restore and monitoring; see [Railway](railway.md) and
[operations](operations.md). Passing syntax checks does not verify any of these.

**AI environment separation:** production uses the client's OpenAI project/key
in server-side Railway secrets, never in this iOS JSON. The production API
requires explicit `AI_API_KEY`, `AI_BASE_URL=https://api.openai.com/v1` and
`AI_MODEL` when external AI is enabled. The developer's OpenCode Go/DeepSeek
key is testing-only and is not inherited in production. See
[the provider configuration and consent contract](railway.md#revo-ai-provider).

Validate offline (works on Linux):

```sh
make ios-release-check
python3 -m unittest discover -s scripts -p 'test_*release*.py'
```

## 3. Create the signed archive and IPA (Mac)

```sh
mkdir -p .local/ios
cp config/ios-export-options.example.plist .local/ios/ExportOptions.plist
```

Set `teamID` to the same Apple team selected in Xcode. The example uses
`method=app-store-connect`, `destination=export`, automatic signing and symbol
upload. The script refuses an implicit upload destination. Teams using manual
signing should export matching options from Xcode and supply that local plist.

After committing the intended release changes and ensuring hosted readiness:

```sh
make ios-release FLUTTER=flutter DART=dart IOS_BUILD_NUMBER=1
```

Choose a fresh positive build number for **every** upload; `1` is only an example
for the first upload. The marketing version currently comes from
`revocred_flutter/pubspec.yaml` (`1.0.0`). `make ios-release` runs `make check`,
validates the public config/native project/export options/toolchain, enforces
the pinned Flutter revision and dependency lockfile, then invokes:

```sh
flutter build ipa --release --build-number=1 \
  --dart-define-from-file=../.env.ios.json \
  --export-options-plist=../.local/ios/ExportOptions.plist
```

The script uses absolute file paths internally. Outputs are under
`revocred_flutter/build/ios/archive/` and `revocred_flutter/build/ios/ipa/`.
Retain the exact archive and dSYMs for crash symbolication, along with commit,
Flutter/Xcode versions, marketing/build number and deployment version. Do not
commit build/signing artifacts. The repository does not yet enforce clean-tree
release provenance; record the exact release commit and avoid uncommitted cuts.

## 4. Native acceptance gate

Record device/OS, build number, date, result and evidence for each row. All rows
start **unverified**, not passed. Use iPhones (version 1 is iPhone-only), a small
screen, increased text size and VoiceOver; spot-check iPhone mode on an iPad.

| Journey | Required evidence |
| --- | --- |
| Install/cold launch/resume | No crash, stuck loader or layout overflow |
| Guest questionnaire → report | Real API result, honest assumptions, no mock fallback |
| Sign up/confirm/resend/sign in/sign out | Delivered email and correct cold/warm native callback |
| Password recovery/email change/session expiry | Return to correct screen; stale token gives recoverable error |
| Wallet add/edit/remove and plan refresh | Account-isolated saved values; consistent deterministic results |
| AI consent/decline/revoke/account switch | No external AI calls without permission; planning still usable |
| REVO slow/failing/offline | Recoverable error; no duplicate sends or private cross-account data |
| Strategy PDF export/share | Native share sheet works on iPhone |
| Apply links/privacy/support | Correct destinations, actual disclosure, no dead links |
| Account export/delete | Export readable; deletion removes hosted auth/live data and local private state |
| Airplane mode/poor network/IPv6-only | No crash; clear retry/errors and no endless loader |
| Accessibility | Usable focus order, labels, contrast, text scaling and keyboard behavior |

In Xcode Organizer inspect and validate the archive: identifiers, signing,
entitlements, app icon, minimum OS, encryption declaration and aggregate privacy
report including third-party SDK manifests. The static checker is intentionally
not a substitute for Xcode validation or App Store Connect processing.

## 5. Upload and beta distribution (operator)

1. Run the [automated workflow](#automated-testflight-upload-no-mac-needed),
   or open the exact `.xcarchive` in Xcode Organizer, validate it and upload it
   (or upload the exported IPA with Apple's Transporter). `make ios-release`
   itself never uploads.
2. Wait for App Store Connect processing; resolve warnings/errors rather than
   treating an upload as acceptance. Confirm version/build/bundle ID match.
3. Complete encryption/export compliance and the applicable beta information,
   feedback email, contact information and tester groups.
4. Start with internal testers who are eligible App Store Connect users. This
   normally does not require Beta App Review; still verify device behavior and
   privacy before using real accounts. Test the **processed TestFlight build**.
5. External testers require Beta App Review as applicable. Supply a working,
   confirmed review account, accurate beta description, test instructions,
   support/policy URLs and contact information. Keep services available.
   Draft review notes are in [the review report](ios-review-readiness.md).
6. A public App Store release is a separate submission. Complete listing,
   screenshots using fictional data, category, age-rating questions, privacy
   answers, territory/trader/legal details and current review requirements.
   Don't describe unshipped consent or unsupported financial claims.

## Automated TestFlight upload (no Mac needed)

`.github/workflows/ios-testflight.yml` builds, signs and uploads from GitHub's
free macOS runners (free for public repositories). It is **manual only**:
GitHub → Actions → "iOS TestFlight (signed build + upload)" → Run workflow.
"Upload" is off by default: run once like that as a sign-only rehearsal, then tick it. GitHub only offers the Run
button for workflows on the default branch, so this file must be on `main`.

It uses [codemagic-cli-tools](https://github.com/codemagic-ci-cd/cli-tools)
(pinned) with an App Store Connect API key: on the first run it creates an
Apple Distribution certificate from `CERTIFICATE_PRIVATE_KEY` and an App Store
provisioning profile for the workflow's `BUNDLE_ID`, then reuses them. Before
the long build it checks that the certificate key is 2048-bit RSA, that the API
key works and that an App Store Connect app record uses `BUNDLE_ID`, and stops
with a named error otherwise (so it never registers a stray App ID). Nothing is committed and no IPA or signing file is
kept as an artifact except the dSYMs (90 days) for crash symbolication.

### One-time setup (after the Apple Developer account is approved)

1. **App record.** In App Store Connect → Apps → "+", create the app with the
   bundle ID that the workflow's `BUNDLE_ID`, the Xcode project and
   `scripts/ios_release.py` all use (a release test keeps them in step). If the
   ID is not offered yet, register it first under Certificates, Identifiers &
   Profiles → Identifiers. The workflow refuses to run without this record.
2. **API key.** App Store Connect → Users and Access → Integrations → App Store
   Connect API → **Team Keys** → "+" (on an Individual membership only the
   Account Holder can do this, after clicking "Request Access" once). Role
   **Admin** (needed to create the distribution certificate and profiles).
   Individual keys cannot use Apple's provisioning endpoints, so they will not
   work ([Apple](https://developer.apple.com/documentation/appstoreconnectapi/creating-api-keys-for-app-store-connect-api)).
   Download the `.p8` once; note the Key ID and the Issuer ID shown above the
   table. The Account Holder must also have accepted the latest agreements in
   App Store Connect → Business and on the developer site.
   Apple allows only a few Apple Distribution certificates per team: if
   Certificates, Identifiers & Profiles already lists the maximum, revoke an
   unused one first or the first run cannot create its certificate.
3. **Certificate private key** (any machine):
   `ssh-keygen -t rsa -b 2048 -m PEM -N '' -f revocred_dist_key` and use the
   contents of `revocred_dist_key` (not `.pub`). Keep it with the team's
   secrets; reusing it lets later runs reuse the same certificate.
4. **Release config.** Create `.env.ios.json` as in section 2 (legal facts
   filled, real production URLs) and confirm `make ios-release-check` passes.
5. **Repository secrets** (Settings → Secrets and variables → Actions), or
   `gh secret set NAME < file`:

   | Secret | Value |
   | --- | --- |
   | `APP_STORE_CONNECT_ISSUER_ID` | Issuer ID |
   | `APP_STORE_CONNECT_KEY_IDENTIFIER` | Key ID |
   | `APP_STORE_CONNECT_PRIVATE_KEY` | Full contents of `AuthKey_<KeyID>.p8` |
   | `CERTIFICATE_PRIVATE_KEY` | Full contents of `revocred_dist_key` |
   | `IOS_RELEASE_CONFIG` | Full contents of `.env.ios.json` |

   The workflow stops with the list of missing secret names if any is unset.

### Each upload

The build number defaults to the workflow's run number plus 100 (the earlier
app reached build 62); enter a larger one if
an earlier upload used a higher number (App Store Connect rejects reuse). The
marketing version comes from `pubspec.yaml` (`1.0.0`); TestFlight files builds
under that exact string, so if the App Store version in App Store Connect reads
`1.0`, rename it to `1.0.0` before submitting for review. After the run, wait 5–30 minutes
for processing, answer export compliance if asked (the app declares standard
encryption only), then add internal testers in TestFlight. Section 4's device
acceptance still applies to every processed build.

## CI scope

`.github/workflows/ios.yml` compiles the native release code on macOS using
production flags but **non-routable fixture endpoints**, without signing, on
every push to `main`/`release/**`. It uses no Apple secrets and cannot produce
a distributable build. Hosted simulators occasionally hang right after boot (install or launch never
returns); the launch smoke erases and retries the whole boot, install and
launch up to three times before failing. It
complements the existing Linux checks, not device tests, privacy acceptance or
Beta Review. Signed uploads are the separate manual workflow above.
