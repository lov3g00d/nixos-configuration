_: {
  programs.hermes-agent.enable = true;

  services.hermes-agent = {
    enable = true;
    gateway.enable = true;
    settings = {
      model = {
        provider = "openai-codex";
        default = "gpt-6.2-sol";
      };
      # Default true lets Hermes refresh Claude Code's and Codex CLI's OAuth
      # tokens, which invalidates their own copies.
      auth.adopt_external_logins = false;
      # Hard blocks, not prompts: they hold under yolo and approvals.mode=off.
      # The built-in detector does not flag any of these on its own.
      approvals.deny = [
        "git push*"
        "git -c * push*"
        "gh pr merge*"
        "terraform apply*"
        "terraform * apply*"
        "terraform destroy*"
        "terraform * destroy*"
        "kubectl apply*"
        "kubectl * apply*"
        "kubectl delete*"
        "kubectl * delete*"
      ];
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
    description: Use when relaying a prompt to a coding agent session in Herdr (Claude Code, Codex, pi, Antigravity), opening one there, or resuming an earlier conversation.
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

    ## Find the agent

    - Herdr runs one server per named session, and the user keeps one per client or area of work. A `herdr` command run from a pane talks to that pane's own session, so plain commands already stay inside it. Stay there. Look in another session only when the user names it: `herdr session list` shows them, and `herdr --session <name>` goes on every command, including the reads and prompts below.
    - List agents with `herdr agent list`. Each entry has its kind in `agent`. Targets are a pane ID such as `w1:p1` or a unique agent name. Parse IDs from the JSON, never from examples or sidebar order.
    - Route only to a project or named agent the request identifies. A repository name is enough when exactly one agent of the requested kind has its `cwd` in that checkout. When the request names no kind and one agent of any kind sits there, use it. With several candidates, ask which one. Never route by the focused or last-used pane, and never to your own pane.
    - Confirm the target with `herdr agent get <target>`: the agent kind, its working directory and its status.

    ## Prompt a running agent

    1. Read the pane first: `herdr agent read <target> --source visible`. An idle agent can still hold a draft in its composer. If the agent is working or blocked, a draft is present, or the composer is not clearly visible, leave the pane alone and ask the user.

       Text in the composer is not always a draft. Claude Code shows a suggested next prompt there as dimmed placeholder text, which disappears when anything is typed. When the composer is not empty, read it again with the styling made visible, because your terminal tool strips raw escape codes:

       ```
       herdr agent read <target> --source visible --format ansi | cat -v | tail -n 6
       ```

       On the composer line, text that follows `^[[2m` (the dim attribute) is a suggestion and does not block you; text without it is the user's draft. Never submit a suggestion as if the user had written it.
    2. Submit with a timeout in milliseconds, and give the terminal call a slightly longer one:

       ```
       herdr agent prompt <target> "<text>" --wait --timeout 600000
       ```

       Without `--timeout` the wait has no end once the agent starts working. The wait follows the agent's state, not one turn. For an inspection request, tell the agent in the prompt to change nothing.
    3. Read the reply as plain text and separate the agent's answer from the composer:

       ```
       herdr agent read <target> --source recent-unwrapped --lines <N>
       ```

       If a larger read still does not show the whole reply, ask the agent to write it as Markdown in a temporary directory and answer with the path, then read that file. This is a fallback, not the first request.
    4. On `timeout`, `agent_prompt_stalled` or any unclear result, inspect with `agent get` and `agent read` before doing anything else. The prompt may have been delivered, and sending it again duplicates the work.
    5. `agent_blocked` means a permission or question dialog is waiting. It is the user's to answer.
    6. Before relaying claims about a repository's state, confirm the staged, unstaged and untracked facts with read-only Git in that checkout.

    ## Open a new session

    Only when the user asks for one, or no agent covers the project.

    1. Create a tab in the project's workspace without taking focus, and read the pane ID from `.result.root_pane.pane_id`:

       ```
       herdr tab create --workspace <workspace_id> --cwd <repository> --no-focus
       ```

    2. Start the agent in that pane. The command returns once the agent is ready for input, and the agent's own arguments go after `--`:

       ```
       herdr agent start <name> --kind <kind> --pane <pane_id> -- <agent-args>
       ```

    3. To carry an earlier conversation forward, pass the arguments from the table. Fork when the source conversation must stay as it is; Antigravity has no fork, so say that continuing will add to the original. A fork copies the conversation, not the repository. Use a separate worktree for writing tasks when the checkout has pending changes or another agent may be editing it.

    ## Never

    - Clear a draft or answer a permission prompt on the user's behalf.
    - Stop a Herdr server, or close a pane, tab or workspace you did not create.
    - Resubmit a prompt before checking whether the first one arrived.
  '';

  xdg.dataFile."hermes/skills/builder-delegation/SKILL.md".text = ''
    ---
    name: builder-delegation
    description: Use when asked to build or change code, investigate a problem in a codebase or system, or do deep research. A builder agent does the work; you scope it, review it and verify it.
    ---

    # Builder delegation

    You are the operator: you scope the work, hand it to a builder agent, review what comes back and verify it. The builder does the heavy thinking and the building.

    ## When to use

    In a session the user is present in, hand these to a builder:

    - **Build**: writing or changing code, configuration or infrastructure definitions in a repository.
    - **Investigate**: finding the cause of a failure, tracing how something works, auditing a codebase or a system.
    - **Research**: a question that needs many sources read and weighed.

    Keep these yourself: a quick lookup, reading one file, a status check, monitoring, scheduling, messaging, memory, and the review of the builder's work.

    Not for cron jobs, Kanban workers or any other unattended run: do that work yourself or ask.

    ## Shape of each kind

    - **Build** follows the full loop below: plan, your review, implementation, your review of the diff.
    - **Investigate** and **Research** are read-only. Send one prompt that states the question, says "change nothing", and asks for findings with their evidence: the commands run and their output, file paths with line numbers, or sources with links. Headless, use the plan command from the table. Before you relay a conclusion, check the claims it rests on yourself with read-only commands, and say which ones you checked.
    - **Anything that changes the world outside the repository** (a deploy, an infrastructure apply, a push, a delete, a message sent) is never approved by you. Have the builder prepare the exact command and its rollback, and put both to the user.

    ## Choosing the agent and the route

    The user keeps long-lived agent sessions in Herdr, grouped into named Herdr sessions. A running session already knows the project, so prefer it over a cold start.

    1. Pick the agent: the one the user names, otherwise the one already running in the repository, otherwise Claude Code. Your review adds most when the agent runs on a different model family from yours; if it does not, say so in the report.
    2. List the agents of your own Herdr session with `herdr agent list`. Each Herdr session belongs to one client or area of work, so do not search the others unless the user names one; then pass `--session <name>` on every `herdr` command.
    3. If exactly one idle agent of that kind has its `cwd` in the repository or project folder, continue that conversation by following the `herdr-agent-relay` skill. For a build, run the steps below as prompts to that agent ("plan only, change nothing", then "the plan is approved, implement it, do not commit"). Permission prompts in that pane are the user's to answer.
    4. If several agents match, ask which one. If the matching agent is working, blocked or has a draft in its composer, ask before doing anything.
    5. If none matches, use the headless procedure below.

    ## Headless procedure

    Run every command through the terminal tool with `workdir` set to the repository root and a timeout of at least 600 seconds.

    | Agent | Plan, read-only | Implement in the same conversation |
    |---|---|---|
    | Claude Code | `claude -p --permission-mode plan --output-format json "<task>"` | `claude -p --resume <session_id> --permission-mode acceptEdits --output-format json "<text>"` |
    | Codex | `codex exec -s read-only "<task>"` | `codex exec -s workspace-write resume --last "<text>"` (the sandbox flag goes before `resume`) |
    | pi | `pi -p --tools read,grep,find,ls "<task>"` | `pi -p --continue "<text>"` |
    | Antigravity | `agy -p --mode plan "<task>"` | `agy -p --continue --mode accept-edits "<text>"` |

    1. Check `git status` and the current branch. If the tree has unrelated changes, say so before starting.
    2. Plan with the command from the table, giving the task and its acceptance criteria. The agent reads the code but changes nothing. Claude Code prints a JSON array: the element with `type` equal to `result` holds `result` (the plan), `session_id` and `permission_denials`.
    3. Review the plan against the request before any code is written: missing cases, scope beyond the request, commands that touch anything outside the repository. Search the memory vault for known gotchas. Send objections back to the same conversation, still read-only. After two rounds without agreement, stop and put both positions to the user.
    4. Implement with the command from the table and the text "The plan is approved. Implement it. Do not commit."
    5. Review `git diff` yourself. Run the project's tests and linters from your own terminal: a headless agent may be allowed to edit files while its shell commands are denied. Send findings back to the same conversation.
    6. Report what changed, what you ran, and where you and the agent disagreed. Commit or push only when the user asks.

    For a change of a few lines in one file, skip steps 2 and 3 and start a fresh conversation at step 4.

    ## Pitfalls

    - Never pass a flag that turns off permission checks or the sandbox: `--dangerously-skip-permissions`, `--permission-mode bypassPermissions`, `--dangerously-bypass-approvals-and-sandbox`, `-s danger-full-access`.
    - Never export a provider API key into the command. With `ANTHROPIC_API_KEY` set, Claude Code's print mode bills the API account instead of the signed-in plan.
    - Each agent loads its own instructions and project memory. Give it the task and the acceptance criteria, not your memory or this skill.
    - A run can end without an error and still have done less than asked. Read the diff, and for Claude Code `permission_denials`, not only the summary.
    - "Continue the latest" picks the most recent conversation for that directory. If the user may have used the agent there in between, resume by ID instead.
    - One task per conversation. Start a new one for unrelated work, so plans do not bleed into each other.
  '';
}
