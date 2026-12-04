{
  config,
  lib,
  pkgs,
  ...
}:
let
  image = "ghcr.io/basicmachines-co/basic-memory@sha256:a3d441e10bdc07fd42cff75eca019ba55e43b9747d5c3277dd8b76d5978f2891"; # 1.0.0
  port = 8765;
  url = "http://127.0.0.1:${toString port}/mcp";
  # Only wiki/ is indexed. Indexing rewrites the files it sees, and the
  # vault's raw/ sources have to stay as captured.
  vault = "${config.home.homeDirectory}/Projects/personal/memory-vault";
  notes = "${vault}/wiki";
  reviewReminder = pkgs.writeShellScript "memory-vault-review-reminder" ''
    summary=$(${vault}/scripts/report --summary)
    [ -z "$summary" ] || ${pkgs.libnotify}/bin/notify-send "Memory vault review" "$summary"
  '';
  instructions = builtins.readFile ./memory-vault.md;
  state = "${config.xdg.stateHome}/basic-memory";
  podman = "${pkgs.podman}/bin/podman";
  cid = "%t/%n.ctr-id";
in
{
  systemd.user.services.basic-memory = {
    Unit.Description = "Basic Memory MCP server";
    Service = {
      Type = "notify";
      NotifyAccess = "all";
      Environment = "PATH=/run/wrappers/bin:/run/current-system/sw/bin";
      ExecStartPre = "${pkgs.coreutils}/bin/mkdir -p ${notes} ${state}";
      # The server has no authentication. Its Host-header check only engages
      # on a loopback bind, so it shares the host network and binds 127.0.0.1
      # itself; a published port with a 0.0.0.0 bind inside accepts any Host.
      ExecStart = lib.concatStringsSep " " [
        podman
        "run"
        "--name=basic-memory"
        "--replace"
        "--rm"
        "--detach"
        "--sdnotify=conmon"
        "--cgroups=no-conmon"
        "--cidfile=${cid}"
        "--network=host"
        "--userns=keep-id:uid=1000,gid=1000"
        "--memory=2g"
        "--volume=${notes}:/app/data"
        "--volume=${state}:/home/appuser/.basic-memory"
        "--env=BASIC_MEMORY_HOME=/app/data"
        "--env=BASIC_MEMORY_CONFIG_DIR=/home/appuser/.basic-memory"
        "--env=BASIC_MEMORY_NO_PROMOS=1"
        "--env=BASIC_MEMORY_AUTO_UPDATE=false"
        # Without it every query returns its nearest notes at a high score,
        # so an agent cannot tell a match from noise.
        "--env=BASIC_MEMORY_RERANKER_ENABLED=true"
        "--env=FASTMCP_CHECK_FOR_UPDATES=off"
        image
        "basic-memory"
        "mcp"
        "--transport=streamable-http"
        "--host=127.0.0.1"
        "--port=${toString port}"
      ];
      ExecStop = "${podman} stop --ignore --time=10 --cidfile=${cid}";
      ExecStopPost = "${podman} rm --force --ignore --cidfile=${cid}";
      Restart = "on-failure";
      TimeoutStartSec = 300;
    };
    Install.WantedBy = [ "default.target" ];
  };

  systemd.user.services.memory-vault-review = {
    Unit.Description = "Memory vault review reminder";
    Service = {
      Type = "oneshot";
      Environment = "PATH=${
        lib.makeBinPath [
          pkgs.git
          pkgs.perl
        ]
      }";
      ExecStart = reviewReminder;
    };
  };

  systemd.user.timers.memory-vault-review = {
    Unit.Description = "Weekly memory vault review reminder";
    Timer = {
      OnCalendar = "Mon 10:00";
      Persistent = true;
    };
    Install.WantedBy = [ "timers.target" ];
  };

  programs.mcp = {
    enable = true;
    servers.basic-memory.url = url;
  };

  programs.claude-code = {
    enableMcpIntegration = true;
    rules.memory-vault = instructions;
  };
  programs.antigravity-cli = {
    enableMcpIntegration = true;
    context.AGENTS = instructions;
  };

  # Codex rewrites config.toml itself, so the server is merged into the
  # existing file instead of replacing it with a read-only link.
  programs.codex = {
    enableMcpIntegration = true;
    mutableSettings = true;
    context = instructions;
  };

  programs.pi-coding-agent.context = instructions;

  # pi's default exposure leaves MCP tools undeclared, so its model only
  # reaches them through a codemode script.
  home.file.".pi/agent/mcp.json".text = builtins.toJSON {
    mcpServers.basic-memory = {
      inherit url;
      exposure = "direct";
    };
  };

  # Hermes has no user-level instruction file besides SOUL.md, which holds the
  # personality. An auto-loaded skill puts the vault text in every session.
  services.hermes-agent = {
    mcpServers.basic-memory.url = url;
    settings.skills.external_dirs = [ "${config.xdg.dataHome}/hermes/skills" ];
  };

  xdg.dataFile."hermes/skills/memory-vault/SKILL.md".text = ''
    ---
    name: memory-vault
    description: How to search and write the shared memory vault served by the basic-memory MCP server
    ---

    ${instructions}

    ## Built-in memory or the vault

    Your built-in memory is for facts about you and this setup: how the user wants you to work, your own tools, and corrections to your behaviour. A fact that would help another agent, or would still be true without you, goes to the vault as a draft and not into built-in memory.
  '';
}
