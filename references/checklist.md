# Security checklist

Each item: **Look for** (how to find it), **Verify** (how to prove it), **Fix** (the pattern that
worked), **Test** (what regression test to add). Items marked ★ were real, exploitable findings
in past audits.

## Contents

1. Injection and output encoding
2. Redirects and URL handling
3. Authentication and sign-in codes
4. Sessions, cookies and CSRF
5. Authorisation
6. Rate limits and abuse controls
7. Client IP and proxies
8. Secrets and configuration
9. Uploads and files
10. Real-time streams, workers and background jobs
11. HTTP headers and CSP
12. Third-party code and supply chain
13. Service workers and offline caching (PWA)
14. Privacy and data lifecycle
15. CI/CD and repository
16. Static hosting (GitHub Pages, Netlify, S3)
17. App-store packaging (PWA/TWA)

---

## 1. Injection and output encoding

### ★ Reflected XSS: a URL parameter written into HTML

- **Look for:** `innerHTML`, `outerHTML`, `insertAdjacentHTML`, `document.write`, template
  literals assigned to HTML, `dangerouslySetInnerHTML`, `v-html`, `|safe`, `{{{ }}}`. Trace the
  source: `location.search`, `URLSearchParams`, `location.hash`, `postMessage`, API data.
- **Verify:** open the page with `?q=<img src=x onerror=alert(document.domain)>`; a fired dialog or
  an injected element confirms it. Empty-result and error messages are the usual culprits
  ("No results for “…”").
- **Fix:** `textContent` / `createTextNode` / framework escaping. If HTML is required, one shared
  `escapeHtml` that escapes `& < > " '` (several hand-rolled copies with different coverage is
  itself a bug). Add a CSP as a second line of defence.
- **Test:** Playwright: load the payload URL, assert no dialog fired (`page.on('dialog')`), the
  payload is shown as literal text, and no injected element exists. Must fail on the old code.

### Third-party values into HTML (avatar URLs, OAuth profile names)

- **Look for:** provider fields (`avatar_url`, `picture`, `name`) interpolated into HTML.
- **Fix:** set `img.src` as a property, or render through the framework. Low risk but cheap.

### `dangerouslySetInnerHTML` for theme CSS or config

- **Verify** the values are validated (e.g. colours restricted to `#rrggbb`) or constant. If so,
  record as **Fine** with the reason.

### SQL injection

- **Look for:** string concatenation or template strings into SQL, `sql.raw`, `.query(\`...${}`.
- **Fix:** ORM or parameterised/tagged queries; `sql.raw` only with constants or allowlisted
  identifiers. Search patterns (`LIKE`) are bound parameters too.

### Command and code injection

- `eval`, `new Function`, `child_process.exec` with user input, `os.system`, `subprocess(shell=True)`.
  Use argument arrays; never evaluate user data.

### Rich-text formatters

- Formatters that parse markdown-like input must produce a tree rendered by the framework, not an
  HTML string; links need a scheme allowlist (`https:` only).

## 2. Redirects and URL handling

### ★ Open redirect through `?next=` / `returnTo`

- **Look for:** any redirect target taken from the query string or a form field.
- **Verify:** payloads that naive `startsWith('/') && !startsWith('//')` checks let through:
  `https://evil.example`, `//evil.example`, `/\evil.example`, `/<TAB>/evil.example`,
  `/<CR><LF>/evil.example` (browsers strip tab/CR/LF, leaving `//evil.example`),
  `javascript:alert(1)`. Percent-encoded `%09` in a path is inert (stays on-site); not a finding.
- **Fix:**
  ```ts
  export function safeNextPath(value: string | string[] | undefined | null): string | null {
    const next = Array.isArray(value) ? value[0] : value;
    if (!next || !next.startsWith('/') || next.startsWith('//')) return null;
    for (const char of next) {
      const code = char.charCodeAt(0);
      if (code <= 0x1f || code === 0x7f || char === '\\') return null;
    }
    try {
      const base = 'https://site.invalid';
      if (new URL(next, base).origin !== base) return null;
    } catch {
      return null;
    }
    return next;
  }
  ```
  Apply it at every consumer (sign-in page, onboarding, server actions), not just one.
- **Test:** unit tests for each payload; a Playwright test that signs in (and visits as an
  already-signed-in user) with each hostile `next`, traps requests to the hostile host with
  `page.route`, and asserts the final origin is the app's. Include a positive control
  (`next=/library` is honoured) so the test is not vacuous.

### Missing deep-link return

- The opposite problem: no `next` handling at all forces users to re-navigate. Implement it with
  the validator above, never without.

## 3. Authentication and sign-in codes

### ★ Per-identity limit bypassed through sibling endpoints

- **Look for:** an auth library plugin (email OTP, magic link, password reset) registering more
  endpoints than the app uses. List them from the installed package, e.g.
  `grep -o 'createAuthEndpoint("[^"]*"' node_modules/better-auth/dist/plugins/email-otp/*.mjs`.
  Password-reset and email-change endpoints often send the same email as sign-in.
- **Verify:** `POST` to the sibling endpoint with a victim's email repeatedly; mail is sent past
  the per-email limit.
- **Fix:** disable every endpoint the app does not call (`disabledPaths` in Better Auth), or apply
  the limit to all of them.
- **Test:** call the real handler for each disabled path and expect 404; add a test that reads
  the installed plugin's endpoint list and fails if a library upgrade adds an endpoint that is
  neither used nor disabled.

### ★ Email aliases dodge per-email limits

- `victim+1@gmail.com`, `v.ictim@gmail.com` and `victim@googlemail.com` are one inbox.
- **Fix:** key the limit on a provider-aware canonical mailbox. Only normalise providers with
  documented behaviour: Gmail/Googlemail (drop `+tag` and dots, fold host), Outlook/Hotmail/
  Live/MSN, iCloud/me/mac, Proton (`pm.me`, `protonmail.com` → `proton.me`), Fastmail (drop
  `+tag`, keep dots). **Everything else: lower-case only**: many hosts treat `a+b` as a
  different mailbox, Yahoo uses `-`; merging them would lock real people out. Leave quoted local
  parts alone; don't match look-alike hosts (`gmail.com.evil.org`). Use the canonical form only
  as a rate-limit key, never as account identity.
- **Test:** unit tests per provider including the "unknown domain is not merged" cases.

### Sign-in code / password basics

- Codes: short-lived (≈10 min), attempt-capped (≈5), stored hashed, per-IP and per-identity
  limits. Passwords (if any): strong hash (PBKDF2/bcrypt/argon2), length ≥ 10, common-password
  block, never logged.
- Generic errors on login failure (no "user not found" vs "wrong password": anti-enumeration).
- OAuth: verify ID tokens server-side; account linking only for providers that verify email.
- No authentication logic, password hashes, admin PINs or "unlock gestures" in client code.

### Debug modes and default secrets

- `debug=True`, Werkzeug debugger, `NODE_ENV` checks that enable dev routes in production.
- A secret with a hard-coded fallback value is a hard-coded secret.

## 4. Sessions, cookies and CSRF

- Session cookies: `HttpOnly`, `Secure` (HTTPS), `SameSite=Lax` or stricter; sensible expiry and
  rotation on login.
- State-changing endpoints need CSRF protection: framework-native (Next.js server actions check
  `Origin` vs `Host`), an explicit same-origin check on custom route handlers (`Origin` must equal
  the app origin), or a custom-header requirement for JSON APIs. Check **every** mutating route
  handler; new ones are often added without it.
- Auth library trusted origins: production must trust only the canonical origin; dev aliases
  (localhost, LAN IP) only when not in production.
- Sign-out must clear private caches (service worker page cache, local stores with private data).

## 5. Authorisation

- Every protected page and API re-checks the session **on the server**; every admin/moderator
  action re-checks the role on the server. Client-side role checks are UX only (comment them as
  such).
- Roles must be server-controlled (`input: false`); grant them only via a CLI/admin tool.
- Admin/moderation pages: 404 (not 403) for everyone else, plus `noindex`.
- Object-level checks: loading a resource by id must verify the viewer may see it (private
  duels, recordings, drafts). Test as owner, other user, anonymous.
- Moderation closes require a note and write an audit event in the same transaction.

## 6. Rate limits and abuse controls

- **Storage:** limits stored in memory reset on restart and don't hold across instances; use
  the database or Redis.
- ★ **Count-then-insert races:** `SELECT count(*)` then `INSERT` lets parallel requests overshoot.
  Use one atomic statement:
  ```ts
  INSERT INTO rate_limits (key, count, last_request) VALUES ($key, 1, $now)
  ON CONFLICT (key) DO UPDATE SET
    count = CASE WHEN rate_limits.last_request < $windowStart THEN 1 ELSE rate_limits.count + 1 END,
    last_request = CASE WHEN rate_limits.last_request < $windowStart THEN $now ELSE rate_limits.last_request END
  RETURNING count;  -- allowed if count <= max
  ```
  Test with N concurrent requests: exactly `max` succeed.
- ★ **Global caps are a denial of service against real users.** A form with "30 per hour for
  everyone" lets one attacker close it for everybody. Mitigate with a per-visitor cap well below
  the global one (needs a trusted IP, §7) and a fallback channel in the refusal message (e.g. a
  support email). Report as **Partly mitigated**: many IPs can still fill it.
- **Per-process caps** (e.g. open streams per user in a `Map`) are exact only for a single
  instance; document it.
- Public read endpoints (search, random item) usually belong to platform/edge rate limiting.
- Client-reported values (recording duration, file size) are hints; enforce server-side bounds
  (byte caps).

## 7. Client IP and proxies

- `X-Forwarded-For` is a request header; anywhere the app is reachable without a proxy that
  overwrites it, callers forge it and bypass (or frame others with) per-IP limits.
- Trust only a header the platform guarantees, and only on that platform: e.g. on Vercel
  `x-vercel-forwarded-for` (gated on `VERCEL=1`); on Cloudflare `CF-Connecting-IP`. Elsewhere
  return null and skip per-IP logic. Validate with `net.isIP`.
- Configure the auth library's IP header to the platform-controlled one.
- Store IPs as a keyed hash (HMAC with an app secret), not in clear.

## 8. Secrets and configuration

- **Look for:** `sk-…`, `AKIA…`, `ghp_…`, `xox[bp]-`, `BEGIN … PRIVATE KEY`, `service_role`,
  connection strings with real passwords, tokens in `.mcp.json`/IDE configs. Scan tracked files
  and history (`git log -p -S'<pattern>'`).
- Distinguish public-by-design keys (Supabase anon/publishable key protected by RLS, public R2
  bucket URLs) from real secrets; record the reasoning.
- Secrets only from environment variables, validated at first use; no defaults; `.env*` ignored
  except `.env.example`, which documents every variable.
- Builds should need no secrets.
- ★ **Constant-time comparison** for bearer tokens / cron secrets / webhook signatures:
  hash both sides (SHA-256) and `timingSafeEqual`, so lengths match.
- Cron/maintenance endpoints: 404 when the secret is unset, constant-time check when set.
- Health endpoints: don't reveal internals publicly; restrict to the platform checker if possible.

## 9. Uploads and files

- Sniff the real type from bytes; the declared MIME type must agree; allowlist types.
- Size and duration caps server-side; per-user upload rate limits.
- Serve user files with the sniffed type, `X-Content-Type-Options: nosniff`, and private ones with
  `Cache-Control: private, no-store` through an access-checked route, never a public bucket path.
- Path traversal on static/file routes: `/../server.py`, `/%2e%2e/…` must 404.
- Retention: a purge job for expired private media, and user-initiated "delete all my data".

## 10. Real-time streams, workers and background jobs

- SSE/WebSocket: auth on connect, per-user connection cap, release the slot on every exit path
  (close, error, client abort / `cancel`), heartbeat timeouts.
- Background sweepers and purges must be scheduled; document how.
- Web Workers that load code: see §12 (no unverified CDN imports).

## 11. HTTP headers and CSP

- Baseline: `X-Content-Type-Options: nosniff`, `X-Frame-Options: DENY` (or CSP
  `frame-ancestors 'none'`), `Referrer-Policy: strict-origin-when-cross-origin`, HSTS on HTTPS,
  `Permissions-Policy` limiting camera/microphone/geolocation to what is used.
- **CSP:** absent CSP = no second line of defence against XSS. Frameworks with inline scripts
  (theme script, Next.js runtime) need a nonce-based policy. Ship as
  `Content-Security-Policy-Report-Only` first, collect violations, then enforce. `'unsafe-inline'`
  in `script-src` largely defeats CSP.
- `<meta>` CSP (static hosting) cannot set `frame-ancestors`, `report-uri` or
  `X-Frame-Options`; clickjacking protection there needs a header-capable host or edge rules.
- Check the CSP of the site users actually reach (e.g. the static mirror), not just the server
  that may not serve them.

## 12. Third-party code and supply chain

- ★ **Executable code from a CDN without integrity.** `<script src=cdn>` needs `integrity=` +
  `crossorigin`; ES-module `import 'https://cdn…'` (including inside Web Workers) **cannot** carry
  integrity, so vendor it: add the package as an exact-version dependency (lockfile records its
  hash), copy the needed files into `public/` at dev/build time (git-ignored), import relatively.
  Verify in a real browser that the feature still works and no off-origin request remains.
- Pin exact versions for anything security-relevant; commit the lockfile; CI installs with
  `--frozen-lockfile`.
- Dependency audit (`pnpm audit --prod`, `npm audit`, `pip-audit`) in CI; triage dev-only
  advisories separately from shipped code.
- Large model/data downloads from third-party buckets: consider a hash check; note as residual if
  not done (data parsed in a sandbox is lower risk than code).
- Vendored third-party files (including agent skills) must stay byte-identical to upstream:
  record source, commit, licence and SHA-256 of upstream (LF) bytes; exclude from formatters.

## 13. Service workers and offline caching (PWA)

- Never cache `/api/*`, authenticated pages, range requests or responses with `Set-Cookie`.
- Clear private caches on sign-out.
- Bound cache growth (entry cap / LRU), delete old versioned caches on activate.
- Guard against null headers (`request.headers.get('accept')` may be null).
- Update flow: decide between forced and dismissible updates; stale content is a risk for
  safety-critical content.
- No diagnostic `console.log` shipped to every user.

## 14. Privacy and data lifecycle

- Account deletion: self-service in-app or a documented web request path (app stores accept a
  web link; self-service is better). Database cascades must actually remove dependent data.
- Consent before recording audio/video; versioned consent; withdrawing consent stops processing.
- Privacy policy lists every data collection point, retention, third parties, children's data.
- No real user data (PII) in the repo, fixtures, CI or dev databases. ★ A committed SQLite file
  with users is a PII leak in git history: needs purge + secret rotation (ask first).
- Audit log: append-only, no personal data copied into it (reference the row instead).

## 15. CI/CD and repository

- ★ Workflow `permissions:` block missing → `GITHUB_TOKEN` gets the repository default. Set
  `permissions: contents: read` at the top; grant more per job only where needed (Pages deploy:
  `pages: write`, `id-token: write`).
- `pull_request_target` with checkout of PR code = secret exfiltration risk.
- Secrets never echoed; fork PRs get no secrets.
- Branch protection on main, CODEOWNERS for security-sensitive paths (auth, workflows, CSP,
  dependency manifests, security docs) — see `process.md`.
- Large or sensitive files in history (PDFs, databases, caches like `.graphify/graph.json`): plan
  a history rewrite (with approval).
- Lint rules that ban `console.log`, `eval`, `no-restricted-syntax` for `innerHTML`; SAST
  (Semgrep, Bandit for Python) with a "no Medium+" gate and a documented exception process.

## 16. Static hosting (GitHub Pages, Netlify, S3)

- Publish only the build output or an allowlisted subset; internal docs, tests, scripts, `.env*`,
  backend source and audit reports must not be served (`.pagesignore`, rsync filters, `out/`).
- `noindex` on admin pages; `robots.txt` and sitemap consistent (no orphaned or private pages
  listed).
- Canonical domain decided; absolute paths and `manifest.id`/`scope` match the deploy path
  (project sites live under `/<repo>/`).
- Headers are mostly unavailable: rely on `<meta>` CSP and note what it can't do (§11).

## 17. App-store packaging (PWA/TWA)

- `assetlinks.json` / Apple association files correct and served.
- Manifest: `id`, `scope`, `start_url` consistent with the deployment path; maskable icons.
- No trademark claims ("official") the app can't make; medical/financial disclaimers.
- Account deletion reachable (store requirement); verify the packaged build points at a
  backend where deletion actually works.
- Accessibility items reviewers check: zoom not disabled (`user-scalable=no`), contrast, touch
  targets ≥ 48dp, Escape closes overlays, focus trapping.
