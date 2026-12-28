# Colima, the VM that runs docker containers on macOS, started at login.
{ config, lib, pkgs, ... }:
let
  opts = config.colimaOpts;
  profile = config.services.colima.profiles.default;
in {
  options.colimaOpts = {
    cpu = lib.mkOption {
      type = lib.types.ints.positive;
      default = 4;
      description = "Number of CPUs of the VM.";
    };
    memory = lib.mkOption {
      type = lib.types.ints.positive;
      default = 8;
      description = "Memory of the VM in GiB. agent-sandbox needs at least 4.";
    };
    disk = lib.mkOption {
      type = lib.types.ints.positive;
      default = 100;
      description = ''
        Disk for container data in GiB. It can grow later, but not shrink: Colima ignores a
        smaller value.
      '';
    };
  };

  config = lib.mkIf pkgs.stdenv.hostPlatform.isDarwin {
    home.packages = [ pkgs.docker ];

    services.colima = {
      enable = true;
      profiles.default = {
        isActive = true;
        isService = true;
        logFile = "${config.home.homeDirectory}/Library/Logs/colima.log";
        # Merged into ~/.colima/default/colima.yaml, so that other settings in it, such as
        # mounts, are kept.
        mutableSettings = true;
        # Colima ignores the whole file without `runtime`, and reads a missing number as 0.
        settings = {
          inherit (opts) cpu memory disk;
          runtime = "docker";
          arch = "host";
          # Causes random "Permission denied" errors in containers:
          # https://github.com/abiosoft/colima/issues/1258
          mountInotify = false;
          network.dnsHosts."host.docker.internal" = "host.lima.internal";
        };
      };
    };

    # Home Manager does not order these two itself, and the VM must not start, or restart,
    # before its settings are written.
    home.activation.colimaSettingsBeforeStart = lib.hm.dag.entryBetween
      [ "setupLaunchAgents" ] [ "colima-defaultMutableSettings" ] "";

    launchd.agents.colima-default = {
      # The plist does not change with the settings, so restart the VM for those.
      restartTriggers = [ (builtins.toJSON profile.settings) ];
      # Time to shut the VM down before launchd kills it.
      config.ExitTimeOut = 60;
    };
  };
}
