{
  inputs = {
    haskellNix.url = "github:input-output-hk/haskell.nix";
    nixpkgs.follows = "haskellNix/nixpkgs-unstable";
    flake-utils.url = "github:numtide/flake-utils";
    hls = {
      url = "github:haskell/haskell-language-server/2.14.0.0";
      flake = false;
    };
  };

  outputs = inputs@{ self, nixpkgs, flake-utils, haskellNix, ... }:
      flake-utils.lib.eachDefaultSystem (system:
        let
          compilers = [ "ghc96" "ghc98" "ghc910" "ghc912" ];
          defaultCompiler = "ghc910";
          inherit (pkgs) lib;

          overlays = [
            haskellNix.overlay
          ];

          pkgs = import nixpkgs {
            inherit system overlays;
            inherit (haskellNix) config;
          };

          project = pkgs.haskell-nix.cabalProject' ({ config, ... }: {
            src = inputs.hls;
            compiler-nix-name = lib.mkDefault defaultCompiler;

            flake.variants = lib.genAttrs compilers (compiler: {
              compiler-nix-name = lib.mkForce compiler;
            });

            # Benchmark does not build on GHC-9.12+
            configureArgs = 
              lib.optionalString 
                (lib.hasPrefix "ghc912" config.compiler-nix-name) 
                "--disable-benchmarks";

            # Force cabal to use the GHC-bundled happy library. Without this, evaluation 
            # may fail with:
            #
            #     error: Multiple versions for happy ["2.1.7","2.2"]
            #
            # TODO: Try removing it after the next HLS release (2.15+)
            cabalProject = ''
              constraint: happy installed
            '';

            evalSystem = "x86_64-linux";
          });

          flake = project.flake {};
        in flake // {
          packages = {
          } // 
            lib.filterAttrs 
              (n: v: lib.hasSuffix "haskell-language-server:exe:haskell-language-server" n)
              flake.packages;

        }) // flake-utils.lib.eachSystem [ "aarch64-linux" "x86_64-linux" ] (system: {
          hydraJobs = {
            packages = self.packages.${system};
            devShells = self.devShells.${system};
          };
        });

  nixConfig = {
    extra-substituters = ["https://cache.iog.io"];
    extra-trusted-public-keys = ["hydra.iohk.io:f/Ea+s+dFdN+3Y/G+FDgSq+a5NEWhJGzdjvKNGv0/EQ="];
    allow-import-from-derivation = "true";
  };
}
