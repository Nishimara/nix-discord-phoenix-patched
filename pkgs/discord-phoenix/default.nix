{
  lib,
  stdenvNoCC,
  callPackage,
  fetchurl,
  patcher,
  pname ? "discord-phoenix",
  # This flake patches development builds; other channels remain overridable.
  channel ? "development",
  # One argument per item. On Darwin this only affects the CLI wrapper
  commandLineArgs ? [ ],
  useFHSEnv ? true,
  withExperiments ? false,
}:

let
  sources = lib.importJSON ./sources.json;
  inherit (stdenvNoCC.hostPlatform) system isDarwin;

  channels =
    if channel == null then
      [
        "stable"
        "development"
      ]
    else
      [ channel ];
  selectedChannel = lib.findFirst (
    release: sources ? ${release}.${system}
  ) (builtins.head channels) channels;
  source =
    sources.${selectedChannel}.${system}
      or (throw "discord-phoenix: no ${selectedChannel} build for ${system}");

  channelName = if selectedChannel == "ptb" then "PTB" else lib.toSentenceCase selectedChannel;
  desktopName =
    if pname == "discord-phoenix" then "Discord Phoenix" else "Discord Phoenix ${channelName}";

  common = {
    inherit pname;
    inherit (source) version;
    src = fetchurl {
      inherit (source) url hash;
      name = "discord-phoenix-${selectedChannel}-${source.version}-${system}.distro";
    };
    passthru = lib.optionalAttrs (pname == "discord-phoenix") {
      updateScript = {
        command = ./update.sh;
        supportedFeatures = [ "commit" ];
      };
      inherit channel;
    };
    meta = {
      description = "Discord's native desktop client (${selectedChannel} channel), patched to unlock the app";
      homepage = "https://discord.com/";
      downloadPage = "https://discord.com/";
      license = lib.licenses.unfree;
      sourceProvenance = [ lib.sourceTypes.binaryNativeCode ];
      maintainers = with lib.maintainers; [
        _4evy
        olduser101
        ramdoys
        sophiebsw
      ];
      platforms = lib.unique (
        lib.concatMap (release: builtins.attrNames (sources.${release} or { })) (builtins.attrNames sources)
      );
      mainProgram = pname;
    };
  };

  platformArgs = {
    inherit common desktopName;
    # --add-flags would split arguments containing whitespace on Darwin
    wrapperArgs = lib.concatMapStringsSep " " (
      arg: "--add-flag ${lib.escapeShellArg arg}"
    ) commandLineArgs;
  };
in
if isDarwin then
  callPackage ./darwin.nix (platformArgs // { inherit patcher withExperiments; })
else
  callPackage ./linux.nix (
    platformArgs
    // {
      inherit
        commandLineArgs
        patcher
        useFHSEnv
        withExperiments
        ;
      launcher = "Discord${lib.optionalString (selectedChannel != "stable") channelName}";
    }
  )
