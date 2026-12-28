# nix-config

Standalone Home Manager flake for three machines. There is no NixOS or nix-darwin config here:
system services, drivers and mounts belong to the OS.

| Configuration | File | System |
|---|---|---|
| `linhnguyen@mac-m4` | `home-manager/macbook-pro.nix` | `aarch64-darwin` |
| `linhnguyen@nixos-pc` | `home-manager/nixos-pc.nix` | `x86_64-linux` |
| `linhnguyen@hp-prodesk` | `home-manager/hp-prodesk.nix` | `x86_64-linux`, not NixOS |

## Where things go

- A package for one machine: `home.packages` in that machine's file.
- Anything with configuration, or used by several machines:
  `home-manager/features/<name>/default.nix`, imported by each machine that wants it.
- Settings that differ per machine: an option in the feature, named like `tmuxOpts` or
  `tailscaleOpts`, and set in the machine's file. Options shared by several features are in
  `features/user-configurations` (`userConf`).
- `modules/home-manager`: only for reusable modules without personal settings.

A feature can be imported by all machines. Before changing one, see who imports it with
`grep -rn 'features/<name>' home-manager`, and guard platform-specific parts with
`pkgs.stdenv.hostPlatform.isDarwin`.

## Checking a change

Nix only sees files that git tracks, so `git add` new files first. Then build every
configuration that the change affects, without activating it:

```bash
nix build --no-link '.#homeConfigurations."linhnguyen@hp-prodesk".activationPackage'
```

- `mac-m4` can only be evaluated and built on a Mac, because the catppuccin theme is built
  during evaluation. The Linux configurations need Linux for the same reason. Say which ones
  you could not check.
- **Never run `home-manager switch` unless asked.** It changes the machine you are on.
- `hp-prodesk` reads its runners from a file outside the repo, and only with `--impure`.
  Without it, the configuration builds with no runners.

## Rules

- Many files are not formatted with `nixfmt`. Match the style around your change, and do not
  reformat a file along with another change.
- Update `flake.lock` only when asked, and one input at a time: `nix flake update <input>`.
- `agent-sandbox` must not follow this flake's nixpkgs: its own lock file pins what is in the
  sandbox image.
- Do not change `home.stateVersion`.
- When a workaround is needed, comment why and when it can go, as in `features/neovim`.

## Public repo

- No tokens, private repo URLs, company names or internal addresses. Machine-local secrets stay
  in files outside the repo that are read at runtime, as `features/github-runners` does.
- Commit messages follow `type(scope): summary`, such as `feat(neovim): ...` or `chore: ...`.
  Do not mention AI tools or add co-author lines for them, in commits or in pull requests.
- Push to a branch and leave merging to the owner.
