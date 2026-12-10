# vibe-audit report: examples/vulnerable-app

## Step 1: What I found

- **Stack:** Next.js 15.1.0 App Router (`package.json:4`), TypeScript.
- **Trusted side:** yes. Four route handlers under `app/api/`.
- **Data:** Supabase Postgres, table `profiles` (`supabase/migrations/0001_init.sql:1`).
- **Identity:** not present. No auth provider and no session checks. "Admin" is a
  `localStorage` flag (`app/admin/page.tsx:9`).
- **Deploy / env:** deploy not present. Env names in `.env.example`: three use the
  `NEXT_PUBLIC_` prefix, which Next.js inlines into the browser bundle. There is no `.gitignore`,
  so `.env` is not ignored.

## Step 2–3: Report

| # | Item | Status | Evidence | What goes wrong if left | Fix in this stack |
| - | ---- | ------ | -------- | ----------------------- | ----------------- |
| 1 | Secrets | APPLIES | `lib/ai.ts:6` `NEXT_PUBLIC_OPENAI_API_KEY`, `dangerouslyAllowBrowser` | The OpenAI key ships in the JS bundle; anyone can spend on your account | Rename to `OPENAI_API_KEY`, call OpenAI only from a route handler, rotate the key |
| 1b | Env files | MISSING | no `.gitignore` | A real `.env` gets committed on the first `git add .` | Add `.gitignore` with `.env*` and `!.env.example` |
| 2 | Client price | APPLIES | `app/api/checkout/route.ts:6,9` `total` → `unit_amount` | Buyer pays any amount, e.g. 1 cent | Look up prices server-side from item ids |
| 2b | Mass assignment | APPLIES | `app/api/users/[id]/route.ts:5` `update({ ...body })` | `{"role":"admin","credits":99999}` is accepted | Allowlist editable fields |
| 3 | Unauthenticated admin API | APPLIES | `app/api/admin/users/route.ts:3-5` `// TODO: add auth`, `select('*')` | Anyone downloads every profile | Add auth and check the role on the server in the handler |
| 3b | Client-only guard | APPLIES | `app/admin/page.tsx:9` `localStorage` `isAdmin` | Set one flag in DevTools and you are "admin" | Server-side session + role check |
| 3c | IDOR | APPLIES | `app/api/users/[id]/route.ts:3-5` id from path, no session | Edit anyone's profile by changing the id | Derive the user from the session |
| 4 | Data layer | APPLIES | `0001_init.sql:9` `using (true) with check (true)` + anon key in bundle `lib/supabase.ts:5` | Browser console can read and rewrite the whole `profiles` table; app checks are irrelevant | Policies scoped to `auth.uid() = id`; role/credits writable only by service code |
| 5 | Repetition | APPLIES | `app/api/otp/route.ts:8` unauthenticated email send, no limit | Thousands of emails an hour on your Resend bill and domain reputation | Per-email and per-IP limit in a shared store, 429 when exceeded |
| 5b | OTP leak | APPLIES | `app/api/otp/route.ts:9` returns `code`; `:7` `Math.random` | Anyone can sign in as anyone; codes are guessable | Never return the code; use `crypto.randomInt`; hash and expire it |
| S | Payment confirmation | MISSING | `app/api/checkout/route.ts:10` `?paid=true`, no webhook | Visiting the success URL marks orders paid | Grant on a verified Stripe webhook (`constructEvent`) |

### Exploitable now

1, 2, 2b, 3, 3b, 3c, 4, 5, 5b, S

### Weak

1b (no `.gitignore` yet)

### Fine

- `STRIPE_SECRET_KEY` and `RESEND_API_KEY` are read only in route handlers
  (`checkout/route.ts:3`, `otp/route.ts:3`).
- The Supabase anon key is public by design, but only once item 4 is fixed.
