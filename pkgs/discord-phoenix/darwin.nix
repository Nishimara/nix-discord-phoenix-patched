{
  lib,
  stdenvNoCC,
  brotli,
  icnsify,
  makeBinaryWrapper,
  python3,
  nodejs_24,
  patcher,
  common,
  desktopName,
  wrapperArgs,
  withExperiments,
}:

let
  srcSha256 = lib.removePrefix "sha256:" common.src.outputHash;
in
stdenvNoCC.mkDerivation (
  finalAttrs:
  common
  // {
    meta = common.meta // {
      mainDarwinApp = "${desktopName}.app";
    };
    strictDeps = true;
    nativeBuildInputs = [
      brotli
      icnsify
      makeBinaryWrapper
      nodejs_24
      python3
    ];
    dontUnpack = true;
    # Preserve the signatures on the application and its bundled frameworks
    dontFixup = true;

    installPhase = ''
      runHook preInstall

      staging="$TMPDIR/patched"
      ${nodejs_24}/bin/node ${patcher}/scripts/patchDesktop.ts \
        --platform osx \
        --architecture arm64 \
        ${lib.optionalString (!withExperiments) "--no-experiments"} \
        --input "$src" \
        --sha256 ${srcSha256} \
        --output "$staging"

      mkdir -p "$out/Applications" "$out/bin"
      shopt -s nullglob
      bundles=("$staging"/*.app)
      if [ "''${#bundles[@]}" -eq 0 ]; then
        echo "error: the patched Phoenix archive did not contain an .app bundle" >&2
        exit 1
      fi
      bundle=$(basename "''${bundles[0]}")
      mv "$staging/$bundle" "$out/Applications/"

      # Discord has shipped both "Discord Development.app" and
      # "Discord Phoenix.app" over time. Pick whichever bundle is present.
      if [ -d "$out/Applications/Discord Phoenix.app" ]; then
        app="$out/Applications/Discord Phoenix.app"
      elif [ -d "$out/Applications/Discord Development.app" ]; then
        app="$out/Applications/Discord Development.app"
      else
        app="$out/Applications/$bundle"
      fi
      if [[ "$bundle" != "${desktopName}.app" && ! -e "$out/Applications/${desktopName}.app" ]]; then
        ln -s "$bundle" "$out/Applications/${desktopName}.app"
      fi

      # Direct launches need the executable and environment used by Launch Services
      mapfile -t plist_values < <(python3 - "$app/Contents/Info.plist" <<'PY'
      import plistlib
      import sys

      path = sys.argv[1]
      with open(path, "rb") as f:
          info = plistlib.load(f)
      print(info["CFBundleExecutable"])
      icon = info.get("CFBundleIconFile") or "phoenix.icns"
      if not icon.endswith(".icns"):
          icon += ".icns"
          info["CFBundleIconFile"] = icon
          with open(path, "wb") as f:
              plistlib.dump(info, f)
      print(icon)
      with open("wrapper-args", "wb") as f:
          for key, value in info.get("LSEnvironment", {}).items():
              f.write(b"--set-default\0" + key.encode() + b"\0" + value.encode() + b"\0")
      PY
      )
      executable="''${plist_values[0]}"
      icon_file="''${plist_values[1]}"
      test -x "$app/Contents/MacOS/$executable"

      # Replace the bundled macOS icon with the package's Phoenix icon
      mkdir -p "$app/Contents/Resources"
      ${icnsify}/bin/icnsify --output "$app/Contents/Resources/$icon_file" ${./phoenix.png}
      install -Dm644 ${./phoenix.png} "$out/share/icons/hicolor/512x512/apps/${finalAttrs.pname}.png"

      # The patcher exits successfully only after it has found and rewritten the
      # access gate. Still compare the result with the pristine archive so a
      # silent regression in the patcher cannot publish an unpatched build.
      original="$TMPDIR/discord-phoenix-unpatched"
      mkdir -p "$original"
      ${brotli}/bin/brotli -dc "$src" | tar -xf - -C "$original" "files/$bundle/Contents/MacOS/$executable"
      pristine="$original/files/$bundle/Contents/MacOS/$executable"
      if [ -f "$pristine" ] && cmp -s "$pristine" "$app/Contents/MacOS/$executable"; then
        echo "error: DiscordPhoenixPatcher did not modify $executable" >&2
        exit 1
      fi
      rm -rf "$original" "$staging"

      mapfile -d "" -t args < wrapper-args
      makeBinaryWrapper "$app/Contents/MacOS/$executable" "$out/bin/${finalAttrs.pname}" \
        "''${args[@]}" ${wrapperArgs}

      runHook postInstall
    '';
  }
)
