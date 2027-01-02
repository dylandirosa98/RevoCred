// Railway Infrastructure as Code for the RevoCred API. See docs/railway.md.
//
// Only the Go API runs on Railway. The Flutter app ships through the App Store
// and Play Store, and Supabase hosts Auth and Postgres.
//
// Secrets are never written here. They are Railway shared variables on each
// environment and reach the service as ${{shared.NAME}} references.
import { defineRailway, github, project, service } from "railway/iac";

export default defineRailway((ctx) => {
  const api = service("api", {
    source: github("dylandirosa98/RevoCred", {
      branch: "main",
      rootDirectory: "revocred-api",
      // Deploy only after the GitHub "Verify" workflow passes.
      checkSuites: true,
    }),
    build: {
      builder: "DOCKERFILE",
      dockerfilePath: "Dockerfile",
      watchPatterns: ["/revocred-api/**"],
    },
    deploy: {
      healthcheckPath: "/readyz",
      healthcheckTimeout: 60,
      restartPolicyType: "ON_FAILURE",
      restartPolicyMaxRetries: 5,
      // Single replica uses zero-overhead in-memory rate limits. Before raising
      // numReplicas above 1, apply migration 35 (000035_rate_limits) and set RATE_LIMIT_BACKEND to
      // "postgres" below (see docs/railway.md and docs/operations.md).
      numReplicas: 1,
      // Covers SHUTDOWN_TIMEOUT (50s), which covers the longest REVO answer
      // (45s), so a release does not cut off anyone's reply.
      drainingSeconds: 55,
    },
    env: {
      APP_ENV: "production",
      // Railway's edge sets X-Real-IP; the container is only reachable through it.
      CLIENT_IP_HEADER: "X-Real-IP",
      // "memory" (default, single replica) or "postgres" (shared across replicas).
      RATE_LIMIT_BACKEND: "memory",
      // Fail open on transient rate-limit DB errors (logged + counted on /metrics).
      RATE_LIMIT_FAIL_OPEN: "true",
      DB_MAX_CONNS: "10",
      DATABASE_URL: ctx.shared.DATABASE_URL,
      DATABASE_CA_CERT: ctx.shared.DATABASE_CA_CERT,
      SUPABASE_URL: ctx.shared.SUPABASE_URL,
      SUPABASE_ANON_KEY: ctx.shared.SUPABASE_ANON_KEY,
      METRICS_TOKEN: ctx.shared.METRICS_TOKEN,
      // Production is OpenAI-only. The developer's OPENCODE_GO_* settings are
      // testing-only; see docs/railway.md. No key keeps deterministic replies.
      AI_API_KEY: ctx.shared.AI_API_KEY,
      AI_BASE_URL: ctx.shared.AI_BASE_URL,
      AI_MODEL: ctx.shared.AI_MODEL,
      AI_REASONING_EFFORT: ctx.shared.AI_REASONING_EFFORT,
      // SearXNG needs only a private service URL; Brave additionally needs a key.
      SEARCH_API_KEY: ctx.shared.SEARCH_API_KEY,
      SEARCH_PROVIDER: ctx.shared.SEARCH_PROVIDER,
      SEARCH_BASE_URL: ctx.shared.SEARCH_BASE_URL,
      CHAT_DAILY_AI_LIMIT: ctx.shared.CHAT_DAILY_AI_LIMIT,
      CHAT_FREE_DAILY_AI_LIMIT: ctx.shared.CHAT_FREE_DAILY_AI_LIMIT,
      // REVO AI subscriptions (RevenueCat). Leave the shared variables unset
      // until the App Store product and RevenueCat project exist: an empty
      // REVENUECAT_WEBHOOK_AUTH keeps the webhook off and hides purchases.
      // See docs/app-store/subscription.md.
      REVENUECAT_WEBHOOK_AUTH: ctx.shared.REVENUECAT_WEBHOOK_AUTH,
      REVENUECAT_SECRET_API_KEY: ctx.shared.REVENUECAT_SECRET_API_KEY,
      REVENUECAT_ENTITLEMENT_ID: ctx.shared.REVENUECAT_ENTITLEMENT_ID,
      REVENUECAT_ALLOW_SANDBOX: ctx.shared.REVENUECAT_ALLOW_SANDBOX,
      // Optional public HTTPS webhook for privacy-minimized alerts when members
      // report a REVO answer as harmful or offensive. Leave unset to disable.
      // See docs/moderation-operations.md.
      MODERATION_ALERT_WEBHOOK_URL: ctx.shared.MODERATION_ALERT_WEBHOOK_URL,
      // Browser origins allowed to call the API (comma-separated HTTPS origins).
      // Native apps send no Origin; leave empty unless a web build is in use.
      CORS_ALLOWED_ORIGINS: ctx.shared.CORS_ALLOWED_ORIGINS,
    },
  });

  return project("RevoCred", { resources: [api] });
});
