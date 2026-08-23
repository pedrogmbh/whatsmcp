#!/usr/bin/env bash
# Idempotent Cloud Agent bootstrap for whatsmcp.
# Safe to run repeatedly and against cached/partially prepared state.
set -euo pipefail

# Run from the repository root regardless of caller CWD.
cd "$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"

# 1. Ensure Bun is installed. The project mandates Bun (not Node/npm); the
#    default image ships Node + git + curl but not Bun.
if ! command -v bun >/dev/null 2>&1 && [ ! -x "$HOME/.bun/bin/bun" ]; then
  export BUN_INSTALL="$HOME/.bun"
  curl -fsSL https://bun.sh/install | bash
fi
export BUN_INSTALL="${BUN_INSTALL:-$HOME/.bun}"
export PATH="$BUN_INSTALL/bin:$PATH"

# Expose bun/bunx to every shell (login and non-login) via a system PATH dir,
# so `terminals` and agent shells find them without sourcing a shell profile.
if command -v sudo >/dev/null 2>&1; then
  sudo ln -sf "$BUN_INSTALL/bin/bun" /usr/local/bin/bun || true
  sudo ln -sf "$BUN_INSTALL/bin/bunx" /usr/local/bin/bunx || true
fi

# 2. Install dependencies from the committed lockfile (matches CI).
bun install --frozen-lockfile

# 3. Local dev secrets. `wrangler types` derives the Env secret typings from
#    .dev.vars (gitignored), and the local dev server reads it too. Placeholder
#    values keep typecheck and `wrangler dev` working. Real Z-API calls require
#    real credentials — replace these values or supply them another way.
if [ ! -f .dev.vars ]; then
  cat > .dev.vars <<'EOF'
MCP_AUTH_TOKEN=local-dev-mcp-token
ZAPI_INSTANCE_ID=local-dev-instance-id
ZAPI_INSTANCE_TOKEN=local-dev-instance-token
ZAPI_CLIENT_TOKEN=local-dev-client-token
WEBHOOK_AUTH_TOKEN=local-dev-webhook-token
EOF
fi

# 4. Generate worker-configuration.d.ts (gitignored, required by tsconfig).
bun run cf-typegen

# 5. Apply D1 migrations to the local SQLite database used by `wrangler dev`.
bunx wrangler d1 migrations apply whatsmcp --local

echo "whatsmcp bootstrap complete."
