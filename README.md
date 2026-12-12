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
scripts/dispatch-update.sh        # trigger the CI update from an external cron
.github/workflows/update-discord-phoenix.yml  # hourly update, build, verify, commit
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
- **The hourly cron may not fire.** GitHub is not delivering `schedule` events
  to this repository at all: the `15 * * * *` cron has never produced a run,
  even though the workflow is `active` on `main` and a `*/5 * * * *` heartbeat
  workflow stayed silent too. Treat the cron as a bonus rather than the primary
  update mechanism. Use one of these instead (see
  [Triggering updates](#triggering-updates)):
  - **Actions → Update Discord Phoenix → Run workflow** on GitHub.
  - `GH_TOKEN=... ./scripts/dispatch-update.sh` from any external scheduler.
  - A plain `push` touching the workflow, `update.sh` or `verify-patch.sh`
    also runs the job immediately.
- **nixpkgs updates are manual.** Only the Phoenix sources and the patcher are
  refreshed hourly. Update `nixpkgs` in `flake.lock` yourself when convenient.

## Triggering updates

The workflows are `workflow_dispatch`-enabled, so anything that can call the
GitHub API can start them. `scripts/dispatch-update.sh` wraps the call:

```console
$ GH_TOKEN=github_pat_... ./scripts/dispatch-update.sh
dispatched update-discord-phoenix.yml on Nishimara/nix-discord-phoenix-patched@main
```

The token only needs **Actions: read and write** on this repository (a
fine-grained PAT scoped to this repo is enough). Wire the script into whatever
scheduler is reliable for you, e.g. a systemd user timer:

```ini
# ~/.config/systemd/user/discord-phoenix-update.service
[Service]
Type=oneshot
Environment=GH_TOKEN=github_pat_...
ExecStart=%h/path/to/nix-discord-phoenix-patched/scripts/dispatch-update.sh
```

```ini
# ~/.config/systemd/user/discord-phoenix-update.timer
[Timer]
OnCalendar=hourly
Persistent=true

[Install]
WantedBy=timers.target
```

```console
$ systemctl --user enable --now discord-phoenix-update.timer
```

Any other hourly cron (`cron-job.org`, a VPS crontab, ...) works the same way;
the build itself still runs on GitHub's runners.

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
