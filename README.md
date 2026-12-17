This project aims to provide patched discord phoenix client so anyone can use it. Be aware that this project was made with the assistance of AI.
It has been tested and verified by human but still keep it in mind. If any issues occurs, please report them.
Thanks to [4evy](https://github.com/4evy) for original PR and [Vendicated](https://github.com/Vendicated) for patch script.

# nix-discord-phoenix-patched

A flake that builds [Discord Phoenix](https://discord.com/) development builds
patched with [Vendicated/DiscordPhoenixPatcher](https://github.com/Vendicated/DiscordPhoenixPatcher),
plus a GitHub Actions pipeline that keeps the package up to date

The patcher removes Phoenix's account access gate. The Experiments setting is
left untouched by default; enable it with the `withExperiments` package option
described below. Discord Phoenix is an unfinished native client; expect it to
change or break without notice.

## Usage

### Run without installing

```console
$ nix run github:Nishimara/nix-discord-phoenix-patched
```

### Flake input

```nix
{
  inputs = {
    nixpkgs.url = "github:NixOS/nixpkgs/nixos-unstable";
    discord-phoenix.url = "github:Nishimara/nix-discord-phoenix-patched";
    discord-phoenix.inputs.nixpkgs.follows = "nixpkgs";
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

The package accepts three options:

- `channel` (default `"development"`). Pin sources for `development`, `stable`,
  `ptb` or `canary`. Only systems with a published build for that channel are
  supported; the unqualified package stays on the development channel because
  that is what the patcher targets.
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

# Build a different Discord channel
pkgs.discord-phoenix.override { channel = "ptb"; }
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
  phoenix.png                     # app icon (PNG on Linux, converted to ICNS on macOS)
scripts/verify-patch.sh           # post-build layout/entry-point check
.github/workflows/update.yml      # hourly update, build, verify, commit
.github/workflows/verify-all.yml  # on every push, verify every pinned build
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
- **Every push is validated.** The verification workflow checks every pinned
  Linux channel and the macOS development pin, so a broken download, hash or
  patch fails the push that introduced it. Other macOS channels are skipped
  because their workflow launch time is too long.
- **Scheduled runs are best-effort.** GitHub can delay or skip a scheduled
  run under load. Use **Actions → Update Discord Phoenix → Run workflow** to
  start one manually; workflow-file changes also run it immediately.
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
