{
  description = "NixOS configuration";

  inputs = {
    nixpkgs.url = "github:nixos/nixpkgs/nixos-unstable";
    nixos-hardware = {
      url = "github:NixOS/nixos-hardware/master";
      inputs.nixpkgs.follows = "nixpkgs";
    };
    catppuccin = {
      url = "github:catppuccin/nix";
      inputs.nixpkgs.follows = "nixpkgs";
    };
    nvf = {
      url = "github:notashelf/nvf";
      inputs.nixpkgs.follows = "nixpkgs";
    };
    home-manager = {
      url = "github:nix-community/home-manager";
      inputs.nixpkgs.follows = "nixpkgs";
    };
    nix-index-database = {
      url = "github:nix-community/nix-index-database";
      inputs.nixpkgs.follows = "nixpkgs";
    };
    lanzaboote = {
      url = "github:nix-community/lanzaboote";
      inputs.nixpkgs.follows = "nixpkgs";
    };
    niri = {
      url = "github:sodiboo/niri-flake";
      inputs.nixpkgs.follows = "nixpkgs";
    };
    awsvpnclient = {
      url = "github:AddG0/awsvpnclient-nix";
      inputs.nixpkgs.follows = "nixpkgs";
    };
    # No nixpkgs.follows: upstream has no binary cache, and the nightly
    # autoUpgrade overrides nixpkgs, so following would rebuild the whole
    # Python closure from source on every bump.
    hermes-agent.url = "github:NousResearch/hermes-agent";
    grimoire = {
      url = "github:lov3g00d/grimoire";
      flake = false;
    };
    luciole = {
      url = "github:noctalia-dev/luciole";
      inputs.nixpkgs.follows = "nixpkgs";
    };
  };

  outputs =
    {
      self,
      nixpkgs,
      nixos-hardware,
      home-manager,
      catppuccin,
      nvf,
      nix-index-database,
      lanzaboote,
      niri,
      awsvpnclient,
      hermes-agent,
      grimoire,
      luciole,
      ...
    }:
    let
      system = "x86_64-linux";
    in
    {
      nixosConfigurations.nixos = nixpkgs.lib.nixosSystem {
        inherit system;
        modules = [
          ./configuration.nix
          { system.configurationRevision = self.rev or self.dirtyRev or null; }
          nixos-hardware.nixosModules.lenovo-thinkpad-x1-13th-gen
          catppuccin.nixosModules.catppuccin
          niri.nixosModules.niri
          lanzaboote.nixosModules.lanzaboote
          awsvpnclient.nixosModules.default
          luciole.nixosModules.default
          home-manager.nixosModules.home-manager
          { nixpkgs.overlays = [ niri.overlays.niri ]; }
          {
            home-manager = {
              useGlobalPkgs = true;
              useUserPackages = true;
              backupFileExtension = "bak";
              overwriteBackup = true;
              extraSpecialArgs = { inherit grimoire; };
              users.art = import ./users/art/home;
              sharedModules = [
                catppuccin.homeModules.catppuccin
                nvf.homeModules.default
                nix-index-database.homeModules.nix-index
                hermes-agent.homeManagerModules.default
              ];
            };
          }
        ];
      };

      formatter.${system} = nixpkgs.legacyPackages.${system}.nixfmt-tree;

      devShells.${system}.default =
        let
          pkgs = import nixpkgs { inherit system; };
        in
        pkgs.mkShell {
          name = "nixos-config";
          packages = with pkgs; [
            nil
            nixfmt
            statix
            deadnix
            manix
            nix-tree
            nix-diff
            nvd
            nix-output-monitor
          ];
        };
    };
}
