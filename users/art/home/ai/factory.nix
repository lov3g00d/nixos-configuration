{
  config,
  grimoire,
  lib,
  ...
}:
let
  repository = "~/Projects/personal/claude-grimoire";
  qaRoot = "~/kits";

  # Forced, because links made by hand may sit at these paths and Home Manager
  # stops at a link that is not its own instead of backing it up.
  linkAll =
    from: to:
    lib.mapAttrs' (
      name: _:
      lib.nameValuePair "${to}/${name}" {
        source = "${grimoire}/${from}/${name}";
        force = true;
      }
    ) (builtins.readDir "${grimoire}/${from}");

  # What no run of the factory may do, watched or not. The relative paths are
  # the files of the factory's own repository that judge a change or hold a
  # boundary; they match in every worktree of it.
  guards = [
    "Edit(//etc/nixos/**)"
    "Edit(~/.hermes/**)"
    "Edit(~/.local/share/hermes/**)"
    "Edit(~/.claude/**)"
    "Edit(~/.agents/**)"
    "Edit(~/.config/**)"
    "Edit(users/art/home/ai/**)"
    "Edit(${qaRoot}/**)"
    "Edit(${repository}/**)"
    "Edit(.claude/**)"
    "Edit(agents/karnak.md)"
    "Edit(skills/acceptance-kit/**)"
    "Edit(skills/build/references/build-settings.json)"
    "Edit(skills/evaluate/**)"
    "Edit(skills/improve/**)"
    "Edit(skills/protocol/**)"
    "Edit(skills/run-untrusted/scripts/**)"
    "Edit(skills/run-untrusted/tests/**)"
    "Edit(hermes/skills/builder-delegation/**)"
    "Edit(hermes/skills/factory-improvement/**)"
    "Edit(hermes/skills/factory-ticket/**)"
    "Edit(hermes/skills/software-factory/**)"
    "Edit(hermes/evals/lib.sh)"
    "Edit(hermes/tests/**)"
    "Read(${qaRoot}/**)"
    "Read(~/.claude/projects/*-kits/**)"
    "Agent(karnak)"
    "Agent(grimoire:karnak)"
    "Skill(acceptance-kit)"
    "Skill(evaluate)"
    "Skill(grimoire:acceptance-kit)"
    "Skill(grimoire:evaluate)"
    "Bash(hermes *)"
    "Bash(sudo *)"
    "Bash(nixos-rebuild *)"
    "Bash(*--dangerously-skip-permissions*)"
  ];
in
{
  # Both halves of the factory come from one pinned source: the version that
  # runs is read-only and changes only when the input moves. Hermes needs each
  # skill linked as one folder, because it refuses to open a reference that
  # resolves outside the folder of its skill.
  home.file = linkAll "agents" ".claude/agents" // linkAll "skills" ".claude/skills";
  xdg.dataFile = linkAll "hermes/skills" "hermes/skills/operator";

  services.hermes-agent.settings.skills.config.factory = {
    inherit repository;
    qa_root = qaRoot;
    off_limits = [
      "/etc/nixos and every other checkout of that repository"
      "~/.hermes"
      "~/.local/share/hermes"
      "~/.claude"
      "~/.config"
    ];
  };

  # Passed to the headless run of a ticket. It commits, pushes its branch and
  # opens the pull request under approvals.md, as a session in a pane does.
  # Nobody watches it, so a merge of a pull request, a push to main, a tag and a
  # release are refused here as well. Of all connectors it reaches only the
  # memory vault, to read it.
  xdg.configFile."software-factory/ticket.json".text = builtins.toJSON {
    # Claude Code's own servers skip this list, so the deny rules name them.
    allowedMcpServers = [ { serverUrl = config.programs.mcp.servers.basic-memory.url; } ];
    # The user's own setting is true, which turns the JSON result of a headless
    # run into a list of events. The ticket reads it as one object.
    verbose = false;
    # Nobody is there to unlock 1Password: no signature, and the login of gh for
    # the user's own repositories. A push to any other fails at once, without a
    # window that asks for a password.
    env = {
      GIT_ASKPASS = "false";
      GIT_CONFIG_COUNT = "5";
      GIT_CONFIG_KEY_0 = "commit.gpgSign";
      GIT_CONFIG_VALUE_0 = "false";
      GIT_CONFIG_KEY_1 = "url.https://github.com/lov3g00d/.insteadOf";
      GIT_CONFIG_VALUE_1 = "git@github.com:lov3g00d/";
      GIT_CONFIG_KEY_2 = "credential.https://github.com/lov3g00d.helper";
      GIT_CONFIG_VALUE_2 = "!gh auth git-credential";
      GIT_CONFIG_KEY_3 = "core.sshCommand";
      GIT_CONFIG_VALUE_3 = "false";
      GIT_CONFIG_KEY_4 = "tag.gpgSign";
      GIT_CONFIG_VALUE_4 = "false";
    };
    permissions.deny = guards ++ [
      "Read(~/.ssh/**)"
      "Read(~/.aws/**)"
      "Read(~/.kube/**)"
      "Read(**/.env)"
      "Skill(improve)"
      "Edit(~/Projects/personal/memory-vault/**)"
      "mcp__claude*"
      "mcp__ide__*"
      "mcp__plugin_hm_basic-memory__bm_delete"
      "mcp__plugin_hm_basic-memory__bm_edit"
      "mcp__plugin_hm_basic-memory__bm_move"
      "mcp__plugin_hm_basic-memory__bm_project"
      "mcp__plugin_hm_basic-memory__bm_schema"
      "mcp__plugin_hm_basic-memory__bm_write"
      "Bash(git push * main*)"
      "Bash(git push *:main*)"
      "Bash(git push *heads/main*)"
      "Bash(git -* push * main*)"
      "Bash(git -* push *:main*)"
      "Bash(git -* push *heads/main*)"
      "Bash(git tag *)"
      "Bash(gh api *)"
      "Bash(gh pr merge *)"
      "Bash(gh release create *)"
      "Bash(gh repo edit *)"
      "Bash(gh secret *)"
      "Bash(gh workflow *)"
      "Bash(herdr *)"
      "Bash(kubectl *)"
      "Bash(aws *)"
      "Bash(gcloud *)"
      "Bash(az *)"
      "Bash(terraform apply *)"
      "Bash(terraform destroy *)"
      "Bash(terragrunt apply *)"
      "Bash(terragrunt destroy *)"
      "Bash(terragrunt run *)"
      "Bash(terragrunt run-all *)"
      "Bash(helm install *)"
      "Bash(helm upgrade *)"
      "Bash(helm uninstall *)"
    ];
  };

  # Passed to every pane of an improvement round and to no other.
  xdg.configFile."software-factory/improvement-round.json".text = builtins.toJSON {
    permissions = {
      allow = [
        "Bash(claude plugin eval *)"
        "Bash(hermes/tests/run-cases.sh *)"
      ];
      deny = guards ++ [
        "Edit(.github/**)"
        "Edit(AGENTS.md)"
        "Edit(tests/**)"
        "Bash(git merge *)"
        "Bash(git -* merge *)"
        "Bash(git push *)"
        "Bash(git -* push)"
        "Bash(git -* push *)"
        "Bash(git subtree push *)"
        "Bash(gh *)"
        "Bash(claude plugin eval *--trust-plugin*)"
        "Bash(claude plugin eval *--allow-real-servers*)"
        "Bash(claude plugin eval *--publish-report*)"
        "Bash(claude plugin eval *--allow-tools*)"
      ];
    };
  };
}
