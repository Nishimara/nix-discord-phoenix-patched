# nix-discord-phoenix-patched

A flake that builds [Discord Phoenix](https://discord.com/) development builds
patched with [Vendicated/DiscordPhoenixPatcher](https://github.com/Vendicated/DiscordPhoenixPatcher),
plus a GitHub Actions pipeline that keeps the package up to date — in the
spirit of [chaotic-nyx](https://github.com/chaotic-cx/nyx).

The patcher removes Phoenix's account access gate. The Experiments setting is
left untouched by default; enable it with the `withExperiments` package option
described below. Discord Phoenix is an unfinished native client; expect it to
change or break without notice.

## What the CI does

[`.github/workflows/update.yml`](.github/workflows/update.yml) runs every hour:

1. Queries Discord's Phoenix manifest for `x86_64-linux`, `aarch64-linux` and
   `aarch64-darwin`, and rewrites
   [`pkgs/discord-phoenix/sources.json`](pkgs/discord-phoenix/sources.json).
2. Refreshes the pinned `DiscordPhoenixPatcher` revision in `flake.lock`.
3. If anything changed, builds the patched package on each native runner
   (`ubuntu-24.04`, `ubuntu-24.04-arm`, `macos-14`).
4. Verifies that:
   - the patcher exited successfully,
   - the patched host executable differs from the pristine one (done in the
     Nix derivation), and
   - the expected application layout/entry point exists in the result.
5. Commits `sources.json` and `flake.lock` back to the repository **only after
   every platform built and verified successfully**.

A failed build on any platform stops the commit, so the repository keeps the
last known-good pin.

## Setup

### 1. Push to GitHub

Push the repository and make sure Actions are enabled. The workflow runs
hourly, can be started manually with **Run workflow**, and needs no secrets.

### 2. ARM Linux runners

The `aarch64-linux` build uses the `ubuntu-24.04-arm` hosted runner. GitHub
provides it for public repositories; on private repositories you may need to
remove that matrix entry or use a self-hosted ARM runner.

## Usage

### Run without installing

```console
$ nix run github:YOUR_USER/nix-discord-phoenix-patched
```

### Flake input

```nix
{
  inputs = {
    nixpkgs.url = "github:NixOS/nixpkgs/nixos-unstable";
    discord-phoenix.url = "github:YOUR_USER/nix-discord-phoenix-patched";
  };

  outputs = { nixpkgs, discord-phoenix, ... }: {
    nixosConfigurations.host = nixpkgs.lib.nixosSystem {
      system = "x86_64-linux";
      modules = [
        {
          nixpkgs.overlays = [ discord-phoenix.overlays.default ];
        }
        ./configuration.nix
      ];
    };
  };
}
```

`configuration.nix`:

```nix
{ pkgs, ... }:
{
  nixpkgs.config.allowUnfreePackages = [ "discord-phoenix" ];
  environment.systemPackages = [ pkgs.discord-phoenix ];
}
```

### Overlay

```nix
{
  nixpkgs.overlays = [ discord-phoenix.overlays.default ];
  environment.systemPackages = [ pkgs.discord-phoenix ];
}
```

### Package options

The package accepts two options:

- `useFHSEnv` (default `true`, Linux only). The default is a `buildFHSEnv`
  wrapper that mirrors what the official client expects; set it to `false` for
  the lighter `autoPatchelfHook` build. On non-NixOS the FHS build is strongly
  recommended.
- `withExperiments` (default `false`). The patcher is run with
  `--no-experiments`, so Phoenix's Experiments setting stays off. Override it
  to `true` to let the patcher enable Experiments in Settings.

```nix
# Lighter Linux build without the FHS sandbox
pkgs.discord-phoenix.override { useFHSEnv = false; }

# Keep the platform default, but enable the Experiments setting
pkgs.discord-phoenix.override { withExperiments = true; }

# Both at once
pkgs.discord-phoenix.override {
  useFHSEnv = false;
  withExperiments = true;
}
```

## Repository layout

```
flake.nix                         # packages, overlay, checks, formatter
pkgs/discord-phoenix/
  default.nix                     # selects sources.json + linux/darwin
  linux.nix                       # FHS/no-FHS Linux builds + patch verification
  darwin.nix                      # macOS .app build + patch verification
  update.sh                       # refreshes sources.json from Discord
  sources.json                    # pinned upstream versions (updated hourly)
scripts/verify-patch.sh           # post-build layout/entry-point check
.github/workflows/update.yml      # hourly update, build, verify, commit
```

## Notes and caveats

- **Unfree and proprietary.** Discord Phoenix is downloaded from Discord's
  servers and is not redistributable. The flake only patches the copy you
  fetch. The Nix code itself is MIT-licensed.
- **No binary cache.** The CI only verifies builds and commits pins; each
  machine builds the patched app locally from Discord's archive.
- **macOS signatures.** Patching invalidates the app's code signature, so
  macOS may refuse to run it. The derivation intentionally skips `fixup` to
  preserve as much of the original bundle as possible.
- **Freshness vs. safety.** The update job only commits after all platforms
  verify, but Discord can still ship a build that behaves differently at
  runtime. Pin `flake.lock` if you need stability.
- **nixpkgs updates are manual.** Only the Phoenix sources and the patcher are
  refreshed hourly. Update `nixpkgs` in `flake.lock` yourself when convenient.

## Development

```console
$ nix build .#discord-phoenix
$ ./scripts/verify-patch.sh result

# Refresh sources locally (needs curl + jq, or use the nix-shell shebang)
$ ./pkgs/discord-phoenix/update.sh
$ nix flake update discord-phoenix-patcher
```

## License

MIT. Discord Phoenix and DiscordPhoenixPatcher are separate projects with
their own terms.
