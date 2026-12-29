{
  description = "nirinit";

  inputs = {
    nixpkgs.url = "github:nixos/nixpkgs/nixpkgs-unstable";
    fenix = {
      url = "github:nix-community/fenix";
      inputs.nixpkgs.follows = "nixpkgs";
    };
  };

  outputs =
    inputs:
    let
      inherit (inputs.nixpkgs) lib;
      inherit (inputs) self;
      systems = [
        "x86_64-linux"
        "aarch64-linux"
      ];

      eachSystem = f: lib.genAttrs systems (system: f inputs.nixpkgs.legacyPackages.${system});
    in
    {
      nixosModules = {
        nirinit =
          { config, pkgs, ... }:
          let
            inherit (lib)
              mkEnableOption
              mkPackageOption
              mkIf
              getExe'
              ;
            cfg = config.services.nirinit;
          in
          {
            options = {
              services.nirinit = {
                enable = mkEnableOption "Nirinit";
                package = mkPackageOption self.packages.${pkgs.stdenv.hostPlatform.system} "nirinit" { };
                settings = lib.mkOption {
                  type = lib.types.submodule {
                    freeformType = (pkgs.formats.toml { }).type;
                    options = {
                      skip = lib.mkOption {
                        type = lib.types.submodule {
                          options = {
                            apps = lib.mkOption {
                              type = lib.types.listOf lib.types.str;
                              default = [ ];
                              description = "List of app IDs to skip during session restore";
                            };
                          };
                        };
                        default = { };
                        description = "Applications to skip";
                      };
                      launch = lib.mkOption {
                        type = lib.types.attrsOf lib.types.str;
                        default = { };
                        description = "Map app_id to actual launch command";
                      };
                    };
                  };
                  default = { };
                  description = "Configuration for nirinit";
                };
              };
            };
            config =
              let
                configFile = (pkgs.formats.toml { }).generate "nirinit-config.toml" cfg.settings;
                hasDeclarativeSettings =
                  cfg.settings.launch != { }
                  || cfg.settings.skip.apps != [ ]
                  || cfg.settings ? wrapper;
              in
              mkIf cfg.enable {
                systemd.user.services.nirinit = {
                  enable = true;
                  description = "Nirinit";
                  wantedBy = [ "graphical-session.target" ];
                  partOf = [ "graphical-session.target" ];
                  wants = [ "graphical-session.target" ];
                  after = [ "graphical-session.target" ];
                  serviceConfig = {
                    Type = "simple";
                    Restart = "always";
                    ExecStart =
                      getExe' cfg.package "nirinit"
                      + lib.optionalString hasDeclarativeSettings " --config ${configFile}";
                    PrivateTmp = true;
                  };
                };
              };
          };

        default = self.nixosModules.nirinit;
      };

      packages = eachSystem (
        pkgs:
        let
          packageName = "nirinit";

          mkNirinit =
            rustPlatform:
            rustPlatform.buildRustPackage {
              pname = packageName;
              src = ./.;
              version = "0.3.1";

              cargoLock.lockFile = ./Cargo.lock;
              stripAllList = [ "bin" ];

              meta.mainProgram = packageName;
            };
        in
        {
          nirinit = mkNirinit pkgs.rustPlatform;
          static = mkNirinit pkgs.pkgsStatic.rustPlatform;

          default = self.packages.${pkgs.stdenv.hostPlatform.system}.nirinit;
        }
      );
      devShells = eachSystem (
        pkgs:
        let
          fenixPkgs = inputs.fenix.packages.${pkgs.stdenv.hostPlatform.system};
        in
        {
          default = pkgs.mkShell {
            packages = [
              pkgs.nixfmt
              (fenixPkgs.complete.withComponents [
                "cargo"
                "clippy"
                "rust-src"
                "rustc"
                "rustfmt"
                "rust-analyzer"
              ])
            ];
          };
        }
      );
    };
}
