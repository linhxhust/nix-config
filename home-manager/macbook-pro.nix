{ pkgs, config, ... }: {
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
      lima
      uv
      awscli2
      terraform
      terraform-ls
      golangci-lint
      gopls
      kubectl
      kubernetes-helm
      tflint
      zoxide
      eza
      krew
      inetutils
      pwgen
      tcptraceroute
      ansible
      markdownlint-cli
      azure-cli
      lazygit
      swiftlint
      xcodegen
      vscode
      google-cloud-sdk
      opentofu
      nodejs # includes npm
    ];
  };

  programs.home-manager.enable = true;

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
    mounts = [{ location = "~"; writable = true; }];
  };

  catppuccin = {
    enable = true;
    autoEnable = false;
    flavor = "frappe";
    tmux.enable = true;
    starship.enable = true;
    alacritty.enable = true;
  };

  fonts.fontconfig.enable = true;

  programs.direnv = {
    enable = true;
    nix-direnv.enable = true;
  };
}
