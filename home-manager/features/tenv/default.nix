# tenv, which runs `tofu` in the OpenTofu version that a project asks for.
{ config, lib, pkgs, ... }:
let
  version = config.tenvOpts.tofuVersion;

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
      that required_version in the project accepts. tenv prefers versions that are installed, and
      only downloads one when none of them fits.
    '';
  };

  config = {
    home.packages = [ tenv ];

    home.sessionVariables = {
      TENV_AUTO_INSTALL = "true";
      TOFUENV_TOFU_DEFAULT_VERSION = version;
    };
  };
}
