{
  lib,
  options,
  pkgs,
  ...
}:
{
  programs.hermes-agent.enable = true;

  systemd.user.services.hermes-agent.Service = {
    # PrivateTmp puts a user service in a user namespace where root-owned files
    # appear as nobody, so OpenSSH rejects the store-linked ~/.ssh/config.
    PrivateTmp = lib.mkForce false;
    # The unit inherits this marker from the login session beside its own short
    # PATH. With it set, a worker's login shell skips the system environment and
    # finds neither Claude Code nor grep.
    UnsetEnvironment = "__NIXOS_SET_ENVIRONMENT_DONE";
  };

  # The locked sounddevice wheel looks PortAudio up with ctypes, which finds
  # nothing on NixOS. The flake has no overlay hook, so the fix rides on the
  # workspace overlay it builds from uv2nix.
  services.hermes-agent.package = options.services.hermes-agent.package.default.override (prev: {
    uv2nix = lib.recursiveUpdate prev.uv2nix {
      lib.workspace.loadWorkspace =
        args:
        let
          workspace = prev.uv2nix.lib.workspace.loadWorkspace args;
        in
        workspace
        // {
          mkPyprojectOverlay =
            overlayArgs:
            lib.composeExtensions (workspace.mkPyprojectOverlay overlayArgs) (
              final: prev': {
                sounddevice = prev'.sounddevice.overrideAttrs (old: {
                  postInstall = (old.postInstall or "") + ''
                    substituteInPlace "$out/${final.python.sitePackages}/sounddevice.py" \
                      --replace-fail "_libname = _find_library(_libname)" \
                        "_libname = '${final.pkgs.portaudio}/lib/libportaudio.so'"
                  '';
                });
                # Voice mode starts with the interactive CLI; spoken replies stay
                # off until /voice tts. A realtime backend listens as soon as
                # voice mode is on, so it is left alone.
                hermes-agent = prev'.hermes-agent.overrideAttrs (old: {
                  postPatch = (old.postPatch or "") + ''
                    substituteInPlace hermes_cli/cli_tui_mixin.py --replace-fail \
                      '            logger.debug("wake-word startup skipped: %s", e)' \
                      '            logger.debug("wake-word startup skipped: %s", e)
                            try:
                                import sys
                                if sys.stdin.isatty() and sys.stdout.isatty() and not self._voice_realtime_config_enabled():
                                    self._enable_voice_mode()
                            except Exception as e:
                                logger.debug("voice startup skipped: %s", e)'
                  '';
                });
              }
            );
        };
    };
  });

  services.hermes-agent = {
    enable = true;
    gateway.enable = true;
    backend.mode = "dashboard";
    # The gateway starts each Kanban worker with systemd-run, which the unit's
    # PATH does not otherwise carry.
    extraPackages = [ pkgs.systemd ];
    settings = {
      model = {
        provider = "openai-codex";
        default = "gpt-6.2-sol";
      };
      # Default true lets Hermes refresh Claude Code's and Codex CLI's OAuth
      # tokens, which invalidates their own copies.
      auth.adopt_external_logins = false;
      # Unset, every side task runs on the main model. Compression and the
      # approval classifier stay there on purpose: one decides what the
      # operator remembers, the other what it may run.
      auxiliary = {
        title_generation = {
          provider = "openai-codex";
          model = "gpt-6-luna";
        };
        kanban_decomposer = {
          provider = "openai-codex";
          model = "gpt-6-luna";
        };
        triage_specifier = {
          provider = "openai-codex";
          model = "gpt-6-luna";
        };
      };
      # Explicit, so activation replaces any list left in the mutable
      # config.yaml. Turns Hermes starts itself already refuse pushes to the
      # default branch but not to other branches. Pushing and opening a pull
      # request are the builder's job, merging is the user's, and a builder is
      # never started with its permission checks off. A glob sees the command
      # text only. Not seen: a push from a script, through xargs, nix or gh
      # api, or typed into a Herdr pane. Refused as a side effect: git with a
      # global option and the bare word push anywhere after it, and any
      # command that spells one of the last four strings, a prompt included.
      approvals.deny = [
        "git push*"
        "git -* push"
        "git -* push *"
        "git subtree push*"
        "git lfs push*"
        "gh pr create*"
        "gh pr new*"
        "gh pr merge*"
        "gh -* pr create*"
        "gh -* pr new*"
        "gh -* pr merge*"
        "gh pr -* create"
        "gh pr -* create *"
        "gh pr -* new"
        "gh pr -* new *"
        "gh pr -* merge"
        "gh pr -* merge *"
        "hermes*kanban unblock*"
        "hermes*kanban --board?software-factory unblock*"
        "hermes*kanban promote*"
        "hermes*kanban --board?software-factory promote*"
        "hermes*kanban --board?software-factory assign*"
        "hermes*kanban --board?software-factory reassign*"
        "*dangerously-*"
        "*bypassPermissions*"
        "*danger-full-access*"
        "*--yolo*"
      ];
      # Moving a card out of blocked is the user's go for an improvement round
      # and starts a worker, so the operator can do it by no route.
      approvals.tools.kanban_unblock = "deny";
      # Default "auto" adds a brief in every code workspace that tells the
      # model it is a coding agent and to edit files itself, which the
      # builder-delegation skill forbids. "off" also drops the workspace
      # snapshot of branch, status and recent commits: no mode keeps one
      # without the other.
      agent.coding_context = "off";
      # Unset, the cap is derived from memory (up to 8 workers), so several
      # tickets assigned at once would drain the subscription's usage window.
      kanban.max_in_progress = 1;
      # Both are the defaults. They are stated because activation merges into
      # the mutable config.yaml, where an earlier false would otherwise stay.
      # On every board a card in triage is split into assigned child cards by
      # the decomposer model, and a card in review with a profile assigned
      # starts a reviewer run.
      kanban.auto_decompose = true;
      kanban.review_dispatch = true;
      # The module defaults this to workingDirectory, and an absolute path
      # overrides the CLI's launch directory, which breaks /diff.
      terminal.cwd = ".";
      voice.thinking_sound = false;
      tts = {
        provider = "edge";
        edge = {
          voice = "en-US-AriaNeural";
          speed = 1.15;
        };
      };
      # Default false lets the background review rewrite the skills under
      # ~/.hermes/skills with nothing shown first. On, every skill_manage write
      # waits for /skills approve. A plain file write to a skill is not gated.
      skills.write_approval = true;
      # Bundled skills that tell the operator to do the builder's work itself,
      # or to start a builder headless or with its checks off. The skill index
      # tells the model to load any skill that is partly relevant.
      skills.disabled = [
        "claude-code"
        "codex"
        "requesting-code-review"
        "simplify-code"
        "spike"
        "systematic-debugging"
        "test-driven-development"
      ];
      # The settings type replaces lists instead of joining them, so every
      # auto-loaded skill is named here, whichever file defines it.
      skills.auto_load = [
        "memory-vault"
        "builder-delegation"
      ];
    };
  };

  # Preview only: it builds the request a tier advisor would send and never
  # sends it. Outbound calls wait on a privacy review and the user's approval.
  home.packages = [
    (pkgs.writers.writePython3Bin "hermes-tier-advisor" { flakeIgnore = [ "E501" ]; } ''
      import json
      import os
      import sys

      FIELDS = {
          "files_changed": int,
          "lines_changed": int,
          "has_tests": bool,
          "reversible": bool,
          "touches_migration": bool,
          "factory_requested": bool,
          "rule_tier": int,
      }
      LIMITS = {
          "files_changed": 100000,
          "lines_changed": 10000000,
          "rule_tier": 2,
      }
      QUESTION = {
          "type": "choice",
          "instructions": "Which tier of checking fits a software change with the properties given in the state?",
          "criteria": {
              "tier_0": "Nothing is changed: read-only work or a local check",
              "tier_1": "An ordinary change with no clear signal of complexity or risk",
              "tier_2": "A change that spans several components, has an uncertain design, carries meaningful regression risk, touches security, data or something hard to undo, or for which factory mode was requested",
          },
      }


      def fail(message):
          print(f"hermes-tier-advisor: {message}", file=sys.stderr)
          sys.exit(2)


      def validate(data):
          if type(data) is not dict:
              fail("input must be a JSON object")
          unknown = sorted(set(data) - set(FIELDS))
          if unknown:
              fail("field not allowed: " + ", ".join(unknown))
          missing = sorted(set(FIELDS) - set(data))
          if missing:
              fail("field missing: " + ", ".join(missing))
          for name, kind in FIELDS.items():
              value = data[name]
              if type(value) is not kind:
                  fail(f"field has the wrong type: {name}")
              if kind is int and not 0 <= value <= LIMITS[name]:
                  fail(f"field out of range: {name}")


      def main():
          if os.environ.get("HERMES_TIER_ADVISOR") != "preview":
              print(json.dumps({"advisor": "disabled", "sent": False}))
              return
          try:
              data = json.load(sys.stdin)
          except ValueError:
              fail("input is not valid JSON")
          validate(data)
          state = {name: data[name] for name in FIELDS if name != "rule_tier"}
          preview = {
              "advisor": "preview",
              "sent": False,
              "effective_tier": data["rule_tier"],
              "endpoint": "POST https://api.typesafe.ai/v1/systemone",
              "request": {
                  "model": "jev-latest",
                  "state": state,
                  "questions": {"tier": QUESTION},
              },
          }
          print(json.dumps(preview, indent=2))


      main()
    '')
  ];

  # Each skill is linked as one folder. Linked file by file, a reference
  # resolves outside the skill's folder and Hermes refuses to open it. The
  # subfolder keeps activation from meeting the folders of the old layout,
  # which it cannot replace with a link.
  xdg.dataFile = {
    "hermes/skills/operator/builder-delegation".source = ./hermes/skills/builder-delegation;
    "hermes/skills/operator/herdr-agent-relay".source = ./hermes/skills/herdr-agent-relay;
    "hermes/skills/operator/software-factory".source = ./hermes/skills/software-factory;
  };

  # Passed to the headless run of a ticket. Nobody watches it, so it reaches
  # no remote, no credentials and no connector.
  xdg.configFile."software-factory/ticket.json".text = builtins.toJSON {
    autoMemoryEnabled = false;
    permissions.deny = [
      "Edit(//etc/nixos/**)"
      "Edit(~/.hermes/**)"
      "Edit(~/.local/share/hermes/**)"
      "Edit(~/.claude/**)"
      "Edit(~/.agents/**)"
      "Edit(~/.config/**)"
      "Edit(~/Projects/personal/claude-grimoire/**)"
      "Edit(~/kits/**)"
      "Read(~/kits/**)"
      "Read(~/.ssh/**)"
      "Read(~/.aws/**)"
      "Read(~/.kube/**)"
      "Read(**/.env)"
      "Agent(karnak)"
      "Agent(grimoire:karnak)"
      "Skill(acceptance-kit)"
      "Skill(evaluate)"
      "Skill(improve)"
      "mcp__*"
      "Bash(git commit *)"
      "Bash(git push *)"
      "Bash(git -* push)"
      "Bash(git -* push *)"
      "Bash(git merge *)"
      "Bash(git -* merge *)"
      "Bash(gh *)"
      "Bash(hermes *)"
      "Bash(herdr *)"
      "Bash(sudo *)"
      "Bash(nixos-rebuild *)"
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
      "Bash(*--dangerously-skip-permissions*)"
    ];
  };

  # Passed to every pane of an improvement round and to no other. It keeps the
  # session off the live toolkit, the operator's setup and its own guards.
  xdg.configFile."software-factory/improvement-round.json".text = builtins.toJSON {
    permissions = {
      allow = [ "Bash(claude plugin eval *)" ];
      deny = [
        "Edit(//etc/nixos/**)"
        "Edit(~/.hermes/**)"
        "Edit(~/.local/share/hermes/**)"
        "Edit(~/.claude/**)"
        "Edit(~/.agents/**)"
        "Edit(~/.config/**)"
        "Edit(~/kits/**)"
        "Edit(~/Projects/personal/claude-grimoire/**)"
        "Edit(~/Projects/personal/claude-grimoire-department/**)"
        "Edit(skills/improve/**)"
        "Edit(skills/evaluate/**)"
        "Edit(skills/acceptance-kit/**)"
        "Edit(skills/protocol/**)"
        "Edit(skills/build/references/build-settings.json)"
        "Edit(agents/karnak.md)"
        "Read(~/kits/**)"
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
        "Bash(claude plugin eval *--trust-plugin*)"
        "Bash(claude plugin eval *--allow-real-servers*)"
        "Bash(claude plugin eval *--publish-report*)"
        "Bash(claude plugin eval *--allow-tools*)"
        "Bash(*--dangerously-skip-permissions*)"
      ];
    };
  };
}
