#!/bin/zsh
# Fails when the MCP server bundle that ships inside the app (mcp/dist/ops-manual-mcp.mjs)
# does not report project.yml's version: bundle-mcp.sh keeps the old bundle when bun is
# missing, and a release must not carry it. Run by release.sh.
set -euo pipefail
cd "$(dirname "$0")/.."
WANT=$(sed -n 's/^ *MARKETING_VERSION: "\(.*\)"/\1/p' project.yml | head -1)
EMPTY=$(mktemp -d -t opsm-version)
GOT=$(printf '%s\n' '{"jsonrpc":"2.0","id":1,"method":"initialize","params":{"protocolVersion":"2025-06-18","capabilities":{},"clientInfo":{"name":"release","version":"1"}}}' \
  | OPS_MANUAL_DIR="$EMPTY" node mcp/dist/ops-manual-mcp.mjs 2>/dev/null | head -1 \
  | node -e 'let s="";process.stdin.on("data",d=>s+=d).on("end",()=>{try{console.log(JSON.parse(s).result.serverInfo.version)}catch{console.log("")}})')
rmdir "$EMPTY"
if [[ "$GOT" != "$WANT" ]]; then
  echo "check-mcp-version: the bundled server says '${GOT:-nothing}', project.yml says $WANT. Run scripts/bundle-mcp.sh (needs bun)." >&2
  exit 1
fi
echo "check-mcp-version: bundled server is $GOT"
