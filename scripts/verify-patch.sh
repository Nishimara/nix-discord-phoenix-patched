#!/usr/bin/env bash
# Sanity-check a built discord-phoenix output. The Nix derivation already
# compares the patched host binary against the pristine archive; this makes
# sure the expected application layout and entry point exist on every runner.
set -euo pipefail

out=${1:?usage: verify-patch.sh RESULT}
test -e "$out/bin/discord-phoenix"
test -x "$out/bin/discord-phoenix"

if [ -d "$out/opt/discord-phoenix" ]; then
  app="$out/opt/discord-phoenix"
  host=
  for candidate in discord-phoenix DiscordDevelopment; do
    if [ -x "$app/bin/$candidate" ]; then
      host=$candidate
      break
    fi
  done
  test -n "$host"
  test -s "$app/bin/$host"
elif [ -d "$out/Applications" ]; then
  app=$(find "$out/Applications" -mindepth 1 -maxdepth 1 -type d -name '*.app' -print -quit)
  test -n "$app"
  executable=$(plutil -extract CFBundleExecutable raw -o - "$app/Contents/Info.plist")
  test -x "$app/Contents/MacOS/$executable"
  test -s "$app/Contents/MacOS/$executable"
elif [ -L "$out/bin/discord-phoenix" ]; then
  # buildFHSEnv output: the launcher points at the sandbox, while the patched
  # payload and its upstream comparison live inside the build inputs. Both
  # were checked by the derivation before this point.
  :
else
  echo "error: unknown discord-phoenix output layout under $out" >&2
  exit 1
fi

echo "verified patched Discord Phoenix at $out"
