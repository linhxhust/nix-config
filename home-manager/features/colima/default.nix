# Colima, the VM that runs docker containers on macOS, started at login.
{ config, lib, pkgs, ... }:
let
  opts = config.colimaOpts;
  profile = config.services.colima.profiles.default;

  # Where a mount ends up in the VM, in a form that can be compared.
  target = mount:
    let
      path = if mount.mountPoint != null then mount.mountPoint else mount.location;
      absolute = if path == "~" || lib.hasPrefix "~/" path then
        config.home.homeDirectory + lib.removePrefix "~" path
      else
        path;
    in lib.removeSuffix "/" absolute + "/";
  targets = map target opts.mounts;
  overlaps = lib.concatLists (lib.imap1 (i: a:
    map (b: "${a} and ${b}")
      (lib.filter (b: lib.hasPrefix a b || lib.hasPrefix b a) (lib.drop i targets))) targets);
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
    mounts = lib.mkOption {
      type = lib.types.listOf (lib.types.submodule {
        options = {
          location = lib.mkOption {
            type = lib.types.str;
            example = "~/Workspace";
            description = "Directory on the Mac, absolute or starting with ~/.";
          };
          mountPoint = lib.mkOption {
            type = lib.types.nullOr lib.types.str;
            default = null;
            description = "Path in the VM, by default the same as on the Mac.";
          };
          writable = lib.mkOption {
            type = lib.types.bool;
            default = false;
            description = "Whether containers can write to it.";
          };
        };
      });
      default = [{ location = "~"; writable = true; }];
      example = [
        { location = "~/Workspace"; writable = true; }
        { location = "~/Documents/reference"; }
      ];
      description = ''
        Directories of the Mac that containers can use, instead of those in colima.yaml. They
        cannot overlap, so ~ cannot be combined with a read-only directory inside it.
      '';
    };
    vmType = lib.mkOption {
      type = lib.types.enum [ "vz" "qemu" ];
      default = "vz";
      description = ''
        Hypervisor, where vz is the one of macOS. Colima ignores a change for an existing VM.
      '';
    };
    mountType = lib.mkOption {
      type = lib.types.enum [ "virtiofs" "sshfs" "9p" ];
      default = "virtiofs";
      description = ''
        How mounts are shared: virtiofs only with vz, 9p only with qemu, sshfs with both.
        Colima ignores a change for an existing VM.
      '';
    };
    rosetta = lib.mkOption {
      type = lib.types.bool;
      default = false;
      description = ''
        Run amd64 images with Rosetta, which is faster than qemu. Only with vz, and Rosetta has
        to be installed on the Mac: softwareupdate --install-rosetta
      '';
    };
    kubernetes = lib.mkOption {
      type = lib.types.bool;
      default = false;
      description = "Run a Kubernetes cluster (k3s) in the VM.";
    };
    startAtLogin = lib.mkOption {
      type = lib.types.bool;
      default = true;
      description = "Keep the VM running as a service. Otherwise, start it with colima start.";
    };
    extraSettings = lib.mkOption {
      type = (pkgs.formats.yaml { }).type;
      default = { };
      example = { docker.registry-mirrors = [ "https://mirror.example.com" ]; };
      description = ''
        Any other setting of colima.yaml, see `colima template`. Overrides the options above.
      '';
    };
  };

  config = lib.mkIf pkgs.stdenv.hostPlatform.isDarwin {
    # Colima would only fail to start, with the reason in its log.
    assertions = [
      {
        assertion = lib.all (lib.hasPrefix "/") targets;
        message = "colimaOpts.mounts: paths must be absolute or start with ~/.";
      }
      {
        assertion = overlaps == [ ];
        message = "colimaOpts.mounts: these overlap, which Colima does not support: "
          + lib.concatStringsSep ", " overlaps;
      }
      {
        assertion = (opts.mountType == "virtiofs" -> opts.vmType == "vz")
          && (opts.mountType == "9p" -> opts.vmType == "qemu");
        message = "colimaOpts: mountType ${opts.mountType} does not work with vmType ${opts.vmType}.";
      }
      {
        assertion = opts.rosetta -> opts.vmType == "vz";
        message = "colimaOpts: rosetta needs vmType vz.";
      }
    ];

    home.packages = [ pkgs.docker ];

    services.colima = {
      enable = true;
      profiles.default = {
        isActive = true;
        isService = opts.startAtLogin;
        logFile = "${config.home.homeDirectory}/Library/Logs/colima.log";
        # Merged into ~/.colima/default/colima.yaml, so that other settings in it are kept.
        mutableSettings = true;
        # Colima ignores the whole file without `runtime`, reads a missing number as 0, and
        # mounts nothing without `mounts`.
        settings = lib.recursiveUpdate {
          inherit (opts) cpu memory disk vmType mountType rosetta;
          kubernetes.enabled = opts.kubernetes;
          mounts = map (lib.filterAttrs (_: value: value != null)) opts.mounts;
          runtime = "docker";
          arch = "host";
          # Causes random "Permission denied" errors in containers:
          # https://github.com/abiosoft/colima/issues/1258
          mountInotify = false;
          network.dnsHosts."host.docker.internal" = "host.lima.internal";
        } opts.extraSettings;
      };
    };

    # Home Manager does not order these two itself, and the VM must not start, or restart,
    # before its settings are written.
    home.activation.colimaSettingsBeforeStart = lib.hm.dag.entryBetween
      [ "setupLaunchAgents" ] [ "colima-defaultMutableSettings" ] "";

    launchd.agents.colima-default = lib.mkIf opts.startAtLogin {
      # The plist does not change with the settings, so restart the VM for those.
      restartTriggers = [ (builtins.toJSON profile.settings) ];
      # Time to shut the VM down before launchd kills it.
      config.ExitTimeOut = 60;
    };
  };
}
