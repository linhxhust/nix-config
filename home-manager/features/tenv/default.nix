# tenv, which runs `tofu` and `terraform` in the version that a project asks for.
#
# It has its own `tofu` and `terraform` commands, so the opentofu and terraform packages cannot
# be installed next to it.
{ config, lib, pkgs, ... }:
let
  opts = config.tenvOpts;
  versionOption = tool: lib.mkOption {
    type = lib.types.str;
    default = "latest-allowed";
    example = "1.11.2";
    description = ''
      ${tool} version for projects without a version file, such as .opentofu-version or
      .terraform-version. An exact version, a constraint such as "~> 1.10.0", "latest", or
      "latest-allowed": the latest one that required_version in the project accepts.
    '';
  };
  # latest-allowed depends on the project, so outside of one there is only the latest.
  toInstall = if opts.tofuVersion == "latest-allowed" then "latest" else opts.tofuVersion;
in {
  options.tenvOpts = {
    tofuVersion = versionOption "OpenTofu";
    terraformVersion = versionOption "Terraform";
  };

  config = {
    home.packages = [ pkgs.tenv ];

    home.sessionVariables = {
      TENV_AUTO_INSTALL = "true";
      TOFUENV_TOFU_DEFAULT_VERSION = opts.tofuVersion;
      TFENV_TERRAFORM_DEFAULT_VERSION = opts.terraformVersion;
    };

    # tenv prefers versions that are installed over newer ones, so "latest" would stay at the
    # first one. Without a network, only warn.
    home.activation.tenvInstallTofu = lib.hm.dag.entryAfter [ "writeBoundary" ] ''
      run ${lib.getExe' pkgs.tenv "tenv"} tofu install ${lib.escapeShellArg toInstall} ||
        warnEcho "Could not install OpenTofu ${toInstall}. Try: tenv tofu install '${toInstall}'"
    '';
  };
}
