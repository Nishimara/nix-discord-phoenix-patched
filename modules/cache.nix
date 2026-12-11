{ config, lib, ... }:

let
  cfg = config.discord-phoenix.cache;
in
{
  options.discord-phoenix.cache = {
    enable = lib.mkEnableOption "the prebuilt Discord Phoenix binary cache";

    name = lib.mkOption {
      type = lib.types.str;
      default = "discord-phoenix";
      description = "Cachix cache name, without the .cachix.org suffix.";
    };

    publicKey = lib.mkOption {
      type = lib.types.nullOr lib.types.str;
      default = null;
      example = "discord-phoenix.cachix.org-1:AAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAA=";
      description = ''
        Public key of the binary cache, copied from the Cachix dashboard.
        Required when {option}`discord-phoenix.cache.enable` is true.
      '';
    };
  };

  config = lib.mkIf cfg.enable {
    assertions = [
      {
        assertion = cfg.publicKey != null;
        message = "discord-phoenix.cache.publicKey must be set to use the Discord Phoenix binary cache.";
      }
    ];

    # mkBefore keeps user-configured substituters, but prefers our cache for
    # the patched Phoenix output.
    nix.settings.substituters = lib.mkBefore [ "https://${cfg.name}.cachix.org" ];
    nix.settings.trusted-public-keys = lib.optional (cfg.publicKey != null) cfg.publicKey;
  };
}
