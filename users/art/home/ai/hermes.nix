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

  # Hermes starts each board worker in a scope of its own, outside the service,
  # and sets no CPU limit on it. The name prefix is the only handle: half of the
  # 16 cores at most, and the desktop first when both want the same ones.
  xdg.configFile."systemd/user/hermes-worker-.scope.d/limits.conf".text = ''
    [Scope]
    CPUQuota=800%
    CPUWeight=30
  '';

  # The user on the board. The board hands a card only to a profile that exists.
  home.file.".hermes/profiles/user/config.yaml".text = ''
    gateway:
      standalone: true
  '';

  # Without a current board, /kanban looks for a card on the empty board "default".
  # The link is read-only, so `hermes kanban boards switch` fails: use --board.
  home.file.".hermes/kanban/current".text = "software-factory\n";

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
      # Unset, a restart of the gateway ends the card that is running.
      gateway.detached_workers = true;
      # Unset, the notices of the board arrive without a sound.
      display.platforms.telegram.notifications = "all";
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
        background_review.enabled = false;
      };
      # Explicit, so activation replaces any list left in the mutable
      # config.yaml. Turns Hermes starts itself already refuse pushes to the
      # default branch but not to other branches. Pushing and opening a pull
      # request are the builder's job, merging is the user's, and a builder is
      # never started with its permission checks off. A glob sees the command
      # text only. Not seen: one of these from a script, through xargs or nix,
      # under a shell alias such as tg, or typed into a Herdr pane. gh api may
      # read; the options that let it write are refused, also for a GraphQL query.
      # Refused as a side effect: git, terraform, kubectl or helm with an option
      # first and a refused word anywhere after it, terragrunt with one
      # anywhere, a dry run of these, and any command that spells one of the
      # last four strings, a prompt included.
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
        "gh api* -X*"
        "gh api* --method*"
        "gh api* -f*"
        "gh api* -F*"
        "gh api* --field*"
        "gh api* --raw-field*"
        "gh api* --input*"
        "terraform apply*"
        "terraform -* apply"
        "terraform -* apply *"
        "terraform destroy*"
        "terraform -* destroy"
        "terraform -* destroy *"
        "terragrunt apply*"
        "terragrunt * apply"
        "terragrunt * apply *"
        "terragrunt destroy*"
        "terragrunt * destroy"
        "terragrunt * destroy *"
        "kubectl apply*"
        "kubectl -* apply *"
        "kubectl delete*"
        "kubectl -* delete *"
        "helm install*"
        "helm -* install *"
        "helm upgrade*"
        "helm -* upgrade *"
        "helm uninstall*"
        "helm -* uninstall *"
        "helm delete*"
        "helm -* delete *"
        "hermes*kanban unblock*"
        "hermes*kanban --board?software-factory unblock*"
        "hermes*kanban promote*"
        "hermes*kanban --board?software-factory promote*"
        "hermes*kanban assign *"
        "hermes*kanban --board?software-factory assign*"
        "hermes*kanban reassign *"
        "hermes*kanban --board?software-factory reassign*"
        "hermes*kanban schedule*"
        "hermes*kanban --board?software-factory schedule*"
        "hermes*kanban swarm*"
        "hermes*kanban --board?software-factory swarm*"
        "hermes*kanban specify*"
        "hermes*kanban --board?software-factory specify*"
        "hermes*kanban decompose*"
        "hermes*kanban --board?software-factory decompose*"
        "hermes*kanban reopen-review*"
        "hermes*kanban --board?software-factory reopen-review*"
        "*dangerously-*"
        "*bypassPermissions*"
        "*danger-full-access*"
        "*--yolo*"
      ];
      # Moving a card out of triage or blocked is the user's go and starts a
      # worker, so the operator can do it by no route.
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
      # Triage is where the operator's own ideas wait. On, the board would
      # rewrite and start every card there within a minute, on every board.
      kanban.auto_decompose = false;
      # The default, stated because activation merges into the mutable
      # config.yaml. A finished ticket gets a reviewer session, which hands the
      # card to the profile "user" below. That one is not on this list, so the
      # board never starts it and the card waits for a person.
      kanban.review_dispatch = true;
      kanban.dispatch_profiles = [ "default" ];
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
      # Default false lets Hermes rewrite the skills under ~/.hermes/skills with
      # nothing shown first. On, every skill_manage write waits for /skills
      # approve. A plain file write to a skill is not gated.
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
}
