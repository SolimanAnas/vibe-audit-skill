# vibe-audit

**The security audit for apps built with AI.**

AI assistants write working apps in an afternoon and ship the same holes every time: API keys in
the browser bundle, prices taken from the client, admin pages "protected" by a hidden button,
databases with their rules switched off, and sign-up endpoints anyone can hit a million times.

`vibe-audit` is an agent skill (Claude Code, Codex, OpenCode, Qwen Code, Grok and any agent that
reads `SKILL.md`) that audits **your repository's actual files**, never generic best practice,
and reports every gap with `file:line` evidence before touching any code.

![vibe-audit report on the deliberately vulnerable demo app](docs/report.png)

<sub>A real run on [`examples/vulnerable-app`](examples/vulnerable-app), a deliberately insecure
Next.js + Supabase app. Full report: [`AUDIT.md`](examples/vulnerable-app/AUDIT.md).</sub>

## What it checks

**The five gaps** that most often ship in AI-built web apps:

1. **Secrets**: which credentials end up in what the browser downloads, decided from your build's
   own env rules.
2. **Values the client sends**: prices, roles, ids, plans taken as sent instead of re-checked.
3. **Who may make the request**: every entry point, where identity is verified, and routes that
   take a user id from the request.
4. **What the data layer enforces**: RLS / security rules on or off, "allow anyone" policies,
   direct browser access to the store.
5. **What stops repetition**: unauthenticated and costly endpoints (mail, SMS, LLMs, media) and
   their limits.

**The vibe-coding sweep:** public env prefixes (`NEXT_PUBLIC_`, `VITE_`…), open Supabase RLS
and Firebase rules, unauthenticated server actions and webhooks, IDOR and mass assignment,
payment webhooks without signatures, LLM cost and prompt-injection holes, model output rendered
as HTML, code that fails open, hand-rolled crypto (`Math.random` tokens, `jwt.decode`), SSRF,
open redirects, hallucinated packages (slopsquatting), and leftover debug routes and seed
admins.

**Deep checklists** for redirects, sign-in codes, rate-limit races, trusted client IPs, headers
and CSP, uploads, service workers and CI, built from real audits with real findings.

## How it works

![Review workflow: scope the review, record findings with evidence, and approve fixes individually](docs/review-workflow.png)

1. **What I found**: language, framework, trusted side, data store, identity, deployment.
   Missing things are written "not present", not guessed.
2. **Verdicts**: each item is `APPLIES` (with `file:line`), `MISSING`, `N/A` or
   `CANNOT VERIFY`.
3. **Report**: one table, then **exploitable now / weak / fine**. No code changes.
4. **Fix after you approve**: one item at a time, smallest change first, in your project's
   own patterns, each with a regression test that is shown failing without the fix.

## Install

Clone into your agent's skills folder:

```bash
# Claude Code (all projects)
git clone https://github.com/SolimanAnas/vibe-audit-skill ~/.claude/skills/vibe-audit

# Codex
git clone https://github.com/SolimanAnas/vibe-audit-skill ~/.codex/skills/vibe-audit

# OpenCode
git clone https://github.com/SolimanAnas/vibe-audit-skill ~/.config/opencode/skills/vibe-audit

# Shared agents folder (Qwen Code, Grok and others that read ~/.agents/skills)
git clone https://github.com/SolimanAnas/vibe-audit-skill ~/.agents/skills/vibe-audit
```

Or per project: clone into `.claude/skills/vibe-audit` inside the repository.

## Use

Ask your agent:

> Run vibe-audit on this repo.

or, for the quick lead list without the agent:

```bash
bash ~/.claude/skills/vibe-audit/scripts/vibe-scan.sh /path/to/repo
```

Try it on the bundled demo first: `bash scripts/vibe-scan.sh examples/vulnerable-app`.

The scan is read-only and greps tracked files only. Its hits are leads; the skill turns them into
verified findings.

## Files

| File | Purpose |
| ---- | ------- |
| `SKILL.md` | The audit procedure and rules |
| `references/vibe-pitfalls.md` | What AI-built apps get wrong, how to spot it, the fix |
| `references/checklist.md` | Deep checks with verify / fix / test patterns |
| `references/testing.md` | Regression tests that prove fixes |
| `references/reporting.md` | Status vocabulary, severity, report formats |
| `references/process.md` | CI, branch, secrets and supply-chain hygiene |
| `scripts/vibe-scan.sh` | Read-only first pass |

## Principles

- Evidence from your files or it isn't a finding.
- No new libraries or services just to make a check possible.
- No code changes until you approve; every fix proven by a test that failed first.
- A mitigation is never reported as a fix.

## License

MIT
