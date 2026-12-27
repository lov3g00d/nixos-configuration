{ pkgs, ... }: {
  imports = [
    ./hardware-configuration.nix
    ./modules/system/boot.nix
    ./modules/system/hardware.nix
    ./modules/system/networking.nix
    ./modules/system/awsvpnclient.nix
    ./modules/system/security.nix
    ./modules/system/endpoint-verification
    ./modules/system/tor.nix
    ./modules/system/virtualisation.nix
    ./modules/system/encryption.nix
    ./modules/system/envfs.nix
    ./modules/desktop/services.nix
    ./modules/desktop/niri.nix
    ./modules/desktop/umbriel.nix
    ./users/art
  ];

  nix = {
    settings = {
      experimental-features = [
        "nix-command"
        "flakes"
      ];
      auto-optimise-store = true;
      warn-dirty = false;
      trusted-users = [
        "root"
        "@wheel"
      ];
      http-connections = 128; # default: 25
      max-substitution-jobs = 64; # default: 16
    };
    registry.seashells.to = {
      type = "github";
      owner = "lov3g00d";
      repo = "seashells";
    };
  };

  environment.systemPackages = with pkgs; [
    vim
    git
    ghostty.terminfo
    sbctl
  ];

  programs.firefox.enable = true;
  programs._1password.enable = true;
  programs._1password-gui = {
    enable = true;
    polkitPolicyOwners = [ "art" ];
  };
  programs.nh = {
    enable = true;
    clean.enable = true;
    clean.extraArgs = "--keep-since 7d --keep 5";
    flake = "/etc/nixos";
  };
  nixpkgs.config.allowUnfree = true;

  catppuccin = {
    enable = true;
    autoEnable = false;
  };

  time.timeZone = "Europe/Bucharest";
  i18n.defaultLocale = "en_US.UTF-8";

  system.stateVersion = "25.11";
}
