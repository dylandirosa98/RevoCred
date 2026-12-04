# Hosted release state

Current handoff updated November 8, 2026 from the evidence in
[the dated App Store review](review-2026-11-08.md). No hosting configuration,
account, DNS, plan or credentials were changed by this documentation update.

## Update — December 4, 2026

Read-only audit (variable names, public endpoints, DNS, Supabase Management
API reads and read-only SQL). Nothing hosted was changed.

- **API:** `https://api.revocred.com` (Railway, Let's Encrypt to Feb 2027) runs
  commit `99f2dd5`; `/healthz`, `/readyz` 200; `/metrics` and the RevenueCat
  webhook 404; protected routes 401. CORS allows only the Vercel PWA and
  `app.revocred.com`; other origins get 403. Go tests and vet pass.
- **Railway variables present:** `APP_ENV`, `DATABASE_URL`, `DATABASE_CA_CERT`,
  `SUPABASE_URL`, `SUPABASE_ANON_KEY`, `METRICS_TOKEN`, `CLIENT_IP_HEADER`,
  `DB_MAX_CONNS`, `CORS_ALLOWED_ORIGINS`, `AI_API_KEY`, `AI_BASE_URL`,
  `AI_MODEL`, `CHAT_*_LIMIT`, `SEARCH_PROVIDER` (`AI_REASONING_EFFORT`,
  `SEARCH_API_KEY`, `SEARCH_BASE_URL` empty). **Absent:** all `REVENUECAT_*`,
  `MODERATION_ALERT_WEBHOOK_URL`.
- **AI:** still OpenCode Go / `deepseek-v4.1-flash` (testing). Switching to
  OpenAI needs only `AI_API_KEY` (`sk-…`), `AI_BASE_URL=https://api.openai.com/v1`
  and `AI_MODEL` (a model that accepts `reasoning_effort`, since an empty
  `AI_REASONING_EFFORT` sends `low`), then redeploy.
- **Supabase auth:** site URL `https://revocred.com`; allowlist includes
  `com.revocred.app://auth-callback/` (and `/**`), `https://revocred.com/**`,
  `app.revocred.com` and the Vercel PWA. Custom SMTP is Resend
  (`no-reply@revocred.com`; Resend DKIM and `send.` records published).
  Email confirmation on, secure email change on, minimum password 12.
  Recovery/confirmation templates are Supabase's stock wording.
- **Database:** migrations 28–35 are present, but `goose_db_version` records
  only up to 31 (32–35 were applied by hand without recording). Every
  `revocred` table with a user column cascades from `auth.users`, so
  `delete_account` removes the auth user and all application rows.
- **Backups:** organization plan is **Free**: no scheduled backups listed,
  PITR off. Not acceptable for paid launch.
- **Legal:** `api.revocred.com/privacy|terms|support` serve content with the
  owner placeholders still unfilled and name OpenCode/DeepSeek. All
  `revocred.com/privacy|terms|support` paths return 404. The landing page links
  `support@revocredapp.com`, a domain that does not exist.
- **Mail/DNS:** `revocred.com` MX is Google Workspace; no root SPF record, no
  Google DKIM, DMARC `p=none`. `app.revocred.com` does not resolve.
- **Monitoring:** the Uptime Check workflow passes on
  `dylandirosa98/RevoCred`, but no `UPTIME_ALERT_WEBHOOK_URL` secret is set, so
  failures alert no one.

## Update — November 25, 2026

Public checks only; nothing hosted was changed.

- `https://api.revocred.com/privacy`, `/terms` and `/support` return 200 (served
  by the API since November 11). They still contain the owner placeholders
  `[[COMPANY LEGAL NAME]]`, `[[MAILING ADDRESS]]`, `[[EFFECTIVE DATE]]` and
  `[[GOVERNING LAW STATE]]`; fill them with `scripts/fill_legal_facts.py`.
- `/v1/public/chat-disclosure` still names **OpenCode Go and DeepSeek
  (testing)**, `deepseek-v4.1-flash`. The OpenAI switch waits on the owner's
  OpenAI account.
- `/v1/public/explore-rewards` serves the same flight/hotel tables as the repo.
- `app.revocred.com` does not resolve yet (PWA DNS TODO in `AGENTS.md`); this
  does not affect the iOS app.

## Current evidence (November 8)

- Live API health/readiness, public catalog/index, offers and Explore Rewards
  responded during that review. Supabase Auth settings also responded.
- Unauthenticated bootstrap/export/wallet/chat/consent requests returned 401;
  metrics returned 404. These are public boundary checks, not authenticated
  hosted account-lifecycle acceptance.
- Live chat disclosure named **OpenCode Go and DeepSeek (testing)** with
  `deepseek-v4.1-flash`. Final launch-provider selection, data controls and
  acceptance remain open; do not present planned OpenAI settings as deployed fact.
- The landing page loaded over HTTPS, but tested `/privacy`, `/privacy-policy`,
  `/terms` and `/support` paths returned 404. Alternate approved URLs and mailbox
  delivery remain unverified.

Earlier `.local/release-readiness/hosting.json` observations of inactive Supabase,
empty Railway and unresolved domains are historical and superseded for service
availability. They do not describe the current deployment. Exact current hosting
configuration, billing continuity and monitoring ownership still need owner
verification; live endpoint success alone does not establish those facts.

## Database and operational gate

Local database restore tests do not prove hosted recoverability. Earlier backup
flags (`backups: null`, `pitr_enabled: false`, `walg_enabled: true`) are historical,
not a current backup inventory or recovery guarantee. Before any hosted database
write, inspect current schemas/migrations/roles without logging private rows,
verify a recoverable backup and rollback plan, and use the migration owner rather
than the restricted API runtime role. Do not infer migration state from local tests.

Verify hosted SMTP, native callback allowlists, confirmation, recovery, email
changes and deletion with disposable accounts on the exact processed iOS build.
No installed hosted lifecycle pass is established by the public endpoint checks.
Confirm monitoring/alerts, support/report ownership and a hosted recovery point.

## Release configuration gate

Use the actual stable HTTPS API URL and public Supabase values in the release
configuration. Keep database credentials, service-role keys, AI credentials and
metrics secrets server-side. Finalize the launch AI recipient and align its
runtime disclosure, legal pages and Connect privacy answers with actual processor
practices. Do not substitute fixture values or developer credentials for approved
release configuration.

**Hosted services respond, but end-to-end release readiness remains unverified.**
The review found `.env.ios.json` absent and no signed, processed TestFlight build
with device acceptance. Public policy/support publication, final provider testing,
hosted native account journeys, signing and Connect metadata remain release gates.
