{ pkgs, lib, config, inputs, ... }:
let
  cfg = config.neovimOpts;
  toLua = lib.generators.toLua { };

  # rustaceanvim's busted integration tests fail in the nix sandbox on
  # nixpkgs 2026-11 (E95 / "Invalid 'buf'"), breaking the whole neovim build.
  # Rebuild the plugin from the lua package with checks disabled; drop this
  # once nixpkgs fixes the tests.
  rustaceanvimNoCheck = pkgs.neovimUtils.buildNeovimPlugin {
    luaAttr = pkgs.neovim-unwrapped.lua.pkgs.rustaceanvim.overrideAttrs {
      doCheck = false;
    };
  };

  # Expressions that nixd evaluates, to complete packages and options in .nix files
  nixdExprs = {
    nixpkgs = "import ${pkgs.path} { }";
  } // lib.optionalAttrs (cfg.homeConfiguration != null) {
    home_manager_options =
      ''(builtins.getFlake "path:${inputs.self.outPath}").homeConfigurations."${cfg.homeConfiguration}".options'';
  };
in {
  imports = [ ../user-configurations ];

  options.neovimOpts.homeConfiguration = lib.mkOption {
    type = lib.types.nullOr lib.types.str;
    default = null;
    example = "linhnguyen@mac-m4";
    description = ''
      The configuration in this flake whose Home Manager options nixd completes in .nix files.
    '';
  };

  config = {
    programs.neovim = {
      enable = true;
      withPython3 = false;
      withRuby = false;

      initLua = lib.mkMerge [
        # For the files below, which cannot read Nix values
        (lib.mkBefore ''
          vim.g.catppuccin_flavour = ${toLua config.catppuccin.flavor}
          vim.g.nixd_exprs = ${toLua nixdExprs}
        '')
        (builtins.readFile ./init.lua)
      ];

      extraPackages = with pkgs; [
        typescript-language-server
        lua-language-server
        nil
        nixd
        nixfmt
        fd
        (callPackage ./tofu-ls.nix { })
        opentofu # for tofu-ls, when the machine has no tofu
        tflint
        lazygit
        pyright
        ruff
        rust-analyzer
      ];

      plugins = with pkgs.vimPlugins; [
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
        rustaceanvimNoCheck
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

    xdg.configFile."nvim/lua".source = ./lua;

    programs.ripgrep.enable = true;
    programs.bat.enable = true;
  };
}
