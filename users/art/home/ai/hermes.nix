{ lib, pkgs, ... }:
{
  programs.hermes-agent.enable = true;

  # PrivateTmp puts a user service in a user namespace where root-owned files
  # appear as nobody, so OpenSSH rejects the store-linked ~/.ssh/config.
  systemd.user.services.hermes-agent.Service.PrivateTmp = lib.mkForce false;

  services.hermes-agent = {
    enable = true;
    gateway.enable = true;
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
      # Explicit, so activation replaces any list left in the mutable
      # config.yaml.
      approvals.deny = [ ];
      # Unset, the cap is derived from memory (up to 8 workers), so several
      # tickets assigned at once would drain the subscription's usage window.
      kanban.max_in_progress = 1;
      # The module defaults this to workingDirectory, and an absolute path
      # overrides the CLI's launch directory, which breaks /diff.
      terminal.cwd = ".";
      # The settings type replaces lists instead of joining them, so every
      # auto-loaded skill is named here, whichever file defines it.
      skills.auto_load = [
        "memory-vault"
        "builder-delegation"
      ];
    };
  };

  xdg.dataFile."hermes/skills/herdr-agent-relay/SKILL.md".text = ''
    ---
    name: herdr-agent-relay
    description: Prompt, open or resume a coding agent session in Herdr.
    ---

    # Herdr agent relay

    ## When to use

    The user asks you to pass a prompt to a coding agent, open an interactive agent session, or resume an earlier agent conversation. Herdr is the terminal workspace manager those sessions live in. Use it, not tmux.

    ## Agents

    | Agent | Herdr kind | Continue the latest | Resume by ID | Fork |
    |---|---|---|---|---|
    | Claude Code | `claude` | `--continue` | `--resume <id>` | add `--fork-session` |
    | Codex | `codex` | `resume --last` | `resume <id>` | `fork <id>` or `fork --last` |
    | pi | `pi` | `--continue` | `--session <id>` | `--fork <id>` |
    | Antigravity | `agy` | `--continue` | `--conversation <id>` | none |

    These are the arguments of each agent's own command. "Latest" means the most recent conversation for the directory the agent starts in. Check `<command> --help` before relying on a flag after an upgrade.

    ## Resolve the session

    Herdr runs one server per named session, and the user keeps one per client or area of work. Your terminal does not carry your pane's environment, so an unqualified `herdr` command reaches the `default` session whichever one you are in. Resolve the session first, then name it on every `herdr` command for the task as `herdr --session <session>`, reads and prompts included. Only `herdr session list` takes no session.

    Take the first rule that applies:

    1. A session the user names is the only one to use, once `herdr session list --json` shows it running.
    2. A session the user has already tied to this repository, in this conversation or in that repository's project instructions.
    3. The one running session that has an agent in the repository. Take the sessions from `herdr session list --json` and list the agents of each running one with `herdr --session <session> agent list`. Your own pane, a `hermes` agent whose `cwd` is your working directory, counts when it matches the target, even with no builder there yet. Never infer a session from its name or path, and never start a stopped one.
    4. With a match in several sessions or in none, the scope is unresolved. Ask which session, and start nothing until answered.

    - An agent matches when its `cwd` and the target resolve to the same `git -C <path> rev-parse --show-toplevel` or, outside a repository, are the same directory. A parent folder or a sibling checkout does not match. "Repository" below means that root or that directory.
    - A failed `herdr` command, a named or tied session that is not running, or a repository root you cannot verify means discovery is unavailable. That is not a confirmed absence of agents and not grounds for a headless run: report it and ask.

    ## Find the agent

    - List the agents of the resolved session with `herdr --session <session> agent list`. Each entry has its kind in `agent`, its state in `agent_status` and its directory in `cwd`. Targets are a pane ID such as `w1:p1` or a unique agent name. Parse IDs from the JSON, never from examples or sidebar order.
    - Route only to a project or named agent the request identifies. A repository name is enough when exactly one agent of the requested kind matches that checkout. When the request names no kind and one agent of any kind matches, use it. With several candidates, ask which one. Never route by the focused or last-used pane, and never to your own pane.
    - Confirm the target with `herdr --session <session> agent get <target>`: the agent kind, its working directory and its status.

    ## Prompt a running agent

    1. Read the pane first: `herdr --session <session> agent read <target> --source visible`. Send only when the status is `idle` or `done`, the repository matches, and the composer is visible and empty or holds only a suggestion (see below). An idle agent can still hold a draft in its composer. If the agent is `working`, `blocked` or `unknown`, a draft is present, or the composer is not clearly visible, leave the pane alone and ask the user.

       Text in the composer is not always a draft. Claude Code shows a suggested next prompt there as dimmed placeholder text, which disappears when anything is typed. When the composer is not empty, read it again with the styling made visible, because your terminal tool strips raw escape codes:

       ```
       herdr --session <session> agent read <target> --source visible --format ansi | cat -v | tail -n 6
       ```

       On the composer line, text that follows `^[[2m` (the dim attribute) is a suggestion and does not block you; text without it is the user's draft. Never submit a suggestion as if the user had written it.
    2. Submit with a Herdr timeout in milliseconds that ends before the terminal call's own. The terminal tool runs a call in the foreground for at most 600 seconds, so set that and give Herdr less:

       ```
       herdr --session <session> agent prompt <target> "<text>" --wait --timeout 570000
       ```

       Without `--timeout` the wait has no end once the agent starts working. For an inspection request, tell the agent in the prompt to change nothing.
    3. Read the reply as plain text and separate the agent's answer from the composer:

       ```
       herdr --session <session> agent read <target> --source recent-unwrapped --lines <N>
       ```

       If a larger read still does not show the whole reply, ask the agent to write it as Markdown in a temporary directory and answer with the path, then read that file. This is a fallback, not the first request.
    4. On `timeout`, `agent_prompt_stalled` or any unclear result, inspect with `agent get` and `agent read` before doing anything else. The prompt may have been delivered, and sending it again duplicates the work. Until a read shows it did not arrive, do not send it again: not to this pane, not to another agent, not headless. If the agent is still `working`, the prompt arrived: wait again with `herdr --session <session> agent wait <target> --timeout 570000`.
    5. `agent_blocked` means a permission or question dialog is waiting. It is the user's to answer.
    6. Before relaying claims about a repository's state, confirm the staged, unstaged and untracked facts with read-only Git in that checkout.

    ## Open a new session

    When the user asks for one, or when the session is resolved and no agent of the requested kind is in the repository. Say which pane you opened.

    1. Pick the workspace: the one the user names, otherwise the one an agent in that repository already uses, your own pane included. Create a tab there without taking focus:

       ```
       herdr --session <session> tab create --workspace <workspace_id> --cwd <repository> --no-focus
       ```

       With neither, the project gets its own workspace, labelled with the repository's name. Reuse one with that label from `herdr --session <session> workspace list`, or create it:

       ```
       herdr --session <session> workspace create --cwd <repository> --label <name> --no-focus
       ```

       Either command returns the pane ID in `.result.root_pane.pane_id`.

    2. Start the agent in that pane. The command returns once the agent is ready for input, and the agent's own arguments go after `--`. `<name>` is lowercase letters, digits, `-` or `_`, starts with a letter, is at most 32 characters and is unique among live agents. `agent_not_ready` means a startup dialog is waiting, and it is the user's to answer:

       ```
       herdr --session <session> agent start <name> --kind <kind> --pane <pane_id> -- <agent-args>
       ```

    3. To carry an earlier conversation forward, pass the arguments from the table. Fork when the source conversation must stay as it is; Antigravity has no fork, so say that continuing will add to the original. A fork copies the conversation, not the repository.

    ## Never

    - Clear a draft or answer a permission prompt on the user's behalf.
    - Stop a Herdr server, or close a pane, tab or workspace you did not create.
  '';

  xdg.dataFile."hermes/skills/builder-delegation/SKILL.md".text = ''
    ---
    name: builder-delegation
    description: Use when asked to build or change code, run any command that changes something (apply, deploy, push, merge, delete, migrate, install, restart), investigate a problem in a codebase or system, or do deep research. A builder agent does the work; you scope it, review it and verify it.
    ---

    # Builder delegation

    You are the operator, and the builder is the brain: it does the heavy thinking, the building and every change. Your craft is driving it well. You advise the user, scope the work, write the prompt that gets the right result, review what comes back and verify it by the shortest check that settles the question. For changes you are the user's interface to the builder, not a second pair of hands.

    ## When to use

    In a session the user is present in, hand these to a builder:

    - **Build**: writing or changing code, configuration or infrastructure definitions in a repository.
    - **Change**: running any command that alters state, on this machine or a remote system, whatever the tool.
    - **Investigate**: finding the cause of a failure, tracing how something works, auditing a codebase or a system.
    - **Research**: a question that needs many sources read and weighed.

    Keep these yourself: a quick lookup, reading one file, a status check, monitoring, the review of the builder's work, and your own state (memory, notes, your schedule, replies to the user).

    Your own terminal is for read-only commands. Before you run one, ask whether it could alter anything beyond your own state: files in a repository, a system service, a remote resource, shared history. If it could, or you are not sure, it is the builder's to run. Starting or prompting a builder, and running a project's tests and linters, are the exceptions. Tests of code the user has not vetted are the builder's to run.

    Other skills describe how a task is done, not who does it. Where one tells you to edit, commit, push, install or apply, that step is the builder's.

    In cron jobs, Kanban workers and any other unattended run, do read-only work yourself and leave every build and every change for a session the user is present in. Ticket comments and vault drafts under the vault rules are not changes.

    ## Shape of each kind

    - **Build** is a loop you run until only the user's review is left. Before the first prompt, ask the user about any open choice that changes what gets built, with the default you would take and why. A question that goes unanswered is not an answer: stop and wait. For the rest take the conventional default, mark it as an assumption in the brief and list the assumptions in your report. Then do not ask for sign-off between steps: the builder plans without changing anything, you review the plan against the request, the builder implements without committing, you review the diff and run the tests that cover it, and findings that would fail a test, break something or go beyond the request go back to the builder, each with its file and line. Anything else is a note in your report, not another round. Then report what changed, what you checked and what is left for the user to decide. A choice the request does not settle, including a question the builder asks about what the user wants, still goes to the user. After two rounds of findings on the same plan or diff, whether you disagree or the fix has not held, stop and put the state to the user. For a change of a few lines in one file, skip the plan.
    - **Investigate** and **Research** are read-only. Send one prompt that states the question, says "change nothing", and asks for findings with their evidence: the commands run and their output, file paths with line numbers, or sources with links. Headless, use the plan command. Before you relay a conclusion, check the claims it rests on yourself with read-only commands, and say which ones you checked.
    - **Change** is prepared, approved and run in three separate steps:
      1. The builder prepares the exact command, what it will alter and its rollback. You check that against the request and put all three to the user.
      2. The decision is the user's. You never approve a change, and an earlier approval does not cover a later or different command.
      3. When the user tells you to go ahead ("apply it", "run it", "ship it"), that is an instruction to relay, not to execute. Send the approval and the exact command to the same builder conversation and let the builder run it. Any permission prompt it raises is the user's to answer.

      Afterwards, verify the result with read-only commands and report what you checked. A change needs an attended builder session: headless runs are for planning and file edits. If no builder is running, open one as the `herdr-agent-relay` skill sets out, or hand the command to the user. Never run it yourself.

    Every review, of a plan, a diff or a finding, asks the same three things: does it do what was asked, does it do anything that was not asked, and does the evidence show it works. A test, check or threshold the diff removed, skipped or loosened is not evidence: put it to the user.

    ## Choosing the agent and the route

    The user keeps long-lived agent sessions in Herdr, grouped into named Herdr sessions. A running session already knows the project, so prefer it over a cold start.

    1. Pick the agent: the one the user names, otherwise the one already running in the repository, otherwise Claude Code. A different model family finds partly different errors; if the agent runs on yours, say so in the report.
    2. Resolve the Herdr session, find the agent and prompt it by following the `herdr-agent-relay` skill. For a build, send the steps as prompts ("plan only, change nothing", then "the operator has reviewed the plan, the user has not: make the file edits in this checkout only, do not commit, and list any command that changes state instead of running it").
    3. When the session is resolved and a successful listing shows no agent of that kind in the repository, open one as that skill sets out and prompt it. Go headless only when the user asks for it: load `references/headless.md` with `skill_view` and follow it.

    ## Pitfalls

    - Each agent loads its own instructions and project memory. Give it the objective, the scope limits, what is already known or ruled out, the acceptance criteria and the form of the answer, not your memory or this skill. Name the standard the work is held to: the conventional approach in that domain and the official documentation of the tools involved, by name where you know them.
    - The brief carries what the user asked for. The standard says how the work is done, and a marked assumption fills a gap the request left open; a new requirement you think is missing goes to the user as a question, not into the brief or a review finding.
    - One task per conversation. Start a new one for unrelated work, so plans do not bleed into each other.
    - Before a build that touches files with uncommitted changes, or in a checkout another agent may be editing, ask the user: in place, or in a separate worktree. The builder creates the worktree.
  '';

  xdg.dataFile."hermes/skills/builder-delegation/references/headless.md".text = ''
    # Headless procedure

    Run every command through the terminal tool with `workdir` set to the repository root and a timeout of 600 seconds, the foreground limit. A longer one turns the call into a background process.

    | Agent | Plan, no file edits | Implement in the same conversation |
    |---|---|---|
    | Claude Code | `claude -p --permission-mode plan --output-format json "<task>"` | `claude -p --resume <session_id> --permission-mode acceptEdits --output-format json "<text>"` |
    | Codex | `codex exec -s read-only "<task>"` | `codex exec -s workspace-write resume --last "<text>"` (the sandbox flag goes before `resume`) |
    | pi | `pi -p --tools read,grep,find,ls "<task>"` | `pi -p --continue "<text>"` |
    | Antigravity | `agy -p --mode plan "<task>"` | `agy -p --continue --mode accept-edits "<text>"` |

    1. Check `git status` and the current branch. If the tree has unrelated changes, say so before starting.
    2. Plan with the command from the table, giving the task, its acceptance criteria and "change nothing": plan mode blocks file edits, not shell commands. In Claude Code's JSON output, read `result` (the plan), `session_id` and `permission_denials` from the object whose `type` is `result`, whether it is printed alone or inside an array.
    3. Review the plan before any code is written, and look for commands that touch anything outside the repository. Search the memory vault for known gotchas. Send objections back to the same conversation, still read-only. After two rounds without agreement, stop and put both positions to the user.
    4. Implement with the command from the table and the text "The operator has reviewed the plan. Make the file edits only. Do not commit."
    5. Review `git diff` yourself. Run the tests and linters that cover the change from your own terminal: a headless agent may be allowed to edit files while its shell commands are denied. Send findings back to the same conversation.
    6. Report what changed, what you ran, and where you and the agent disagreed. A commit or push is a change: it waits for the user to ask and goes to an attended session, as the skill sets out.

    For a change of a few lines in one file, skip steps 2 and 3: run the implement command without its resume argument and send the task with "Do not commit."

    ## Pitfalls

    - Never pass a flag that turns off permission checks or the sandbox: `--dangerously-skip-permissions`, `--permission-mode bypassPermissions`, `--dangerously-bypass-approvals-and-sandbox`, `-s danger-full-access`.
    - Never export a provider API key into the command. With `ANTHROPIC_API_KEY` set, Claude Code's print mode bills the API account instead of the signed-in plan.
    - A run can end without an error and still have done less than asked. Read the diff, and for Claude Code `permission_denials`, not only the summary.
    - "Continue the latest" picks the most recent conversation for that directory. If the user may have used the agent there in between, resume by ID instead.
  '';
}
