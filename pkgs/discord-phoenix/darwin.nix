{
  lib,
  stdenvNoCC,
  brotli,
  makeBinaryWrapper,
  python3,
  nodejs_24,
  patcher,
  pname,
  version,
  src,
  passthru,
  meta,
  withExperiments,
}:

let
  srcSha256 = lib.removePrefix "sha256:" src.outputHash;
in
stdenvNoCC.mkDerivation {
  inherit
    pname
    version
    src
    passthru
    meta
    ;
  strictDeps = true;
  nativeBuildInputs = [
    brotli
    makeBinaryWrapper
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

    mkdir -p "$out/Applications"
    shopt -s nullglob
    apps=("$staging"/*.app)
    if [ "''${#apps[@]}" -eq 0 ]; then
      echo "error: the patched Phoenix archive did not contain an .app bundle" >&2
      exit 1
    fi
    for bundle in "''${apps[@]}"; do
      mv "$bundle" "$out/Applications/"
    done

    # Discord has shipped both "Discord Development.app" and
    # "Discord Phoenix.app" over time. Pick whichever bundle is present.
    if [ -d "$out/Applications/Discord Phoenix.app" ]; then
      app="$out/Applications/Discord Phoenix.app"
    elif [ -d "$out/Applications/Discord Development.app" ]; then
      app="$out/Applications/Discord Development.app"
    else
      app="$out/Applications/$(basename "''${apps[0]}")"
    fi

    # Direct launches need the executable and environment used by Launch Services
    executable=$(python3 - "$app/Contents/Info.plist" <<'PY'
    import plistlib
    import sys

    with open(sys.argv[1], "rb") as f:
        info = plistlib.load(f)
    print(info["CFBundleExecutable"])
    with open("wrapper-args", "wb") as f:
        for key, value in info.get("LSEnvironment", {}).items():
            f.write(b"--set-default\0" + key.encode() + b"\0" + value.encode() + b"\0")
    PY
    )
    test -x "$app/Contents/MacOS/$executable"

    # The patcher exits successfully only after it has found and rewritten the
    # access gate. Still compare the result with the pristine archive so a
    # silent regression in the patcher cannot publish an unpatched build.
    original="$TMPDIR/discord-phoenix-unpatched"
    mkdir -p "$original"
    bundle_name=$(basename "$app")
    brotli -dc "$src" | tar -xf - -C "$original" "files/$bundle_name/Contents/MacOS/$executable"
    pristine="$original/files/$bundle_name/Contents/MacOS/$executable"
    if [ -f "$pristine" ] && cmp -s "$pristine" "$app/Contents/MacOS/$executable"; then
      echo "error: DiscordPhoenixPatcher did not modify $executable" >&2
      exit 1
    fi
    rm -rf "$original" "$staging"

    mkdir -p "$out/bin"
    mapfile -d "" -t args < wrapper-args
    makeBinaryWrapper "$app/Contents/MacOS/$executable" "$out/bin/${pname}" "''${args[@]}"

    runHook postInstall
  '';
}
