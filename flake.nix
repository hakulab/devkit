# ==================================================================================================
# devkit Development Flake
# ==================================================================================================

{
  description = "Shared development tooling for Hakula's repositories";

  nixConfig = {
    extra-substituters = [
      "https://cache.hakula.xyz"
    ];
    extra-trusted-public-keys = [
      "cache.hakula.xyz-1:QIKkBVb7KTMrX5owSjNM4cPF5qn7BmOqopdKbSfMHe0="
    ];
  };

  # ------------------------------------------------------------------------------------------------
  # Inputs
  # ------------------------------------------------------------------------------------------------
  inputs = {
    nixpkgs.url = "github:NixOS/nixpkgs/nixos-26.11";
    nixpkgs-unstable.url = "github:NixOS/nixpkgs/nixos-unstable";

    git-hooks-nix = {
      url = "github:cachix/git-hooks.nix";
      inputs.nixpkgs.follows = "nixpkgs";
    };
  };

  # ------------------------------------------------------------------------------------------------
  # Outputs
  # ------------------------------------------------------------------------------------------------
  outputs =
    {
      self,
      nixpkgs,
      nixpkgs-unstable,
      git-hooks-nix,
      ...
    }:
    let
      inherit (nixpkgs) lib;

      systems = [
        "aarch64-darwin"
        "aarch64-linux"
        "x86_64-linux"
      ];

      eachSystem =
        systemList: f:
        lib.zipAttrsWith (_: lib.mergeAttrsList) (
          map (system: lib.mapAttrs (_: value: { ${system} = value; }) (f system)) systemList
        );

      packageAtLeast =
        pkgs: name: version:
        if lib.versionAtLeast pkgs.${name}.version version then
          pkgs.${name}
        else
          nixpkgs-unstable.legacyPackages.${pkgs.stdenv.hostPlatform.system}.${name};

      repo = {
        root = ./.;
        lib = ./lib;
        src = ./src;
      };

      skillHelpers = import ./nix/skill-links.nix { inherit lib; };
    in
    # ----------------------------------------------------------------------------------------------
    # Library
    # ----------------------------------------------------------------------------------------------
    {
      lib = {
        inherit eachSystem systems;
        inherit (skillHelpers) skillDirectoriesOption skillLinks skillSource;

        mkLib =
          pkgs:
          import ./nix/lib.nix {
            inherit pkgs repo git-hooks-nix;
            nushell = packageAtLeast pkgs "nushell" "0.116";
            ruff = packageAtLeast pkgs "ruff" "0.17";
            uv = packageAtLeast pkgs "uv" "0.13";
          };
      };
    }
    // eachSystem systems (
      system:
      let
        pkgs = nixpkgs.legacyPackages.${system};
        dk = self.lib.mkLib pkgs;

        scripts = lib.fileset.toSource {
          root = ./.;
          fileset = lib.fileset.unions [
            ./.github/settings
            ./cliff.toml
            ./scripts
          ];
        };

        nuWrapper = import ./nix/nu-wrapper.nix {
          inherit pkgs;
          inherit (dk) nushell;
        };

        nuScript =
          name: runtimeInputs:
          let
            script = "${scripts}/scripts/${name}.nu";
          in
          nuWrapper.package {
            inherit name script runtimeInputs;
            passthru.unwrapped = nuWrapper.package {
              inherit name script;
            };
          };

        preCommit = dk.preCommit {
          src = ./.;
          hooks = {
            doctoc.enable = true;
            lychee = {
              enable = true;
              settings.flags = "--offline";
            };
            nu-check = {
              enable = true;
              settings.libDirs = [
                repo.lib
                ./tests/nu-tooling/lib-dirs/fixtures/first
                ./tests/nu-tooling/lib-dirs/fixtures/second
              ];
            };
            prettier.enable = true;
            shellcheck.enable = true;
            shfmt.enable = true;
            taplo.enable = true;
          };
        };
      in
      {
        # ------------------------------------------------------------------------------------------
        # Packages
        # ------------------------------------------------------------------------------------------
        packages = {
          changelog = nuScript "changelog" [
            pkgs.gh
            pkgs.git
            pkgs.git-cliff
          ];
          github = nuScript "github" [
            pkgs.gh
          ];
          niks3-pin = nuScript "niks3-pin" [
            pkgs.bash
            pkgs.coreutils
            pkgs.niks3
          ];
          nix-update = nuScript "nix-update" [
            pkgs.gh
            pkgs.git
            pkgs.nix-update
          ];
          workers = nuScript "workers" [
            pkgs.gh
            pkgs.git
          ];
        };

        # ------------------------------------------------------------------------------------------
        # Dev shell
        # ------------------------------------------------------------------------------------------
        devShells.default = pkgs.mkShell {
          name = "devkit-dev";
          NU_LIB_DIRS = "${repo.lib}";
          packages = [
            dk.nushell
            dk.nu-test
          ]
          ++ builtins.attrValues dk.nodeToolchain;
          inputsFrom = [
            preCommit
          ];
        };

        # ------------------------------------------------------------------------------------------
        # Checks
        # ------------------------------------------------------------------------------------------
        checks =
          self.packages.${system}
          // import ./tests {
            inherit pkgs dk repo;
            packages = self.packages.${system};
            inherit (self.lib) skillSource;
          };

        # ------------------------------------------------------------------------------------------
        # Formatter
        # ------------------------------------------------------------------------------------------
        formatter = pkgs.nixfmt-tree;
      }
    );
}
