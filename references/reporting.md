# Reporting

## Status vocabulary (use exactly these)

| Status                           | Meaning                                                                             |
| -------------------------------- | ----------------------------------------------------------------------------------- |
| **Fixed**                        | Code changed, regression test added and seen failing without the fix.               |
| **Partly mitigated (not fixed)** | Harder to exploit, still possible; state exactly what remains.                      |
| **Open**                         | Confirmed, not changed; say why (needs a decision, an account, a download, a host). |
| **Accepted**                     | Owner accepted the residual risk; record who, why and a review date.                |
| **Fine**                         | Checked; no issue; one line of evidence.                                            |

Never write "all fixed" if any item is partial. Never call a test "regression-proof" unless it
was seen failing.

## Severity

Score = likelihood (1–3) × impact (1–3). 7–9 High, 4–6 Medium, 1–3 Low. Critical is reserved
for unauthenticated remote compromise of data or accounts.

Exploitability wording: EASY (one request, no account), MEDIUM (needs an account or timing),
HARD (needs network position or many attempts, e.g. timing attacks over the internet).

## Audit document structure (`docs/security-audit.md`)

1. **Scope and method:** what was audited, commit/range, tools, what ran locally.
2. **Findings table:** area · result · evidence (`file:line`).
3. **Changes made:** each fix with its test file and what the test proves.
4. **Configuration added:** new env vars with defaults (and update `.env.example` / README).
5. **Still open:** each item with why it is open and the recommended fix.
6. **Re-running the checks:** the exact commands.

Append later passes as "Phase 2", "Phase 3" sections; don't rewrite history. When a later pass
corrects an earlier claim, say so explicitly.

## Differential review report (for a PR or range)

- Executive summary: severity counts, overall risk before/after, recommendation.
- What changed: range, files rated HIGH risk, strategy (read in full vs sampled).
- Findings: per finding, the file, the attack (concrete request), exploitability, impact, fix,
  tests, and residual.
- Test coverage of the changed code, including what is still untested.
- Blast radius: callers of changed functions, endpoints removed.
- Methodology and limits: what was not verified (hosting, concurrency, other ranges).

Be precise about how much was read: "every diff hunk read" is not "files read in full".

## Risk register entry

| ID  | Threat |  L  |  I  | Raw | Controls | Residual |
| --- | ------ | :-: | :-: | :-: | -------- | :------: |

Review annually and after architectural changes.

## Patch SLA (dependencies and findings)

| Severity            | Maximum time to fix and deploy |
| ------------------- | ------------------------------ |
| Critical (CVSS ≥ 9) | 24 hours                       |
| High (7.0–8.9)      | 5 business days                |
| Medium (4.0–6.9)    | next sprint (≤ 2 weeks)        |
| Low                 | next planned release           |

## Final message to the user

- What was fixed (with test evidence), what is partly mitigated, what is open.
- Real CI status (link or check names), pre-existing failures called out as such.
- What was not run and why.
- Decisions needed from the user (one question, with the cost of each option).
