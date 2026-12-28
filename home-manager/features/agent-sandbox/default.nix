# The `agent-sandbox` command, from https://github.com/linhxhust/agent-sandbox.
#
# Its allowed domains and tools are set in config.nix of that repo. It needs a container
# engine: Colima and docker on macOS, rootless podman on Linux.
{ inputs, pkgs, ... }: {
  home.packages = [
    inputs.agent-sandbox.packages.${pkgs.stdenv.hostPlatform.system}.default
  ];

  programs.zsh.shellAliases.sandbox = "agent-sandbox";
}
