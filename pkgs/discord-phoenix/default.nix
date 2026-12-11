{
  lib,
  stdenvNoCC,
  callPackage,
  fetchurl,
  patcher,
  useFHSEnv ? true,
  withExperiments ? false,
}:

let
  sources = lib.importJSON ./sources.json;
  source = sources.${stdenvNoCC.hostPlatform.system};
  platformArgs = {
    pname = "discord-phoenix";
    inherit (source) version;
    src = fetchurl {
      inherit (source) url hash;
      name = "discord-phoenix-${source.version}-${stdenvNoCC.hostPlatform.system}.distro";
    };
    passthru = {
      updateScript = ./update.sh;
    };
    meta = {
      description = "Discord's experimental native desktop client, patched to unlock the app";
      homepage = "https://github.com/Vendicated/DiscordPhoenixPatcher";
      downloadPage = "https://discord.com/";
      license = lib.licenses.unfree;
      sourceProvenance = [ lib.sourceTypes.binaryNativeCode ];
      maintainers = [ lib.maintainers._4evy ];
      platforms = builtins.attrNames sources;
      mainProgram = "discord-phoenix";
    };
  };
in
if stdenvNoCC.hostPlatform.isDarwin then
  callPackage ./darwin.nix (platformArgs // { inherit patcher withExperiments; })
else
  callPackage ./linux.nix (platformArgs // { inherit patcher useFHSEnv withExperiments; })
