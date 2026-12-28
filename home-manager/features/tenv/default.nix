# tenv, which runs `tofu` in the OpenTofu version that a project asks for.
{ config, lib, pkgs, ... }:
let
  version = config.tenvOpts.tofuVersion;
  # latest-allowed depends on the project, so outside of one there is only the latest.
  toInstall = if version == "latest-allowed" then "latest" else version;

  # The package also has terraform, tf, terragrunt, terramate and atmos commands, which would
  # download those tools when used.
  tenv = pkgs.symlinkJoin {
    name = "tenv-tofu-${pkgs.tenv.version}";
    paths = [ pkgs.tenv ];
    postBuild = "find $out/bin -mindepth 1 ! -name tenv ! -name tofu -delete";
  };
in {
  options.tenvOpts.tofuVersion = lib.mkOption {
    type = lib.types.str;
    default = "latest-allowed";
    example = "1.11.2";
    description = ''
      OpenTofu version for projects without a version file, such as .opentofu-version. An exact
      version, a constraint such as "~> 1.10.0", "latest", or "latest-allowed": the latest one
      that required_version in the project accepts.
    '';
  };

  config = {
    home.packages = [ tenv ];

    home.sessionVariables = {
      TENV_AUTO_INSTALL = "true";
      TOFUENV_TOFU_DEFAULT_VERSION = version;
    };

    # tenv prefers versions that are installed over newer ones, so "latest" would stay at the
    # first one. Without a network, only warn.
    home.activation.tenvInstallTofu = lib.hm.dag.entryAfter [ "writeBoundary" ] ''
      run ${lib.getExe' tenv "tenv"} tofu install ${lib.escapeShellArg toInstall} ||
        warnEcho "Could not install OpenTofu ${toInstall}. Try: tenv tofu install '${toInstall}'"
    '';
  };
}
