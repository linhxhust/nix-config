# The `agent-sandbox` command, from https://github.com/linhxhust/agent-sandbox.
#
# config.nix of that repo has the default domains and tools; agentSandboxOpts adds to them.
# It needs a container engine: Colima and docker on macOS, rootless podman on Linux.
{ config, inputs, lib, pkgs, ... }:
let
  agent-sandbox = inputs.agent-sandbox.lib.mkAgentSandbox {
    inherit (pkgs.stdenv.hostPlatform) system;
    inherit (config.agentSandboxOpts) extraAllowedDomains extraPackages;
  };
  waitForColima = pkgs.stdenv.hostPlatform.isDarwin && config.services.colima.enable
    && config.services.colima.profiles.default.isService;
in {
  options.agentSandboxOpts = {
    extraAllowedDomains = lib.mkOption {
      type = lib.types.listOf lib.types.str;
      default = [ ];
      example = [ ".example.com" ];
      description = ''
        More hosts that the sandbox can reach. A leading dot includes subdomains.
      '';
    };
    extraPackages = lib.mkOption {
      type = lib.types.listOf lib.types.str;
      default = [ ];
      example = [ "kubectl" "python3Packages.requests" ];
      description = ''
        More tools in the sandbox, as names in the nixpkgs that agent-sandbox pins.
        Unfree packages are refused.
      '';
    };
    setupOnSwitch = lib.mkOption {
      type = lib.types.bool;
      default = true;
      description = ''
        Run `agent-sandbox setup` during `home-manager switch` when the image or the proxy is
        out of date. That restarts the proxy, which interrupts open sandboxes.
      '';
    };
  };

  config = {
    home.packages = [ agent-sandbox ];

    # The activation script has a minimal PATH, without docker or podman. A failure, such as
    # Colima not running, is only a warning: the rest of the switch does not depend on it.
    # The Colima service may have been (re)started just before, so give it time to come up.
    home.activation.agentSandboxSetup = lib.mkIf config.agentSandboxOpts.setupOnSwitch
      (lib.hm.dag.entryAfter [ "installPackages" "setupLaunchAgents" ] ''
        agentSandboxSetup() {
          local PATH="${config.home.profileDirectory}/bin:$PATH:/usr/local/bin:/usr/bin:/bin"
          ${lib.optionalString waitForColima ''
            if [[ ! -v DRY_RUN ]]; then
              local deadline=$((SECONDS + 90))
              until docker --context "''${CONTEXT:-colima}" info >/dev/null 2>&1; do
                [[ $SECONDS -lt $deadline ]] || break
                sleep 3
              done
            fi
          ''}
          run ${lib.getExe agent-sandbox} setup --if-needed
        }
        agentSandboxSetup ||
          warnEcho "agent-sandbox is not set up. Fix the error above, then run: agent-sandbox setup"
      '');

    programs.zsh.shellAliases.sandbox = "agent-sandbox";
  };
}
