{ grimoire, lib, ... }:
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
    "Edit(hermes/skills/factory-ticket/scripts/**)"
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
    "Bash(git push *)"
    "Bash(git -* push)"
    "Bash(git -* push *)"
    "Bash(git subtree push *)"
    "Bash(git merge *)"
    "Bash(git -* merge *)"
    "Bash(gh *)"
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
    # A finished ticket becomes a pull request here and stays local elsewhere.
    # Every push stays refused in hermes.nix: the skill's open-pr.sh is the one
    # way out, and it reads this list.
    deliver_to = [ "lov3g00d/grimoire" ];
  };

  # Passed to the headless run of a ticket. Nobody watches it, so it reaches
  # no remote, no credentials and no connector.
  xdg.configFile."software-factory/ticket.json".text = builtins.toJSON {
    autoMemoryEnabled = false;
    # The user's own setting is true, which turns the JSON result of a headless
    # run into a list of events. The ticket reads it as one object.
    verbose = false;
    permissions.deny = guards ++ [
      "Read(~/.ssh/**)"
      "Read(~/.aws/**)"
      "Read(~/.kube/**)"
      "Read(**/.env)"
      "Skill(improve)"
      "mcp__*"
      "Bash(git commit *)"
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
        "Bash(claude plugin eval *--trust-plugin*)"
        "Bash(claude plugin eval *--allow-real-servers*)"
        "Bash(claude plugin eval *--publish-report*)"
        "Bash(claude plugin eval *--allow-tools*)"
      ];
    };
  };
}
