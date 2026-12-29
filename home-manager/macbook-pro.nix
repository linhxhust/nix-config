{ pkgs, lib, config, ... }: {
  imports = [
    ./features/alacritty
    ./features/git
    ./features/tmux
    ./features/zsh
    ./features/neovim
    ./features/go
    ./features/rust
    ./features/nushell
    ./features/user-configurations
    ./features/agent-sandbox
    ./features/colima
    ./features/tenv
    # ./features/omniwm
  ];

  nixpkgs.config = {
    allowUnfree = true;
    allowUnfreePredicate = (_: true);
  };

  home = {
    username = "linhnguyen";
    homeDirectory = "/Users/linhnguyen";
    stateVersion = "23.05";
    packages = with pkgs; [
      nerd-fonts.inconsolata
      nerd-fonts.fira-code
      nerd-fonts.droid-sans-mono
      nerd-fonts.jetbrains-mono
      nerd-fonts.iosevka
      hadolint
      uv
      awscli2
      terraform-ls
      golangci-lint
      gopls
      kubectl
      kubectx # includes kubens
      fzf # kubectx and kubens use it to pick from a list
      kubernetes-helm
      tflint
      zoxide
      eza
      krew
      jq
      yq-go
      inetutils
      pwgen
      tcptraceroute
      markdownlint-cli
      lazygit
      vscode
      google-cloud-sdk
      nodejs # includes npm
    ];
  };

  programs.home-manager.enable = true;

  # Without a name, these pick from a list. The other machines do not have kubectx.
  programs.zsh.shellAliases = {
    kcu = lib.mkForce "kubectx";
    kns = "kubens";
  };

  userConf = {
    terminalFontSize = 14.0;
    gitFolderConfigs = {
      "/Users/linhnguyen/Workspace/apac/" = "/Users/linhnguyen/Workspace/apac/.gitconfig";
      "/Users/linhnguyen/Workspace/usa/" = "/Users/linhnguyen/Workspace/usa/.gitconfig";
    };
    shellProgram = "${pkgs.zsh}/bin/zsh";
  };

  tmuxOpts.shell = config.userConf.shellProgram;

  colimaOpts = {
    cpu = 4;
    memory = 8;
    disk = 100;
    mounts = [{ location = "~/Workspace/agent"; writable = true; }];
  };

  neovimOpts.homeConfiguration = "linhnguyen@mac-m4";

  catppuccin = {
    enable = true;
    autoEnable = false;
    flavor = "frappe";
    tmux.enable = true;
    starship.enable = true;
    alacritty.enable = true;
  };

  fonts.fontconfig.enable = true;

  # Real copies of the apps, which Spotlight and the Dock can use, unlike links to the store.
  # This is only the default from stateVersion 25.11 on.
  targets.darwin = {
    linkApps.enable = false;
    copyApps.enable = true;
  };

  # The `assume` command, to switch between AWS profiles
  programs.granted.enable = true;

  programs.direnv = {
    enable = true;
    nix-direnv.enable = true;
  };
}
