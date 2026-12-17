{
  lib,
  stdenv,
  pkgs,
  buildFHSEnv,
  brotli,
  autoPatchelfHook,
  addDriverRunpath,
  wrapGAppsHook3,
  makeDesktopItem,
  makeShellWrapper,
  mesa,
  patchelf,
  runCommand,
  nodejs_24,
  patcher,
  common,
  desktopName,
  launcher,
  commandLineArgs,
  wrapperArgs,
  useFHSEnv,
  withExperiments,
}:

let
  inherit (stdenv.hostPlatform) isAarch64;
  inherit (addDriverRunpath) driverLink;
  inherit (common)
    pname
    version
    src
    meta
    ;
  isDefault = pname == "discord-phoenix";

  arch = if isAarch64 then "arm64" else "x64";
  srcSha256 = lib.removePrefix "sha256:" src.outputHash;

  installPayload = ''
    # nix creates the output directory before the builder runs, and the patcher
    # refuses to write into an existing directory, so it writes to a staging
    # directory first and the result is copied into $app.
    staging="$TMPDIR/patched"
    ${nodejs_24}/bin/node ${patcher}/scripts/patchDesktop.ts \
      --platform linux \
      --architecture ${arch} \
      ${lib.optionalString (!withExperiments) "--no-experiments"} \
      --input "$src" \
      --sha256 ${srcSha256} \
      --output "$staging"
    mkdir -p "$app"
    cp -a "$staging/." "$app/"
    rm -rf "$staging"

    host=discord-phoenix
    if [[ ! -x "$app/bin/$host" ]]; then
      host="${launcher}"
    fi
    test -x "$app/bin/$host"

    # The patcher exits successfully only after it has found and rewritten the
    # access gate. Still compare the result with the pristine archive so a
    # silent regression in the patcher cannot publish an unpatched build.
    original="$TMPDIR/discord-phoenix-unpatched"
    mkdir -p "$original"
    ${brotli}/bin/brotli -dc "$src" | tar -xf - -C "$original" "files/bin/$host"
    if cmp -s "$original/files/bin/$host" "$app/bin/$host"; then
      echo "error: DiscordPhoenixPatcher did not modify bin/$host" >&2
      exit 1
    fi
    rm -rf "$original"

    # Some releases name the host after the channel launcher
    if [[ ! -x "$app/bin/discord-phoenix" ]]; then
      ln -s "$host" "$app/bin/discord-phoenix"
    fi
  '';

  appId = "com.discord.libdiscord";
  iconName = pname;
  desktopItem = makeDesktopItem {
    name = if isDefault then appId else pname;
    inherit desktopName;
    genericName = "Instant Messenger";
    exec = "${pname} %u";
    icon = iconName;
    mimeTypes = [ "x-scheme-handler/discord" ];
    startupWMClass = appId;
    categories = [
      "Network"
      "InstantMessaging"
    ];
  };
  installDesktop = ''
    mkdir -p "$out/share"
    ln -s ${desktopItem}/share/applications "$out/share/applications"
    ${
      if isAarch64 then
        ''
          # aarch64 archives already ship icons; merge ours instead of replacing
          # the directory upstream exposes through this symlink.
          if [ -d "$app/share/icons" ]; then
            mkdir -p "$out/share/icons"
            cp -r "$app/share/icons/." "$out/share/icons/"
          fi
        ''
      else
        ""
    }
    install -Dm644 ${./phoenix.png} "$out/share/icons/hicolor/512x512/apps/${iconName}.png"
    ${
      if isDefault then
        ''
          ln -s "$app/share/doc" "$out/share/doc"
        ''
      else
        ''
          mkdir -p "$out/share/doc"
          ln -s "$app/share/doc" "$out/share/doc/${pname}"
        ''
    }
  '';

  runtimeFor =
    p:
    with p;
    let
      linked = [
        alsa-lib
        at-spi2-core
        cairo
        cups.lib
        dbus.lib
        expat
        glib
        libgbm
        libx11
        libxcb
        libxcomposite
        libxdamage
        libxext
        libxfixes
        libxkbcommon
        libxrandr
        nspr
        nss
        pango
        systemdLibs
      ];
      # Loaded at runtime by the host, media process and CEF helpers
      dlopen = [
        curl.out
        fontconfig
        gdk-pixbuf
        # Phoenix opens libgstva and libgstapp by name during video playback
        gst_all_1.gst-plugins-bad
        gst_all_1.gst-plugins-base
        gst_all_1.gstreamer
        gtk3
        krb5.lib
        libglvnd
        # Also linked by the media engine, but CEF loads it by name
        libpulseaudio
        libva
        libxcursor
        pciutils
        pipewire
        speechd-minimal
        vulkan-loader
        wayland
      ];
      plugins = [
        glib-networking
        gst_all_1.gst-libav
        gst_all_1.gst-plugins-good
      ];
    in
    {
      inherit dlopen;
      libraries = linked ++ dlopen ++ plugins;
      tools = [
        pciutils
        xdg-utils
        zenity
      ];
    };

  fhs = buildFHSEnv (
    finalAttrs:
    let
      payload =
        runCommand "${finalAttrs.pname}-payload-${finalAttrs.version}"
          {
            # Keep channel-specific allowUnfreePredicate rules effective
            inherit (finalAttrs) pname version src;
            meta = { inherit (finalAttrs.meta) license platforms sourceProvenance; };
            nativeBuildInputs = [
              brotli
              nodejs_24
            ];
          }
          ''
            app="$out"
            ${installPayload}
          '';
    in
    common
    // {
      passthru = common.passthru // {
        inherit payload;
        tests.noFHSEnv = native;
      };
      runScript = lib.escapeShellArgs ([ "${payload}/bin/discord-phoenix" ] ++ commandLineArgs);
      profile = ''
        # iana-time-zone reads only the first link, not buildFHSEnv's indirection
        if [[ -L /.host-etc/localtime ]]; then
          ln -sfn "$(readlink /.host-etc/localtime)" /etc/localtime
        fi
        export TZDIR=/usr/share/zoneinfo
        export GIO_EXTRA_MODULES=/usr/lib/gio/modules''${GIO_EXTRA_MODULES:+:$GIO_EXTRA_MODULES}
      '';
      # Mount points under the read-only /usr for non-NixOS hosts
      extraBuildCommands = ''
        mkdir -p "$out/usr/share/fonts"
        touch "$out/usr/lib64/os-release"
      '';
      extraBwrapArgs = [
        "--ro-bind-try /etc/timezone /etc/timezone"
        "--ro-bind-try /usr/share/fonts /usr/share/fonts"
        "--ro-bind-try /usr/lib/os-release /usr/lib64/os-release"
      ];
      targetPkgs =
        p:
        let
          runtime = runtimeFor p;
        in
        runtime.libraries
        ++ runtime.tools
        ++ [
          p.mesa
          p.tzdata.out
        ];
      extraInstallCommands = ''
        app=${payload}
        ${installDesktop}
      '';
    }
  );

  runtime = runtimeFor pkgs;
  native = stdenv.mkDerivation (
    common
    // {
      strictDeps = true;
      dontUnpack = true;
      dontStrip = true;
      dontWrapGApps = true;
      nativeBuildInputs = [
        autoPatchelfHook
        brotli
        makeShellWrapper
        nodejs_24
        patchelf
        wrapGAppsHook3
      ];
      buildInputs = runtime.libraries ++ [ stdenv.cc.cc.lib ];
      autoPatchelfFlags = [ "--preserve-origin" ];
      appendRunpaths = map (pkg: "${lib.getLib pkg}/lib") runtime.dlopen ++ [
        "${driverLink}/lib"
      ];
      installPhase = ''
        runHook preInstall
        app="$out/opt/${pname}"
        ${installPayload}
        # The sandboxed helper loads OpenH264 from a memfd without a runpath
        helper="$app/lib/discord-phoenix/discord-openh264-helper"
        if [[ -x "$helper" ]]; then
          patchelf --add-needed libstdc++.so.6 "$helper"
        fi
        ${installDesktop}
        runHook postInstall
      '';
      preFixup = ''
        mkdir -p "$out/bin"
        # Host drivers outside NixOS may need libraries outside the Nix closure
        makeShellWrapper "$out/opt/${pname}/bin/discord-phoenix" "$out/bin/${pname}" \
          --run '
            if [[ ! -d ${driverLink}/share/vulkan/icd.d &&
                  ! -v VK_DRIVER_FILES && ! -v VK_ICD_FILENAMES && ! -v VK_ADD_DRIVER_FILES ]]; then
              export VK_DRIVER_FILES=${mesa}/share/vulkan/icd.d
              if [[ ! -v VK_IMPLICIT_LAYER_PATH && ! -v VK_ADD_IMPLICIT_LAYER_PATH ]]; then
                export VK_ADD_IMPLICIT_LAYER_PATH=${mesa}/share/vulkan/implicit_layer.d
              fi
            fi
            if [[ ! -d ${driverLink}/share/glvnd/egl_vendor.d &&
                  ! -v __EGL_VENDOR_LIBRARY_DIRS && ! -v __EGL_VENDOR_LIBRARY_FILENAMES ]]; then
              export __EGL_VENDOR_LIBRARY_DIRS=${mesa}/share/glvnd/egl_vendor.d
            fi
            if [[ ! -d ${driverLink}/lib/dri && ! -v LIBVA_DRIVERS_PATH ]]; then
              export LIBVA_DRIVERS_PATH=${mesa}/lib/dri
            fi
          ' \
          "''${gappsWrapperArgs[@]}" \
          ${wrapperArgs} \
          --suffix PATH : ${lib.makeBinPath runtime.tools}
      '';
    }
  );
in
if useFHSEnv then fhs else native
