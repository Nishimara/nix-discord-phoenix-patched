{
  description = "Automatically patched Discord Phoenix development builds, with a CI-maintained binary cache";

  inputs = {
    nixpkgs.url = "github:NixOS/nixpkgs/nixos-unstable";

    # The patcher is a plain source tree (it has no flake.nix). Keeping it as a
    # flake input means flake.lock pins the exact patcher revision that was
    # used to produce the cached builds.
    discord-phoenix-patcher = {
      url = "github:Vendicated/DiscordPhoenixPatcher";
      flake = false;
    };
  };

  outputs =
    {
      self,
      nixpkgs,
      discord-phoenix-patcher,
    }:
    let
      inherit (nixpkgs) lib;

      systems = [
        "x86_64-linux"
        "aarch64-linux"
        "aarch64-darwin"
      ];

      mkPkgs =
        system:
        import nixpkgs {
          inherit system;
          # Discord Phoenix itself is unfree, and so are some of the runtime
          # dependencies of the FHS environment.
          config.allowUnfree = true;
        };

      forAllSystems = f: lib.genAttrs systems (system: f (mkPkgs system));

      packageFor =
        pkgs:
        pkgs.callPackage ./pkgs/discord-phoenix {
          patcher = discord-phoenix-patcher;
        };
    in
    {
      packages = forAllSystems (pkgs: {
        default = packageFor pkgs;
        discord-phoenix = packageFor pkgs;
      });

      overlays.default = final: _prev: {
        discord-phoenix = packageFor final;
      };

      # Adds the Cachix substituter to NixOS / home-manager. It is disabled by
      # default because the cache name and public key are deployment-specific.
      nixosModules.default = ./modules/cache.nix;
      nixosModules.discord-phoenix = self.nixosModules.default;
      homeManagerModules.default = ./modules/cache.nix;
      homeManagerModules.discord-phoenix = self.homeManagerModules.default;

      checks = forAllSystems (
        pkgs:
        {
          discord-phoenix = self.packages.${pkgs.stdenv.hostPlatform.system}.discord-phoenix;
        }
        // lib.optionalAttrs pkgs.stdenv.hostPlatform.isLinux {
          no-fhs-env = self.packages.${pkgs.stdenv.hostPlatform.system}.discord-phoenix.override {
            useFHSEnv = false;
          };
        }
      );

      formatter = forAllSystems (pkgs: pkgs.nixfmt);
    };
}
