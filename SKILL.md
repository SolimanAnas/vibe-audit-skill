---
name: vibe-audit
description: The ultimate security audit for AI-built ("vibe-coded") web apps. Runs the five-gap audit (secrets, client-sent values, who may make the request, data-layer rules, repetition limits) strictly from the repository's own files, then sweeps for the other mistakes AI assistants commonly ship (public env prefixes, open RLS/Firebase rules, unauthenticated server actions and webhooks, IDOR, mass assignment, LLM cost and prompt-injection holes, fail-open checks, hallucinated packages). Use when asked to audit, security-check, harden or review an app built with AI help, before launch, or when the user says "vibe audit".
---

# vibe-audit

AI assistants build working apps fast and ship the same security gaps again and again: keys in
the browser bundle, prices taken from the client, routes protected only by a hidden button,
databases with rules switched off, and endpoints anyone can call a million times. This skill finds
them **from the files in this repository**, proves them, and fixes them one at a time.

## Ground rules

- Work only from files that exist here. Never answer from general best practice; never assume a
  framework default without finding where this project sets or inherits it.
- Never add a library or a service just to make a check possible.
- Every verdict cites `file:line`. If the code cannot settle it, write **CANNOT VERIFY** and say
  exactly what you need to see (a dashboard setting, a deployed config, a policy in another repo).
- **Change no code during the audit.** Fixes start only after the user approves (Step 4).
- Never send source code to external services; never run destructive or outward-facing actions
  (history rewrites, key rotation, deploys, merges) without explicit approval.

## The audit

### Step 1: What this project actually is

Before checking anything, print a short **What I found** list. Write "not present" for anything
missing. Do not guess.

- Language, framework and version (from the manifest/lockfile, not memory).
- Whether ANY code runs on a trusted side (API routes, server actions, edge or serverless
  functions, a separate backend) or everything ships to the browser.
- Where data lives, if anywhere (hosted DB, backend-as-a-service, ORM, files, browser storage,
  nothing yet).
- How a user is identified, if at all (auth provider, hand-rolled sessions, API keys, none).
- How it deploys and where env vars come from (platform, `.env*`, CI secrets), and which env
  names this build exposes to the browser.

`scripts/vibe-scan.sh <repo>` gives fast leads for this step and the next; treat hits as leads.

### Step 2: The five gaps

Judge each item against Step 1. Answer each with exactly one of:

- **APPLIES**: exists here. Give the verdict and cite `file:line`.
- **MISSING**: should exist for a project like this and does not. Say what to add.
- **N/A**: no such surface here. One line saying why.
- **CANNOT VERIFY**: the code cannot settle it; say what you need.

**1. SECRETS.** Find every credential in the repo (API keys, tokens, passwords, connection
strings, private keys) in code, config, or committed env files. For each, answer the only question
that matters: **does it end up in what the browser downloads?** Decide that from this project's
own build and env rules (which names are public here, what gets inlined at build), not from
convention. List every secret that reaches the client, what it can do if taken, and the
replacement in this stack. Check whether any secret is committed to version control including
history, and whether env files are ignored. If nothing here runs on a trusted side, say so
plainly: every key this project holds is public.

**2. VALUES THE CLIENT SENDS.** Find every value that arrives from the browser and then decides
something: prices, totals, quantities, roles, plan or tier, discount codes, ids that pick which
record to read or write, anything like `isAdmin`. For each, say whether the trusted side
re-derives or re-checks it, or takes it as sent. Anything running in the browser is UX, not
enforcement: a disabled button, a form validator, a client-side schema. List every value
currently trusted as sent. If there is no trusted side, name the values that are therefore
forgeable.

**3. WHO MAY MAKE THE REQUEST.** For every entry point that reads or writes data, say whether it
requires a verified identity and where that check runs. Flag any that returns or changes user
data with no check, or that relies on the interface hiding it (a redirect inside a page, a hidden
menu item). Say whether one choke point covers every route or the check is repeated per handler,
and list any route not covered. Check whether any endpoint takes a user id from the request to
decide whose data to return, instead of deriving it from the session.

**4. WHAT THE DATA LAYER ENFORCES.** Decide whether the data store enforces its own access rules,
or all safety depends on application code. If it supports per-row or per-document rules, say
whether they are on and whether any is effectively "allow anyone". If it does not, say so and
confirm every query is scoped to the authenticated identity. Then check whether the browser can
reach the store directly with a key that ships in the bundle: if it can, application-side
filtering is irrelevant and those rules are the only control.

**5. WHAT STOPS REPETITION.** List every entry point reachable without logging in, and every one
that costs money or time per call (a paid API, mail or SMS, generated media, a model, heavy
compute). For each, say whether any limit exists per IP, per user or per key, where it is
enforced, and what happens when it is exceeded. Include login, signup, password reset, one-time
codes. If nothing is limited, say what someone could run up in an hour and where the limit
belongs in this stack.

### Step 2b: The vibe-coding sweep

Then walk `references/vibe-pitfalls.md`: the other mistakes AI assistants commonly ship (public
env prefixes, open RLS and Firebase rules, unauthenticated server actions and webhooks, mass
assignment, LLM cost and prompt-injection holes, fail-open `catch` blocks, auth that is
documented but never wired in, hallucinated packages, and more). Use the same four verdicts and
the same evidence rule. Skip sections whose surface is N/A in Step 1, in one line each.

For depth on any category (redirects, sign-in codes, rate-limit races, trusted client IPs,
headers and CSP, uploads, service workers, CI), use `references/checklist.md`.

### Step 3: Report

One table:

| Item | Status | Evidence (`file:line`) | What goes wrong if left | Fix in this stack |
| ---- | ------ | ---------------------- | ----------------------- | ----------------- |

Then order everything as **Exploitable now** / **Weak** / **Fine**. For each exploitable item,
give the concrete request or steps an attacker would use. Change no code in this pass. Save the
report to the project's docs (e.g. `docs/security-audit.md`, appending if it exists) only if the
user asks for a file.

### Step 4: Fix (after the user approves)

- One item at a time, smallest change first, using patterns already in this project.
- If a new dependency is truly needed, say what and why **before** adding it.
- Each fix gets a regression test that **fails without the fix and passes with it**; run it
  against the broken code once to prove it (`references/testing.md`).
- After each fix run the project's own checks (format, lint, typecheck, tests, build) and report
  exactly what ran. Never call a mitigation a fix: use Fixed / Partly mitigated / Open /
  Accepted / Fine (`references/reporting.md`).
- Update docs the fix makes stale (README env tables, `.env.example`, security notes).

## Reference files

- `references/vibe-pitfalls.md`: the vibe-coding sweep: what AI-built apps get wrong, how to
  spot each in the code, and the fix.
- `references/checklist.md`: deep, category-by-category checks with verify/fix/test patterns.
- `references/testing.md`: regression tests that prove fixes (unit, DB-backed integration,
  Playwright, mutation checks) and a manual test plan.
- `references/reporting.md`: status vocabulary, severity, report and risk-register formats.
- `references/process.md`: repository and CI hygiene: CI least privilege, branch protection,
  secrets, history purges, pinning third-party code.
- `scripts/vibe-scan.sh`: read-only grep pass over tracked files; every hit is a lead to verify.
