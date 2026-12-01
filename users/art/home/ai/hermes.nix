{
  config,
  lib,
  pkgs,
  ...
}:
let
  inherit (config.services.hermes-agent) settings;
  engineer = (pkgs.formats.yaml { }).generate "hermes-engineer.yaml" {
    inherit (settings) model;
    skills.auto_load = [ "claude-code" ];
    mcp_servers = settings.mcp_servers or { };
  };
  vaultBlock = pkgs.writeShellScript "hermes-vault-block" ''
    set -eu
    export PATH=${
      lib.makeBinPath [
        pkgs.coreutils
        pkgs.gnused
      ]
    }
    soul=$1
    tmp=$(mktemp "$soul.XXXXXX")
    {
      printf '%s\n\n' "$(sed '/^<!-- memory-vault:begin -->$/,/^<!-- memory-vault:end -->$/d' "$soul")"
      printf '<!-- memory-vault:begin -->\n'
      cat ${./memory-vault.md}
      printf '<!-- memory-vault:end -->\n'
    } >"$tmp"
    chmod --reference="$soul" "$tmp"
    mv "$tmp" "$soul"
  '';
in
{
  programs.hermes-agent.enable = true;

  services.hermes-agent = {
    enable = true;
    settings = {
      model = {
        provider = "openai-codex";
        default = "gpt-6.2-sol";
      };
      # Default true lets Hermes refresh Claude Code's and Codex CLI's OAuth
      # tokens, which invalidates their own copies.
      auth.adopt_external_logins = false;
    };
  };

  # The Hermes module only manages the default profile. Named profiles keep a
  # config Hermes writes to, so the declared keys are merged in rather than
  # linked. `hermes profile create engineer` has to have run once.
  home.activation.hermesEngineerProfile = lib.hm.dag.entryAfter [ "writeBoundary" ] ''
    profile="$HOME/.hermes/profiles/engineer"
    if [ -d "$profile" ]; then
      run ${pkgs.yq-go}/bin/yq -i '. *= load("${engineer}")' "$profile/config.yaml"
    fi
  '';

  # SOUL.md is the only instruction file Hermes loads whatever the working
  # directory, and each profile has its own. The vault block is replaced in
  # place so the personality text around it stays the user's.
  home.activation.hermesVaultInstructions = lib.hm.dag.entryAfter [ "writeBoundary" ] ''
    for soul in "$HOME/.hermes/SOUL.md" "$HOME/.hermes/profiles/engineer/SOUL.md"; do
      if [ -f "$soul" ]; then
        run ${vaultBlock} "$soul"
      fi
    done
  '';
}
