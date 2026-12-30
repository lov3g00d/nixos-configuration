{ pkgs, ... }: {
  programs.zsh = {
    enable = true;
    enableCompletion = true;
    autosuggestion.enable = true;
    syntaxHighlighting.enable = true;
    history = {
      size = 1000000000;
      save = 1000000000;
      ignoreAllDups = true;
      findNoDups = true;
    };
    plugins = [
      {
        name = "zsh-vi-mode";
        src = pkgs.zsh-vi-mode;
        file = "share/zsh-vi-mode/zsh-vi-mode.plugin.zsh";
      }
    ];
    shellAliases = {
      ls = "eza --icons=auto";
      ll = "eza -l --icons=auto";
      la = "eza -la --icons=auto";
      k = "kubectl";
      tf = "terraform";
      tg = "terragrunt";
      lg = "lazygit";
      rebuild = "git -C /etc/nixos diff origin/main; nh os switch /etc/nixos -U grimoire --commit-lock-file --ask && git -C /etc/nixos diff --exit-code --stat HEAD && git -C /etc/nixos push && \"$(readlink -f ~/.local/share/hermes/skills/operator/factory-ticket)/../../tests/check.sh\"";
      update = "cd /etc/nixos && nix flake update && nh os switch /etc/nixos";
    };
    initContent = ''
      # Array form composes with other plugins and survives later redefinitions;
      # the function form (zvm_after_init() { ... }) gets clobbered by anything
      # sourced after this point in .zshrc.
      zvm_after_init_commands+=('eval "$(atuin init zsh --disable-up-arrow)"')
    '';
  };

  programs.starship = {
    enable = true;
    settings = {
      add_newline = true;
      character = {
        success_symbol = "[➜](bold green)";
        error_symbol = "[➜](bold red)";
      };
      directory = {
        truncation_length = 3;
        truncate_to_repo = true;
      };
      gcloud = {
        format = "on [$symbol$project]($style) ";
      };
    };
  };

  programs.direnv = {
    enable = true;
    enableZshIntegration = true;
    nix-direnv.enable = true;
    silent = true;
  };

  programs.atuin = {
    enable = true;
    enableZshIntegration = false;
    daemon.enable = true;
    settings = {
      auto_sync = false;
      search_mode = "fuzzy";
      filter_mode = "global";
      style = "compact";
      inline_height = 20;
      show_preview = true;
      enter_accept = true;
    };
  };

  programs.zoxide = {
    enable = true;
    enableZshIntegration = true;
  };

  programs.bat.enable = true;
  programs.btop.enable = true;
  programs.k9s.enable = true;
  programs.lazygit.enable = true;
  programs.eza = {
    enable = true;
    enableZshIntegration = false;
  };
  # Ctrl-R belongs to atuin.
  programs.fzf = {
    enable = true;
    enableZshIntegration = false;
  };

  programs.nix-index = {
    enable = true;
    enableZshIntegration = true;
  };
  programs.nix-index-database.comma.enable = true;

  programs.yazi = {
    enable = true;
    enableZshIntegration = true;
    shellWrapperName = "y";
    settings.mgr = {
      show_hidden = true;
      sort_by = "natural";
      sort_dir_first = true;
      linemode = "size";
    };
  };
}
