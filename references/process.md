# Secure SDLC hygiene

Process controls that keep fixed bugs fixed. Recommend them; configure repository settings only
with the user's approval (they are account settings).

## Branches and review

- `main` protected: PRs only, required status checks, at least one review, stale reviews
  dismissed on push, no force pushes or deletions.
- Security work on `security/<topic>` branches; one PR per audit phase; never merge on the
  user's behalf.
- `.github/CODEOWNERS` requiring a security reviewer for: auth and session code, middleware/route
  guards, CSP/header config, upload handling, `.github/`, dependency manifests and lockfiles,
  `.gitignore`, security docs.

Reviewer checklist for any PR:

- [ ] CI green; no check disabled or skipped.
- [ ] No secrets, PII or credentials in code, tests, fixtures, comments or commit messages.
- [ ] No security control weakened (limits, auth checks, CSRF/origin checks, headers).
- [ ] New input paths validated server-side; new output paths encoded.
- [ ] New routes have auth and role guards; new security events are audit-logged.
- [ ] Tests cover negative and boundary cases.

## CI least privilege

```yaml
permissions:
  contents: read # top level; widen per job only where needed
```

Avoid `pull_request_target` with PR code; pin third-party actions (ideally by SHA); keep
secrets out of fork PR runs.

## Secrets

- Environment variables only; validated lazily so builds need none.
- `.gitignore`: `.env`, `.env.*` (except `.env.example`), `*.db`, `instance/`, `*.pem`, `*.key`,
  local agent/IDE configs that may contain tokens (`.mcp.json`).
- CI uses throwaway values for ephemeral test databases, clearly labelled.
- Rotation after any exposure; exposure in git history needs a purge (below).

## Sensitive data in git history (ask first: irreversible)

```bash
# Inform collaborators; everyone re-clones afterwards.
git filter-repo --invert-paths --path <file> --force
git push origin --force --all && git push origin --force --tags
# Rotate every secret that file or its era of config could have exposed.
```

Record completion in the risk register.

## Environment separation

| Rule                    |      Dev       |  CI  |                Prod                 |
| ----------------------- | :------------: | :--: | :---------------------------------: |
| Real user data          |       no       |  no  |                 yes                 |
| Production service keys |       no       |  no  | only in the platform's secret store |
| External exposure       | localhost only | none |                HTTPS                |

Dev servers bind to `127.0.0.1` unless LAN testing is intended (then a named firewall rule).
E2E tests use a separate database that global setup wipes; never point tests at production.

## Dependencies

- Exact pins for security-relevant packages; lockfile committed; `--frozen-lockfile` in CI.
- Audit in CI; Dependabot/Renovate weekly; patch per the SLA in `reporting.md`.
- When adding a dependency, check its install scripts and transitive packages; note them in the
  PR.

## Third-party code you vendor (including agent skills)

- Install only what is needed (one skill, not a whole marketplace), project-locally.
- Read every file before installing; check licence and dependencies (scripts, hooks, network).
- Pin: record source URL, path, commit, version, licence and SHA-256 of the upstream bytes in an
  `UPSTREAM.md` beside it, with a verify command that ignores CRLF conversion:
  ```bash
  grep -E '^[0-9a-f]{64}  ' UPSTREAM.md | while read -r h f; do
    [ "$(tr -d '\r' < "$f" | sha256sum | cut -c1-64)" = "$h" ] && echo "OK $f" || echo "CHANGED $f"
  done
  ```
- Exclude vendored directories from formatters (`.prettierignore`) so CI format checks don't
  demand edits that would break the pin.

## Release checklist

- [ ] All gates green (format, lint, typecheck, tests, build, E2E).
- [ ] Production env vars set; debug off; secrets present; trusted origins correct.
- [ ] Migrations reviewed and tested on a copy.
- [ ] Rollback plan (platform rollback + DB backup).
- [ ] Post-deploy: health check 200, error logs watched for 15 minutes.
- [ ] Scheduled jobs (purges, sweepers) configured on the host.

## Documentation that must track security changes

README env tables, `.env.example`, architecture security section, known limitations, the audit
file, and the PR description. After each change, grep docs for the names you touched.
