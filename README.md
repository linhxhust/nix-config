# nix-config

Home Manager flake for personal machines:

- `linhnguyen@mac-m4`: macOS / Apple Silicon (`aarch64-darwin`)
- `linhnguyen@nixos-pc`: NixOS PC (`x86_64-linux`)
- `linhnguyen@hp-prodesk`: HP ProDesk (`x86_64-linux`)

## Usage

### macOS MacBook

```bash
home-manager switch --flake .#linhnguyen@mac-m4
```

GUI apps are copied to `~/Applications/Home Manager Apps`, where Spotlight and the Dock find them.
macOS may ask to let the terminal manage apps; without that permission the switch stops. It is in
System Settings > Privacy & Security > App Management.

#### Colima

`features/colima` installs Colima and docker, and starts the VM at login. Its size and the
directories that it shares with containers are set in the machine's file:

```nix
colimaOpts = {
  cpu = 4;
  memory = 8;
  mounts = [
    { location = "~/Workspace"; writable = true; }
    { location = "~/Documents/reference"; } # read-only
  ];
};
```

By default all of `~` is mounted as writable, like Colima itself does. A shorter list also limits
what an agent could reach after breaking out of the sandbox.

There are also options for `disk`, `rosetta`, `kubernetes`, `vmType`, `mountType` and
`startAtLogin`, and `extraSettings` for anything else in `colima.yaml`. A switch that changes
any of this restarts the VM and its containers. Settings that are not declared can still be
changed in `~/.colima/default/colima.yaml`, which a switch only merges into. The log is
`~/Library/Logs/colima.log`.

`vmType` (default `vz`) and `mountType` (default `virtiofs`) only apply to a new VM; Colima
ignores a change for an existing one, with a warning in the log.

Before the first switch with this feature, stop a Colima that you started by hand with
`colima stop`. Otherwise the service cannot take over.

#### OpenTofu

`features/tenv` runs `tofu` in the version that a project asks for, and downloads it when it is
missing. An `.opentofu-version` file in the project comes first, then the version from the
machine's file, or else the default of the feature. There is no `terraform` command.

```nix
tenvOpts.tofuVersion = "latest-allowed"; # the default is an exact version
```

`latest-allowed` is the latest version that `required_version` accepts. tenv prefers versions that
are installed, so it stays on those until you run `tenv tofu install latest`.

#### Agent sandbox

`features/agent-sandbox` installs the `agent-sandbox` command (alias `sandbox`) from
[linhxhust/agent-sandbox](https://github.com/linhxhust/agent-sandbox). It needs a running
Colima, see above.

`home-manager switch` also runs `agent-sandbox setup` when the image or the proxy is out of
date. The first time downloads a few GB, and each time restarts the proxy, which interrupts
open sandboxes. If it fails, for example because Colima is not running, the switch still
completes with a warning; run `agent-sandbox setup` yourself afterwards. To always do that by
hand, set `agentSandboxOpts.setupOnSwitch = false`.

To allow more domains or add tools, set this in the machine's file and switch:

```nix
agentSandboxOpts = {
  extraAllowedDomains = [ ".example.com" ];
  extraPackages = [ "kubectl" ];
};
```

To update it, or to apply a change to its `config.nix` that is on GitHub:

```bash
nix flake update agent-sandbox
home-manager switch --flake .#linhnguyen@mac-m4
```

To use a local copy of that repo instead, add this to `home-manager switch`:
`--override-input agent-sandbox path:/path/to/agent-sandbox`.

### NixOS PC

```bash
home-manager switch --flake .#linhnguyen@nixos-pc
```

The NixOS PC profile reuses the same shared Home Manager features as the macOS profile but uses the Linux home directory `/home/linhnguyen`.

### HP ProDesk

```bash
home-manager switch --flake .#linhnguyen@hp-prodesk
```

Another `x86_64-linux` profile, mirroring the NixOS PC feature set and adding the Rust toolchain (`features/rust`) alongside Go, plus the `claude-code` package (this host only).

#### Self-hosted GitHub Actions runners

`features/github-runners` runs one self-hosted Actions runner per repository as a
systemd user service.

Because this repo is public, the actual runner declarations (repo URLs, labels)
are kept **outside** the repo. Copy `home-manager/hp-prodesk-runners.nix.example`
to `~/.config/nix-config/hp-prodesk-runners.nix` — a plain attrset, one entry per
repo:

```nix
{
  my-repo = {
    url = "https://github.com/owner/my-repo";
    tokenFile = "/home/linhnguyen/.config/github-runner/my-repo.token";
    labels = [ "self-hosted" "linux" "hp-prodesk" ];
  };
}
```

`hp-prodesk.nix` imports that file when it exists. Since it lives outside the
flake, switch with `--impure`:

```bash
home-manager switch --flake .#linhnguyen@hp-prodesk --impure
```

`tokenFile` holds a GitHub PAT with repository administration scope (the runner
exchanges it for a registration token, so it survives restarts); keep it outside
the repo too. After switching, enable the units:

```bash
sudo loginctl enable-linger "$USER"   # keep user services running without a login session
systemctl --user daemon-reload
systemctl --user enable --now github-runner-my-repo
```

To re-register a runner (changed URL/labels), stop the unit and delete
`~/.local/share/github-runner/<name>` before switching again.
