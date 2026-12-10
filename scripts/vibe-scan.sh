#!/usr/bin/env bash
# vibe-scan: read-only grep pass over a git repository's tracked files.
# Every hit is a LEAD to verify against the code, never a finding on its own.
# Usage: bash vibe-scan.sh [repo-dir]
set -u
cd "${1:-.}" || exit 1
git rev-parse --is-inside-work-tree >/dev/null 2>&1 || { echo "Not a git repository"; exit 1; }

SRC_RE='\.(ts|tsx|js|jsx|mjs|cjs|vue|svelte|astro|html|py|rb|php|go|rs|java|kt|swift|dart|sql|rules|toml|ya?ml|json)$'
EXCLUDE_RE='(^|/)(node_modules|vendor|dist|build|out|\.next|\.nuxt|coverage|\.claude/skills)/|\.min\.(js|mjs)$|(pnpm-lock|package-lock|yarn\.lock|composer\.lock|Cargo\.lock|poetry\.lock)'

files() { git ls-files | grep -E "$SRC_RE" | grep -vE "$EXCLUDE_RE"; }
section() { printf '\n== %s\n' "$1"; }
scan() { # $1 = label, $2 = extended regex
  section "$1"
  files | tr '\n' '\0' | xargs -0 grep -nIE "$2" 2>/dev/null | grep -vE '\.(test|spec)\.' | head -40
}

echo "vibe-scan: leads only. Verify each against the code (see SKILL.md)."

section "Stack fingerprints (for Step 1)"
git ls-files | grep -E '(^|/)(package\.json|pnpm-workspace\.yaml|requirements\.txt|pyproject\.toml|Gemfile|go\.mod|Cargo\.toml|composer\.json|pubspec\.yaml|next\.config\.[a-z]+|vite\.config\.[a-z]+|nuxt\.config\.[a-z]+|svelte\.config\.[a-z]+|astro\.config\.[a-z]+|vercel\.json|netlify\.toml|wrangler\.toml|fly\.toml|render\.yaml|Dockerfile|firebase\.json|supabase/config\.toml|\.env\.example)$' | head -40

# --- Gap 1: secrets ---
scan "Gap 1: secret-looking values under PUBLIC env prefixes (shipped to the browser)" \
  '(NEXT_PUBLIC|VITE|REACT_APP|EXPO_PUBLIC|NUXT_PUBLIC|GATSBY|PUBLIC)_[A-Z0-9_]*(SECRET|PRIVATE|SERVICE|PASSWORD|TOKEN|API_KEY|_KEY)\b'
scan "Gap 1: secret-shaped literals" \
  'sk-(proj-|ant-)?[A-Za-z0-9_-]{20,}|sk_live_[A-Za-z0-9]{10,}|rk_live_|AKIA[0-9A-Z]{16}|AIza[0-9A-Za-z_-]{35}|ghp_[A-Za-z0-9]{30,}|github_pat_|xox[bp]-[A-Za-z0-9-]+|BEGIN [A-Z ]*PRIVATE KEY|service_role|SUPABASE_SERVICE|eyJhbGciOi[A-Za-z0-9_-]{20,}'
scan "Gap 1: connection strings with credentials" \
  '(postgres(ql)?|mysql|mongodb(\+srv)?|redis|amqp)://[^:/ "'"'"']+:[^@ "'"'"']+@'
section "Gap 1: env files tracked by git (should be none except examples)"
git ls-files | grep -E '(^|/)\.env' | grep -vE '\.env\.(example|sample|template)$'
section "Gap 1: is .env ignored?"
git check-ignore -q .env && echo ".env is ignored" || echo ".env is NOT ignored"

# --- Gap 2: client-sent values ---
scan "Gap 2: decision-making fields read from the request" \
  '(body|params|query|input|data|args|formData\.get\()[^\n]{0,20}\b(price|amount|total|quantity|qty|discount|coupon|role|isAdmin|is_admin|plan|tier|credits|balance|userId|user_id|ownerId|owner_id|status)\b|\{[^}]*\b(price|amount|total|quantity|qty|discount|coupon|role|isAdmin|plan|tier|credits|userId|ownerId)\b[^}]*\}\s*=\s*(await\s+)?(req|request)\.(json\(\)|body)'
scan "Gap 2: mass assignment (request object spread into writes)" \
  '(update|create|insert|upsert|set|values)\(\s*\{?\s*\.\.\.(req\.body|body|input|data|params)|Object\.assign\([a-zA-Z]+,\s*(req\.body|body|input)'

# --- Gap 3: who may make the request ---
section "Gap 3: entry points (compare with where auth is checked)"
git ls-files | grep -vE "$EXCLUDE_RE" | grep -E '(^|/)(app|src/app)/.*/route\.(ts|js)$|(^|/)pages/api/|(^|/)api/.*\.(ts|js|py)$|(^|/)functions/|(^|/)supabase/functions/|(^|/)routes?/' | head -60
scan "Gap 3: server actions (each is a public endpoint)" "^\s*['\"]use server['\"]"
scan "Gap 3: client-only guards (UX, not enforcement)" \
  "router\.(push|replace)\(['\"]/(login|sign-?in)|if \(!(user|session)\) return null|isAdmin \?|role === ['\"]admin['\"]"
scan "Gap 3: TODO / disabled auth" \
  '(TODO|FIXME|XXX)[^\n]{0,40}(auth|permission|login|secure|rate)|SKIP_AUTH|DISABLE_AUTH|bypassAuth|noAuth'
scan "Gap 3: unverified tokens" 'jwt\.decode\(|algorithms?:\s*\[?["'"'"']none|verify\s*:\s*false|ignoreExpiration'

# --- Gap 4: data layer ---
scan "Gap 4: rules that allow anyone" \
  'using\s*\(\s*true\s*\)|with check\s*\(\s*true\s*\)|disable row level security|allow read, write: if true|allow (read|write): if true|"\.(read|write)":\s*true|verify_jwt\s*=\s*false|role:all|security definer'
section "Gap 4: RLS enabled statements found"
files | tr '\n' '\0' | xargs -0 grep -nIiE 'enable row level security' 2>/dev/null | wc -l

# --- Gap 5: repetition and cost ---
scan "Gap 5: paid or slow calls (need limits)" \
  'openai|anthropic|generativeai|@google/genai|replicate|elevenlabs|stability|resend|sendgrid|nodemailer|twilio|postmark|mailgun|stripe\.|chat\.completions|messages\.create|images\.generate'
scan "Gap 5: rate limiting present" 'rateLimit|rate_limit|ratelimit|Ratelimit|limiter|429|Too Many Requests|slowDown|throttle'

# --- vibe sweep ---
scan "Sweep: HTML injection sinks" \
  'innerHTML|outerHTML|insertAdjacentHTML|document\.write|dangerouslySetInnerHTML|v-html|\{@html|\|\s*safe\b'
scan "Sweep: code and command execution" \
  '\beval\(|new Function\(|child_process|execSync\(|(^|[^.A-Za-z_])exec\(|os\.system\(|shell=True|\$queryRawUnsafe|\$executeRawUnsafe'
scan "Sweep: raw SQL (only constants may reach these)" \
  'sql\.raw\(|\.unsafe\(|\.query\(`[^`]*\$\{|\.execute\(f"|execute\("[^"]*"\s*%'
scan "Sweep: weak randomness for secrets" 'Math\.random\(\)[^\n]{0,60}(token|code|id|secret|key|otp|invite|reset)|(token|code|secret|otp)[^\n]{0,40}Math\.random'
scan "Sweep: webhook handlers (check signature verification)" 'webhook|constructEvent|x-hub-signature|svix'
scan "Sweep: URL fetching (SSRF candidates)" 'fetch\((req|body|params|input|url|query)|axios\.get\((req|body|url)|hostname:\s*["'"'"']\*\*'
scan "Sweep: open redirects" \
  'redirect\([^)]*(next|returnTo|redirect|callbackUrl)|[?&](next|returnTo|redirect_uri|callbackUrl)='
scan "Sweep: CORS and headers" \
  "Access-Control-Allow-Origin['\"]?:\s*['\"]\*|origin:\s*['\"]\*['\"]|origin:\s*true|credentials:\s*true|Content-Security-Policy|X-Frame-Options"
scan "Sweep: tokens in browser storage" 'localStorage\.setItem\([^)]*(token|jwt|session|auth)'
scan "Sweep: code from CDNs without integrity" \
  '(src|href|import)[^\n]*https://(cdn\.|unpkg\.com|cdnjs\.|ajax\.googleapis|code\.jquery|esm\.sh|jspm|cdn\.jsdelivr)'
scan "Sweep: debug and leftovers" \
  'debug\s*=\s*True|app\.run\(.*debug|/api/(test|debug|seed|reset)|password123|admin@example\.com|changeme|error\.(message|stack)[^\n]{0,30}(json|send|res\.)'
section "Sweep: console logging in app code (scripts and tests excluded)"
files | grep -vE '(^|/)(scripts|test|tests|__tests__)/' | tr '\n' '\0' \
  | xargs -0 grep -nIE 'console\.(log|debug)\(' 2>/dev/null | grep -vE '\.(test|spec)\.' | head -25

section "Sweep: CI workflows without a top-level permissions block"
for wf in $(git ls-files '.github/workflows/*.yml' '.github/workflows/*.yaml' 2>/dev/null); do
  grep -qE '^permissions:' "$wf" || echo "$wf"
done
section "Sweep: pull_request_target usage"
git ls-files '.github/workflows/*' | xargs grep -n 'pull_request_target' 2>/dev/null
section "Sweep: tracked files that should never be committed"
git ls-files | grep -E '\.db$|\.sqlite3?$|\.pem$|\.key$|(^|/)instance/|\.mcp\.json$|id_rsa|\.p12$|\.keystore$'
section "Sweep: lockfile present?"
git ls-files | grep -E '(^|/)(pnpm-lock\.yaml|package-lock\.json|yarn\.lock|bun\.lockb?|poetry\.lock|uv\.lock|Pipfile\.lock|Cargo\.lock|go\.sum)$' | head -5

printf '\nDone. Leads only: confirm each with file:line before reporting it.\n'
