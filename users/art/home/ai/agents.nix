_: {
  programs.claude-code = {
    enable = true;
    rules.approvals = builtins.readFile ./approvals.md;
  };
  programs.codex.enable = true;
  programs.antigravity-cli.enable = true;
  programs.pi-coding-agent.enable = true;
}
