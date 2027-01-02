# Deployment and operations

## OpenCode Go (developer testing only)

REVO never queries Postgres as an LLM and never receives a database password
or service-role key. The API loads **this authenticated user's** wallet, spend,
strategy, playbook, metrics, and server ranking. After per-message permission,
developer testing can ask DeepSeek V4.1 Flash through OpenCode Go to explain
those facts. Basic replies do not call external AI. Card selection stays
server-owned. Use synthetic data for testing.

```sh
make setup-opencode-go
make local-stop && make local-preview
```

The wizard writes `OPENCODE_GO_API_KEY` to gitignored `revocred-api/.env.local`
(mode 600). OpenCode Go is sold for coding-agent traffic; testing still needs
to comply with its terms. It is not the production provider for this app.

Development supports OpenAI-compatible settings through `AI_API_KEY`,
`AI_BASE_URL`, `AI_MODEL` and optional `AI_REASONING_EFFORT`, taking precedence
over `OPENCODE_GO_*`. Production requires explicit OpenAI settings and rejects
the testing fallbacks. Its Compose file also no longer maps legacy testing
variables into production `AI_*` variables. See
[railway.md](railway.md#revo-ai-provider).

### REVO chat

- **AI permission** is saved per account (`GET/PUT/DELETE /v1/chat/consent`)
  against the sharing-notice version. Changing the AI endpoint, model, search
  provider or notice wording changes the version, so members are asked again
  and stale permission falls back to basic answers. Guests pass
  `ai_consent_version` per message.
- **Modes:** every saved reply records `mode` (`ai` or `basic`). Provider
  outages fall back to a labelled basic answer.
- **Daily cap:** `CHAT_DAILY_AI_LIMIT` (default 60) external-AI replies per
  user per rolling 24 hours; over the cap the API returns 429
  `chat_daily_limit`.
- **Streaming:** `POST /v1/chat/messages` and `/v1/public/explain` answer as
  server-sent events (`status`, then `done` or `error`) when the client sends
  `Accept: text/event-stream`. A client disconnect cancels the model and saves
  nothing. Proxies must not buffer `text/event-stream` (the API sets
  `X-Accel-Buffering: no`).
- **History:** `DELETE /v1/chat/messages` clears a member's chat; feedback is
  `POST /v1/chat/messages/{id}/feedback`. Both are included in account export
  and removed by account deletion.
- **Web search** uses the Brave Search API when `SEARCH_API_KEY` is set.

## Local development

Use `make local-setup`, then `make local-preview` for a managed release build
and API on 8082/8083 (`make local-stop` to stop them), or `make api-run-local`
and `make flutter-web-real` for the interactive dev loop. `make verify-local`
manages a temporary API and tests real local auth/persistence. `make browser-smoke`
drives the real account/recovery journey in Chromium and reads delivered emails
from the local Mailpit UI port. The mock Nginx preview remains on 8081. After
changing `supabase/config.toml`, restart local Supabase to apply auth redirects;
do not reset the database.

`supabase/config.toml` describes **local** auth only (tunnel `site_url`, email
confirmation off, no SMTP). This checkout is linked to the production project,
so never run `supabase config push`, `supabase db push` or any `--linked`
reset from it: that would overwrite production's site URL, redirect allowlist,
confirmation and SMTP settings. Change hosted auth settings in the dashboard
or through the Management API (`/v1/projects/<ref>/config/auth`).

## Database access

Apply migrations 6–9 with a separate owner/migration login before deploying the
new API. Migration 6 is forward-only: its provenance repair cannot safely be
reversed. Provision the runtime login through an owner connection:

```sql
CREATE ROLE revocred_app LOGIN NOSUPERUSER NOCREATEDB NOCREATEROLE;
GRANT revocred_runtime TO revocred_app;
-- In psql use \password revocred_app to set its private password interactively.
```

The runtime URL must use `sslmode=verify-full` and the provider's trusted CA
(supply a CA outside the system bundle as PEM text in `DATABASE_CA_CERT`).
Pooler usernames must follow the provider's custom-role format. Never embed an
owner login or service-role key in Flutter. Keep `revocred` out of Supabase's
exposed Data API schemas.

## Production deployment

The hosted API runs on Railway; follow [railway.md](railway.md). The Compose
steps below remain for self-hosting.

1. Complete `production-readiness.md` in staging.
2. Supply `APP_DOMAIN`, `API_DOMAIN`, `TLS_EMAIL`, `SUPABASE_URL`, public
   `SUPABASE_ANON_KEY`, private runtime `DATABASE_URL`, and random private
   `METRICS_TOKEN` (32+ characters) through your secret store/environment.
   Compose implicitly reads the repository's local `.env`, so run production
   deployments with an explicit environment file:
   `docker-compose --env-file .env.production -f compose.production.yaml up --build -d`
   (`.env.production` is gitignored). Never let the local development `.env`
   feed a production build.
3. Run `make release-check` with `REVOCRED_PRODUCTION=true`,
   `REVOCRED_USE_MOCKS=false`, `REVOCRED_API_URL=https://<API_DOMAIN>` and
   `REVOCRED_AUTH_REDIRECT_URL=https://<APP_DOMAIN>/` (store builds use
   `com.revocred.app://auth-callback/`).
4. Verify a backup; apply migrations once with the migration login.
5. Run the Compose command from step 2.
6. Verify HTTPS, readiness, authentication, recommendations, export and recovery.

Only Caddy is exposed by production Compose. It obtains TLS certificates for
your domains. Metrics are blocked at the public gateway: scrape the private API
with `Authorization: Bearer <METRICS_TOKEN>`. Never commit filled-in env files,
signing keys, dumps or tokens. Image tags are version-pinned, not digest-pinned;
record/deploy resulting immutable image digests for formal releases.

## Health and monitoring

- `/healthz`: process liveness.
- `/readyz`: database access and required catalog/schema availability.
- `/metrics`: private Prometheus text counters protected by `Authorization: Bearer <METRICS_TOKEN>` (returns `404` when unauthenticated or when `METRICS_TOKEN` is unset):
  - `revocred_requests_total`
  - `revocred_errors_total` (HTTP 5xx responses)
  - `revocred_rate_limited_total` (HTTP 429 responses)
  - `revocred_rate_limit_errors_total` (shared rate-limiter backend failures/timeouts)
  - `revocred_client_errors_total` (privacy-minimized Flutter/platform error reports)
- JSON logs: request ID, method, path, status and duration.

### Viewing `/metrics`

```sh
curl -fsS -H "Authorization: Bearer $METRICS_TOKEN" https://api.revocred.com/metrics
```

Under production Compose, Caddy blocks `/metrics` publicly; scrape the private
API container directly. On Railway, `/metrics` is reachable over HTTPS only with
the matching bearer token (requests without it receive `404`).

### Automated external uptime checks and alerts

[`.github/workflows/uptime-check.yml`](../.github/workflows/uptime-check.yml)
runs [`scripts/uptime_check.py`](../scripts/uptime_check.py) every 30 minutes
(and on manual `workflow_dispatch`) against:

- `https://api.revocred.com/readyz` (HTTP 200 and JSON `"status": "ready"`)
- `https://api.revocred.com/v1/public/chat-disclosure` (HTTP 200 and JSON object)
- `https://api.revocred.com/v1/offers` (HTTP 200, and every Apply link still
  has at least 14 days left; renew them as described in
  [official-application-links.md](official-application-links.md))
- `https://api.revocred.com/privacy` (HTTP 200)
- Optional PWA URL when repository variable `PWA_HEALTH_URL` is set (for
  example `https://revocred-pwa.vercel.app` or `https://app.revocred.com`).

Each check retries up to 3 times with backoff before failing so transient
deploy handoffs do not page on-call, and writes per-endpoint latency to the
workflow log and job summary.

To enable Discord or Slack failure alerts:

1. Create an Incoming Webhook in Discord (Channel Settings → Integrations →
   Webhooks) or Slack (Apps → Incoming Webhooks).
2. In GitHub → Repository Settings → Secrets and variables → Actions:
   - Add secret `UPTIME_ALERT_WEBHOOK_URL` with the webhook URL. The probe
     automatically sends `{"content": ...}` for Discord webhooks, `{"text": ...}`
     for Slack webhooks, and a JSON payload with both fields for generic
     webhooks.
   - Optionally add repository variables `PWA_HEALTH_URL` (to monitor the hosted
     PWA) and `API_HEALTH_BASE_URL` (to override `https://api.revocred.com`).
3. Trigger **Actions → Uptime Check → Run workflow** to verify latency logging
   (pass a bogus `api_base_url` input once if you want to test alert delivery).

Suggested starting alerts: readiness failure for 1 minute, sustained 5xx above
1%, auth-provider failures, p95 latency above 2 seconds, pool saturation,
non-zero `revocred_rate_limit_errors_total`, and unexpected client errors/429s.
Tune after load tests. Configure external log collection/retention and incident
routing; the app cannot provision them.

### Rate limiting and multi-replica scaling

The API enforces fixed 1-minute windows: 600 requests/minute per remote peer,
120 reads and 30 writes/minute per authenticated user, plus tighter per-IP
limits on public endpoints (`/v1/public/explain`: 20, `/v1/public/plan`: 30,
`/v1/public/card-index`: 60) and `/v1/ai-plan/refresh` (10/user). Forwarded IP
headers are untrusted unless `CLIENT_IP_HEADER` names a header set by a trusted
edge (Railway: `X-Real-IP`); behind Caddy its traffic shares the peer limit.

- **Single replica (default):** `RATE_LIMIT_BACKEND=memory` keeps bounded
  per-process counters with zero database overhead. Restarts reset in-memory
  windows and `/metrics` counters; database quotas and retention persist.
- **Multi-replica (`RATE_LIMIT_BACKEND=postgres`):** stores shared counters in
  the `UNLOGGED` table `revocred.rate_limit_windows` (migration
  `000035_rate_limits.sql`) using an atomic `INSERT ... ON CONFLICT DO UPDATE`
  and periodic background expiry cleanup (`RATE_LIMIT_CLEANUP_INTERVAL`, default
  `5m`). Using an unlogged table avoids WAL write overhead; a PostgreSQL crash
  safely resets active 1-minute windows.
- **Latency spike / DB outage fallback:** each rate-limit query is bounded by
  `RATE_LIMIT_DB_TIMEOUT` (default `500ms`, max `5s`). On error or timeout, the
  API logs a structured warning (bucket name only, never raw IP/user ID) and
  increments `revocred_rate_limit_errors_total`. `RATE_LIMIT_FAIL_OPEN=true`
  (default) lets traffic through during transient DB hiccups; set
  `RATE_LIMIT_FAIL_OPEN=false` to fail closed with HTTP `503`
  (`rate_limit_unavailable`).

To enable multi-replica Postgres rate limiting on Railway:

1. Apply migration `000035_rate_limits.sql` with the owner database connection:
   `DATABASE_URL='<owner url>' make -C revocred-api migrate-up`.
2. Verify `numReplicas * DB_MAX_CONNS` fits comfortably inside Supabase's
   session-pooler connection limit.
3. In [`.railway/railway.ts`](../.railway/railway.ts), set
   `RATE_LIMIT_BACKEND: "postgres"` and raise `numReplicas` (for example `2`),
   then apply with `railway config plan && railway config apply`. The API
   checks table privileges on startup and logs `"rate_limit_backend":"postgres"`
   when ready.

## Backups and restore

Enable managed backups/PITR and define RPO/RTO and retention. For self-managed
PostgreSQL, schedule full logical `pg_dump --format=custom` backups using an
environment-supplied connection and dedicated backup role. Encrypt before
off-host storage. Capture required global roles separately. Do not store
plaintext dumps or passwords in this repository.

`make database-test` includes a local dump/restore drill. Production drills must
restore into an isolated database, provision the runtime role, then exercise
auth, wallets and recommendations against the restored service. Never test a
restore over the live database. Supabase-managed schemas require the provider's
restore procedure; the minimal local auth fixture is not a replacement.

## Rollback and incidents

Restore the previous compatible image digest for application failures. Do not
automatically reverse data migrations. If incompatible, deploy a forward fix
or restore a verified backup into an isolated replacement database and perform
a controlled cutover. Inspect readiness and request-ID logs first. Rotate
affected server secrets at the provider, redeploy and verify that client bundles
contain only public configuration.

## Catalog updates

Insert a new source with precise issuer URL/capture date and a new catalog
version with a unique dataset version; never update historical rows. Keep
modeled rates conservative: portal multipliers, caps and conditional credits
must not become unconditional rewards. Test independently calculated examples
and deactivate withdrawn products. Source review/publishing stays server-side.

## Android signing

Create local `revocred_flutter/android/key.properties` with `storeFile`,
`storePassword`, `keyAlias` and `keyPassword`. Signing files are ignored.
Release builds fail without signing configuration rather than use debug keys.
Test signed builds and callbacks on devices before store submission.
