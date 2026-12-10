# Security testing

## Contents

1. The rule: tests must fail without the fix
2. Unit tests for pure security logic
3. Integration tests against the real handler and database
4. End-to-end tests in a browser
5. Mutation checks
6. Full verification gate
7. Manual security test plan
8. Pitfalls seen in practice

## 1. The rule

A security regression test is only evidence if it has been seen failing. For every fix:

1. Write the test against the fixed code; it passes.
2. Temporarily restore the vulnerable code (copy the file aside, apply the old logic, or comment
   out the guard). Run the test; it must fail, ideally on the exact case the bug was about.
3. Restore the fix byte-for-byte (`cmp` the backup) and run again.
4. Record the result in the report ("fails 7 of 9 without the fix").

When writing the vulnerable variant, use a file editor rather than shell heredocs or `sed` if the
code contains backslashes: shells silently collapse `\\` and turn a valid mutation into a syntax
error, which "fails" for the wrong reason.

## 2. Unit tests

Extract the logic into a small pure module (`safe-next.ts`, `secret-compare.ts`,
`canonical-mailbox.ts`, `client-ip.ts`) and test it directly:

- Every attack payload as its own assertion.
- Positive controls (the legitimate input still works).
- Edge cases: empty, arrays, malformed, Unicode, look-alike hosts, quoted local parts.
- Environment-dependent helpers take the environment as a parameter
  (`trustedClientIp(headers, env)`) so tests don't mutate `process.env`.

## 3. Integration tests against the real handler

Middleware and hooks are where bugs hide; test them through the framework, not by calling your
helper.

- Build the real app/auth instance and call its handler with `new Request(...)` including the
  `Origin` header the CSRF/origin check expects.
- Use a real database: create a dedicated database per test file (`<test_db>_<suffix>`), drop
  everything, run migrations; tests can run in parallel with other files.
- Mock only side effects you must not perform (sending mail): `vi.mock('./email', ...)` while the
  hook and handler stay real. Assert the mock was **not** called for rejected requests.
- Set limits explicitly in the test env so defaults don't make tests flaky, and raise unrelated
  limits (per-IP) out of the way.
- Cases for a rate limit: exactly `max` accepted then rejected (with the error code); input
  normalisation (case, aliases); **concurrency** (fire N requests with `Promise.all`; exactly
  `max` succeed); independent keys stay independent; window expiry (age the stored row in the DB:
  still closed just before the window, open just after, and the new window fills up again).
- Clear the limiter rows in `beforeEach`; use unique identities per test.

## 4. End-to-end tests

Use Playwright when the vulnerability is in what the browser does:

- **Open redirect:** `page.route(url => url.hostname === EVIL, route => { hits.push(...); return route.abort(); })`,
  run the flow, assert final `origin` equals the app origin and `hits` is empty. Cover both the
  sign-in flow and the already-signed-in redirect.
- **XSS:** `page.on('dialog', ...)` must never fire; the payload appears as text
  (`getByText('<img src=x')`); no injected element exists.
- **CSP:** listen for `securitypolicyviolation` events or console errors; confirm inline payloads
  are blocked.
- **Supply chain:** record all requests (`page.on('request')`) and assert no off-origin script
  loads except allowlisted ones.
- Respect project helpers (sign-in via Mailpit, unique emails) and run on every configured
  project (phone and desktop).

## 5. Mutation checks

Besides reverting the fix, break each component the test claims to cover and confirm a failure:

| Mutation                      | Expected                        |
| ----------------------------- | ------------------------------- |
| limiter always allows         | every limit test fails          |
| window never resets           | the window-expiry test fails    |
| key not normalised            | case/alias tests fail           |
| validator from before the fix | the specific payload test fails |

## 6. Full verification gate

Run what CI runs, in order, and report each result:

```bash
<format check> && <lint> && <typecheck>
<unit + integration tests>
<production build>          # build into a separate dist dir if a dev server is running
<e2e tests>                 # all browser projects
```

- On Windows checkouts with `core.autocrlf`, formatters may flag every file for CRLF; check
  with `--end-of-line auto` or rely on CI (LF) and say so.
- Lint/format errors in the user's untracked scratch files are not part of the change; say so
  instead of "fixing" them.
- If a run is killed (memory, timeout), report exactly which steps completed; do not claim the
  rest passed.
- Check real CI after pushing (`gh pr checks <n>`, `gh run view <id> --log-failed`) and compare
  with `main`: a failure already present on `main` is pre-existing, but still report it.

## 7. Manual security test plan

| Test                   | Method                                                | Pass criteria                     |
| ---------------------- | ----------------------------------------------------- | --------------------------------- |
| SQL injection          | payloads in every parameter; SQLMap on a test env     | no error leakage, no data change  |
| XSS (reflected/stored) | payloads in every input and URL parameter             | rendered as text; CSP blocks      |
| Open redirect          | hostile `next` values (§2 of checklist)               | stays on origin                   |
| CSRF                   | cross-origin form/JSON POST to each mutating route    | rejected                          |
| Access control         | each protected route as anon, user, other user, admin | 401/404, 403/404, 200 as designed |
| Session security       | cookie flags; session after logout; fixation          | flags set; old session invalid    |
| Brute force            | exceed each auth limit                                | 429 after threshold; no mail sent |
| Parameter tampering    | out-of-range, wrong types, extra fields (e.g. `role`) | rejected or ignored               |
| Path traversal         | `/../`, `%2e%2e`, encoded backslashes                 | 404                               |
| HTTP TRACE             | `curl -X TRACE`                                       | 405                               |
| Secrets in bundles     | grep built JS for keys/URLs                           | none                              |
| Headers                | `curl -I` on HTML, API, assets                        | baseline headers present          |

Track findings as `SST-001…` with severity, location, reproduction, status, fixing commit.

## 8. Pitfalls seen in practice

- Accidentally overwriting an existing test file when creating "new" tests: check `ls` first;
  append to existing files.
- A cached singleton (auth instance on `globalThis`) in a running dev server hides config
  changes; test against a fresh instance instead of curling the dev server.
- Next.js dev servers list `public/` files at startup; new public files 404 until restart.
  Verify static assets with a tiny separate static server instead of restarting the user's.
- `next build` into the same `.next` as a running `next dev` corrupts the dev server; use a
  separate dist dir.
- E2E tests that `.check()` a visually hidden (`sr-only`) radio inside an animated card can hang
  on "stable"; click the label instead.
