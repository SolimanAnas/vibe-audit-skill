# The vibe-coding sweep

Mistakes AI assistants ship most often, grouped by surface. Each entry: **Spot** (what to search
for in this repo), **Why it happens** (so you know where to look), **Fix**. Apply only what Step 1
says exists; mark the rest N/A in one line.

## Contents

1. Secrets that reach the browser
2. Backend-as-a-service rules (Supabase, Firebase, Appwrite, PocketBase)
3. Auth that looks present but is not enforced
4. Trusting the client
5. Payments and webhooks
6. AI and LLM features
7. Code that fails open
8. Injection the AI wrote for you
9. Fetching URLs, files and redirects
10. Tokens, sessions and crypto done by hand
11. Supply chain and hallucinated packages
12. Leftovers: debug routes, seeds, mocks, logs
13. Abuse and cost
14. Configuration and deployment

---

## 1. Secrets that reach the browser

- **Spot:** env names with a public prefix holding a secret: `NEXT_PUBLIC_*`, `VITE_*`,
  `REACT_APP_*`, `EXPO_PUBLIC_*`, `PUBLIC_*` (SvelteKit/Astro), `NUXT_PUBLIC_*`, `GATSBY_*`
  containing `KEY`, `SECRET`, `TOKEN`, `PASSWORD`, `SERVICE`, `PRIVATE`. Keys passed into
  `define`/`DefinePlugin`/`env` blocks of the bundler config. Keys hard-coded in client
  components ("use client", `src/components`, `pages/` without server code), mobile bundles, or
  `public/`.
- **Why:** the assistant hits "undefined in the browser" and fixes it by adding the public prefix.
- **Typical offenders:** OpenAI/Anthropic/Gemini keys, Stripe **secret** keys (`sk_live_`),
  Supabase `service_role`, Firebase Admin credentials, database URLs, Resend/SendGrid/Twilio
  keys, Mapbox secret tokens, GitHub tokens.
- **Public by design (say so, don't flag):** Supabase anon/publishable key (only if RLS is on,
  see §2), Firebase web config, Stripe publishable key (`pk_`), Google Maps browser keys
  restricted by referrer.
- **Also check:** `.env` committed or missing from `.gitignore`; secrets in git history
  (`git log -p -S'sk_'`); keys in `README`, screenshots, `docker-compose.yml`, CI logs; source
  maps published in production that reveal server code.
- **Fix:** move the call to a trusted side (API route, server action, edge function) that holds
  the key; rotate any key that was ever public; keep only public-by-design keys in public env
  names.

## 2. Backend-as-a-service rules

When the browser talks to the database directly, the rules are the only control.

- **Supabase:**
  - Tables with RLS disabled (`alter table … enable row level security` missing in migrations;
    check `supabase/migrations/*.sql`). Any `create policy … using (true)` or
    `with check (true)` on user data is "allow anyone".
  - Policies that compare to a client-supplied column instead of `auth.uid()`.
  - `service_role` key anywhere outside server code or edge-function secrets.
  - Storage buckets marked public that hold private files; storage policies missing.
  - Edge functions with `verify_jwt = false` (`supabase/config.toml`) that touch user data.
  - Views and `security definer` functions bypass RLS; RPC functions callable by `anon`.
  - **CANNOT VERIFY** if policies live only in the dashboard: ask for a schema dump.
- **Firebase:** `firestore.rules` / `storage.rules` / `database.rules.json` with
  `allow read, write: if true;`, `if request.auth != null` on data that belongs to one user
  (any signed-in user can read everyone's), expiry-based test-mode rules
  (`request.time < timestamp.date(...)`).
- **Appwrite / PocketBase:** collection permissions `any` / `role:all`, empty API rules.
- **Fix:** enable rules, scope every policy to the owner (`auth.uid() = user_id`), move admin
  operations to a trusted function, add a test that a second user cannot read the first user's
  rows.

## 3. Auth that looks present but is not enforced

- **Hidden UI is not protection:** admin pages guarded by `if (!user) router.push('/login')` in a
  client component, menu items hidden by role, while the API/server action they call has no check.
- **Next.js middleware-only auth:** `middleware.ts` in the wrong folder (must sit beside `app/`
  or in `src/`), a `matcher` that excludes `/api` or the route in question, or relying on
  middleware as the only guard (middleware bypasses have happened, e.g. the
  `x-middleware-subrequest` CVE in some Next.js versions; check the installed version). Each data
  access must re-check.
- **Server actions are public endpoints.** Every `'use server'` function can be called directly
  with any arguments; each needs its own session and permission check.
- **IDOR:** handlers that take `userId`, `ownerId`, `accountId`, `orgId` from the body, query or
  path and use it to read or write, instead of the session. Includes "get by id" routes with no
  ownership check.
- **Auth decided on the client:** `isAdmin` in local storage, role in a client-readable cookie
  that the server believes, JWT decoded (not verified) on the server.
- **Documented but never wired:** a `requireAuth` helper or auth middleware that exists but is not
  imported by the routes; a `// TODO: add auth` left in place. Grep for the helper's call sites
  and compare with the route list.
- **OAuth:** missing `state`, wildcard redirect URIs, linking accounts by unverified email.
- **Fix:** one server-side choke point per data access (`requireUser()` in every handler or a
  data-access layer that always scopes by session), session-derived ids only.

## 4. Trusting the client

- Prices, totals, discounts, quantities (negative or huge), currency, plan/tier, credits, trial
  end dates, `role`, `isAdmin`, `verified`, `ownerId`, `status: 'paid'` accepted from the request.
- **Mass assignment:** `update(req.body)`, `{ ...body }` spread into an ORM create/update,
  `Object.assign(user, input)`; lets a user set `role` or `credits`.
- Validation only in the form (zod schema used client-side, not on the server).
- **Fix:** re-derive server-side (look up the price by product id; compute totals; read role from
  the DB), allowlist fields per operation, validate on the server with the same schema.

## 5. Payments and webhooks

- Checkout amount or price id taken from the client; success page that grants access on redirect
  (`?success=true`) instead of on a verified webhook.
- Webhook handlers that do not verify the signature (Stripe `constructEvent` with the raw body,
  GitHub `X-Hub-Signature-256`, Clerk/Svix headers), or parse JSON before verifying (breaks the
  raw-body signature).
- No idempotency: replayed events grant credits twice. Race conditions on coupons and balances
  (check-then-update without a transaction or atomic update).
- **Fix:** server-side price lookup, grant on verified webhook only, store processed event ids,
  atomic updates.

## 6. AI and LLM features

- **Model key in the browser** (see §1) or a proxy route that forwards any prompt with no auth
  or limit, which is a free LLM for the internet.
- **No cost controls:** no per-user/IP rate limit, no `max_tokens`, unbounded conversation
  history, user-chosen model names (an attacker picks the most expensive model), loops/agents
  without a step cap.
- **Prompt injection with tools:** model output that triggers actions (send email, run SQL,
  fetch URLs, file writes) without allowlists and confirmation; retrieved documents or user
  content that can instruct the model; system prompts containing secrets.
- **Output rendered as HTML:** markdown from the model rendered with `dangerouslySetInnerHTML`,
  `v-html`, `marked` without sanitising; links/images that exfiltrate data via URLs.
- **Data leakage:** other users' data in shared context, embeddings searched without a tenant
  filter, logs of full prompts with PII.
- **Fix:** keys server-side, auth + per-user limits + `max_tokens` + fixed model allowlist,
  sanitise rendered output, tenant-scoped retrieval, human confirmation for side-effecting tools.

## 7. Code that fails open

- `try { verify(...) } catch { /* ignore */ }` then continue as authorised.
- `if (process.env.NODE_ENV !== 'production') skipAuth`; feature flags defaulting to "allow".
- Rate limiter or captcha that allows when its store errors or the env var is missing.
- `catch (e) { return NextResponse.json({ ok: true }) }`.
- Permission helpers that return `true` by default; `switch` with `default: allow`.
- **Fix:** deny on error; make missing config a startup failure in production.

## 8. Injection the AI wrote for you

- SQL built with template strings (`db.query(\`… ${id}\`)`, `sql.raw`, `$queryRawUnsafe`,
  `execute(f"...")`); NoSQL operators from JSON bodies (`{ "$ne": null }` into a Mongo filter).
- XSS: `dangerouslySetInnerHTML`, `innerHTML`, `v-html`, `{@html}`, unescaped template output,
  markdown rendered without sanitising, `href={userUrl}` allowing `javascript:`.
- Command injection: `exec(\`convert ${file}\`)`; use argument arrays.
- `eval`, `new Function`, `vm.runInContext` on user input.
- Regex built from user input (ReDoS), `RegExp(userInput)`.
- **Fix:** parameterised queries, framework escaping, schema validation that rejects objects
  where strings are expected, `execFile` with arrays.

## 9. Fetching URLs, files and redirects

- **SSRF:** "import from URL", link previews, image proxies, webhooks-to-user-URL that fetch any
  address (cloud metadata `169.254.169.254`, `localhost`, internal hosts). Next.js
  `images.remotePatterns` with `hostname: '**'` turns the optimiser into an open proxy.
- **Uploads:** type from the file name or client `Content-Type`; no size limit; served from the
  app origin as HTML/SVG (stored XSS); public buckets for private files; path traversal in
  file names.
- **Open redirects:** `?next=`, `returnTo`, `redirect_uri` used unchecked (see the checklist for
  the control-character bypasses).
- **Fix:** allowlist hosts and schemes, block private IP ranges after DNS resolution, sniff file
  bytes, serve user files with `Content-Disposition`/separate origin, validate redirects.

## 10. Tokens, sessions and crypto done by hand

- `Math.random()` or `Date.now()` for tokens, reset codes, invite codes, file names.
- `jwt.decode` instead of `jwt.verify`; algorithm `none` accepted; HS256 secret like `"secret"`
  or a default in code; tokens that never expire.
- Tokens in `localStorage` (readable by any XSS); cookies without `HttpOnly`, `Secure`,
  `SameSite`.
- Password reset tokens reusable, long-lived, or leaked in logs/URLs to third parties; email
  enumeration through different responses.
- Plain-text or fast-hash passwords (`md5`, `sha256` without a KDF).
- String comparison for secrets (`===`) instead of constant-time.
- **Fix:** `crypto.randomBytes`/`crypto.randomUUID`, verified JWTs with strong secrets from env,
  HttpOnly cookies, single-use short-lived reset tokens, bcrypt/argon2, `timingSafeEqual`.

## 11. Supply chain and hallucinated packages

- **Slopsquatting:** dependencies that don't exist or were registered recently under a name an
  AI invented. Check every unfamiliar dependency: does the registry page exist, who publishes it,
  when, how many downloads, does the repo match?
- Typosquats of popular names; packages added but never imported.
- No lockfile, or CI installing without `--frozen-lockfile`/`npm ci`.
- `postinstall` scripts in new dependencies.
- Scripts from CDNs without SRI; ES-module imports from CDNs (cannot carry integrity: vendor).
- Outdated framework versions with known CVEs (run the ecosystem's audit command).
- **Fix:** remove unknown packages, pin and lock, audit in CI, vendor CDN code.

## 12. Leftovers: debug routes, seeds, mocks, logs

- Test/debug endpoints (`/api/test`, `/api/debug`, `/api/seed`, `/api/reset`, `/admin/setup`)
  reachable in production.
- Seed scripts creating `admin@example.com` / `password123` that run on deploy; default admin
  credentials in README.
- Mock auth or mock payment providers still enabled; `SKIP_AUTH`, `DISABLE_AUTH` flags.
- `console.log(user)`, logged tokens, request bodies with passwords; stack traces returned to
  the client (`error.message` in JSON responses).
- Source maps in production revealing server logic; `.git` or `.env` served by a static host.
- **Fix:** delete or guard behind admin auth + env, generic error responses, scrub logs.

## 13. Abuse and cost

- Unauthenticated endpoints that send mail/SMS (sign-up, invites, contact forms, OTP), call paid
  APIs, generate media, or run heavy queries, with no per-IP/per-user/per-identity limit.
- Limits stored in memory on serverless (reset every cold start, not shared across instances).
- Per-IP limits that trust a forgeable `X-Forwarded-For`.
- Global caps that let one attacker block everyone (partial mitigation only).
- Unbounded queries: `?limit=100000`, no pagination cap, `select *` exports, GraphQL depth.
- **Fix:** limits in a shared store (DB/Redis/platform), keyed by the right identity, enforced on
  the trusted side, with a clear 429; caps on page size.

## 14. Configuration and deployment

- CORS `*` with credentials, or reflecting any `Origin`; CSRF missing on cookie-authenticated
  mutating routes.
- No security headers or CSP; `X-Frame-Options` missing (clickjacking on account pages).
- Debug mode on in production (`debug=True`, verbose error pages).
- CI workflows without `permissions:`, using `pull_request_target` with PR code, or echoing
  secrets.
- Docker images that copy `.env` in; public object-storage buckets with listing on.
- Preview deployments wired to production databases or keys.
- **Fix:** see `checklist.md` §11 and §15, and `process.md`.
