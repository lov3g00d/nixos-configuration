_: {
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
}
