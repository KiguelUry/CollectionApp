#!/usr/bin/env bash
# Génère .env pour le build GitHub Pages.
# Liste blanche identique à scripts/sync-web-deploy.ps1 :
# SUPABASE_URL, SUPABASE_ANON_KEY, GOOGLE_BOOKS_API_KEY.
# Aucun jeton privé, aucun DEV_TEST_*.
# SUPABASE_URL doit être exact : https://jfudrneoblsiingjqsio.supabase.co (deux « i »).
set -euo pipefail

_default_url='https://jfudrneoblsiingjqsio.supabase.co'
_default_anon='sb_publishable_lyB3xo2ORzY6zwrbkn5g3A_7p5ddw7n'

_pick() {
  local val="${1:-}"
  local fallback="$2"
  if [ -n "$val" ]; then
    printf '%s' "$val"
  else
    printf '%s' "$fallback"
  fi
}

SUPABASE_URL="$(_pick "${SUPABASE_URL:-}" "$_default_url")"
SUPABASE_ANON_KEY="$(_pick "${SUPABASE_ANON_KEY:-}" "$_default_anon")"

cat > .env <<EOF
SUPABASE_URL=${SUPABASE_URL}
SUPABASE_ANON_KEY=${SUPABASE_ANON_KEY}
GOOGLE_BOOKS_API_KEY=${GOOGLE_BOOKS_API_KEY:-}
EOF

echo "write_ci_env: SUPABASE key length=${#SUPABASE_ANON_KEY}, GB key length=${#GOOGLE_BOOKS_API_KEY}"
