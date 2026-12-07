#!/usr/bin/env bash
# Writes Config/Secrets.xcconfig (git-ignored) from Config/GoogleService-Info.plist.
set -euo pipefail
source "$(dirname "$0")/env.sh"
plist="$REPO_ROOT/Config/GoogleService-Info.plist"
[ -f "$plist" ] || { echo "missing $plist (see README > Firebase)" >&2; exit 1; }
reversed=$(/usr/libexec/PlistBuddy -c "Print :REVERSED_CLIENT_ID" "$plist")
existing="$REPO_ROOT/Config/Secrets.xcconfig"
# Hand-written signing settings survive a re-run.
signing=""
if [ -f "$existing" ]; then signing=$(grep -E '^(ENABLE_APPLE_SIGN_IN|DEVELOPMENT_TEAM)' "$existing" || true); fi
{
  echo "// Written by scripts/make-secrets.sh. Git-ignored."
  echo "GOOGLE_REVERSED_CLIENT_ID = $reversed"
  if [ -n "$signing" ]; then echo "$signing"; fi
} > "$existing"
echo "wrote $existing"
