{ pkgs, config, inputs, ... }:
let
  palette = config.catppuccin.flavor;
  nixCatsUtils = import inputs.nixCats;
  luaPath = ./.;

  # rustaceanvim's busted integration tests fail in the nix sandbox on
  # nixpkgs 2026-11 (E95 / "Invalid 'buf'"), breaking the whole neovim build.
  # Rebuild the plugin from the lua package with checks disabled; drop this
  # once nixpkgs fixes the tests.
  rustaceanvimNoCheck = pkgs: pkgs.neovimUtils.buildNeovimPlugin {
    luaAttr = pkgs.neovim-unwrapped.lua.pkgs.rustaceanvim.overrideAttrs {
      doCheck = false;
    };
  };

  categoryDefinitions = { pkgs, ... }: {
    lspsAndRuntimeDeps = {
      general = with pkgs; [
        typescript-language-server
        lua-language-server
        nil
        nixd
        nixfmt
        fd
        (callPackage ./tofu-ls.nix { })
        opentofu # for tofu-ls, when the machine has no tofu
        lazygit
        pyright
        ruff
        rust-analyzer
      ];
    };

    startupPlugins = {
      general = with pkgs.vimPlugins; [
        catppuccin-nvim
        nvim-web-devicons
        bufferline-nvim
        fidget-nvim
        vim-peekaboo
        vim-better-whitespace
        nvim-treesitter-endwise
        vim-fugitive
        vim-nix
        vim-sleuth
        undotree
        (nvim-treesitter.withPlugins (p: [
          p.tree-sitter-nix
          p.tree-sitter-go
          p.tree-sitter-rust
          p.tree-sitter-nu
          p.tree-sitter-lua
          p.tree-sitter-json
          p.tree-sitter-yaml
          p.tree-sitter-toml
          p.tree-sitter-html
          p.tree-sitter-javascript
          p.tree-sitter-typescript
          p.tree-sitter-tsx
          p.tree-sitter-hcl
          p.tree-sitter-python
        ]))
        nvim-treesitter-textobjects

        nvim-lspconfig
        lspkind-nvim
        (rustaceanvimNoCheck pkgs)
        crates-nvim
        treesj

        nvim-nio

        trouble-nvim
        lazydev-nvim

        blink-cmp
        luasnip

        oil-nvim
        which-key-nvim
        snacks-nvim
        neoscroll-nvim
        smear-cursor-nvim

        plenary-nvim
        lazygit-nvim
      ];
    };

    optionalPlugins = {
      general = [];
    };
  };

  packageDefinitions = {
    nvim = { pkgs, ... }: {
      settings = {
        wrapRc = true;
      };
      categories = {
        general = true;
      };
      extra = {
        catppuccin_flavour = palette;
        nixdExtras = {
          nixpkgs = ''import ${pkgs.path} {}'';
          nixos_options = ''(builtins.getFlake "path:${builtins.toString inputs.self.outPath}").nixosConfigurations.configname.options'';
          home_manager_options = ''(builtins.getFlake "path:${builtins.toString inputs.self.outPath}").homeConfigurations.configname.options'';
        };
      };
    };
  };

  defaultPackageName = "nvim";

  neovimPackage = nixCatsUtils.baseBuilder luaPath { inherit pkgs; } categoryDefinitions packageDefinitions defaultPackageName;
in {
  imports = [ ../user-configurations ];

  home.packages = [
    neovimPackage
  ];

  # Symlink config for live reload (wrapRc = false)
  # Use mkOutOfStoreSymlink to point directly to repo files, not nix store copies
  # xdg.configFile."nvim/init.lua".source = config.lib.file.mkOutOfStoreSymlink "/Users/unreal/nix-config/home-manager/features/neovim/init.lua";
  # xdg.configFile."nvim/lua".source = config.lib.file.mkOutOfStoreSymlink "/Users/unreal/nix-config/home-manager/features/neovim/lua";

  programs.ripgrep.enable = true;
  programs.bat.enable = true;
}
