{
  description = "NixOS configuration";

  inputs = {
    nixpkgs.url = "github:nixos/nixpkgs/nixos-26.11";
    nixpkgs-unstable.url = "github:nixos/nixpkgs/nixos-unstable";
    fetch.url = "github:areofyl/fetch";
    millennium.url = "github:SteamClientHomebrew/Millennium?dir=packages/nix";
    noctalia = {
      url = "github:noctalia-dev/noctalia";
      inputs.nixpkgs.follows = "nixpkgs";
    };
    nixpkgs-noctalia.url = "github:NixOS/nixpkgs/nixos-26.05";
    serpantinum = {
      url = "github:ilyamiro/serpantinum";
      inputs.nixpkgs.follows = "nixpkgs-unstable";
    };
    ambxst = {
      url = "github:Axenide/Ambxst";
      inputs.nixpkgs.follows = "nixpkgs-unstable";
      inputs.axctl.inputs.nixpkgs.follows = "nixpkgs-unstable";
    };
  };


outputs = { self, nixpkgs, nixpkgs-unstable, ... }@inputs:
  let
    system = "x86_64-linux";
  in {
    nixosConfigurations.nixos = nixpkgs.lib.nixosSystem {
      inherit system;
      specialArgs = {
        inherit inputs; # Exposes all flake inputs (fetch, caelestia-shell, etc.)
        unstablePkgs = import nixpkgs-unstable {
          inherit system;
          config.allowUnfree = true;
        };
      };
      modules = [
        ./configuration.nix
        inputs.serpantinum.nixosModules.default
        inputs.ambxst.nixosModules.default
        { nixpkgs.overlays = [ inputs.millennium.overlays.default ]; }
      ];
    };
  };
}
