#!/usr/bin/env bash
# Trigger the GitHub-hosted "Update Discord Phoenix" workflow.
#
# GitHub is not delivering `schedule` events to this repository, so the hourly
# cron never fires. Point any external scheduler (systemd timer, cron, a hosted
# cron service, ...) at this script instead; the build, verification and commit
# still happen on GitHub's runners.
#
# The token needs the `actions: write` permission on the repository. A
# fine-grained token scoped to this repository with "Actions: read and write" is
# enough. Pass it as GH_TOKEN (or GITHUB_TOKEN).
#
# Usage: GH_TOKEN=... ./scripts/dispatch-update.sh [ref]

set -euo pipefail

repo="${GITHUB_REPOSITORY:-Nishimara/nix-discord-phoenix-patched}"
ref="${1:-main}"
token="${GH_TOKEN:-${GITHUB_TOKEN:-}}"
workflow="update-discord-phoenix.yml"

if [[ -z $token ]]; then
  echo "error: GH_TOKEN is not set (needs actions:write on $repo)" >&2
  exit 1
fi

curl --fail-with-body --silent --show-error \
  --request POST \
  --header "Authorization: Bearer $token" \
  --header "Accept: application/vnd.github+json" \
  --header "X-GitHub-Api-Version: 2022-11-28" \
  --data "$(printf '{"ref":"%s"}' "$ref")" \
  "https://api.github.com/repos/$repo/actions/workflows/$workflow/dispatches" >/dev/null

echo "dispatched $workflow on $repo@$ref"
