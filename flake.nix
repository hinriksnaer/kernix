{
  description = "kernix - NixOS configuration. Chuck the system anywhere.";

  # Numtide cache for llm-agents.nix packages (codex, claude-code, ...).
  # Only hits when llm-agents keeps its own nixpkgs pin -- do not add a
  # nixpkgs follows to that input.
  nixConfig = {
    extra-substituters = ["https://cache.numtide.com"];
    extra-trusted-public-keys = ["niks3.numtide.com-1:DTx8wZduET09hRmMtKdQDxNNthLQETkc/yaX7M4qK0g="];
  };

  inputs = {
    nixpkgs.url = "github:NixOS/nixpkgs/nixos-unstable";
    home-manager = {
      url = "github:nix-community/home-manager";
      inputs.nixpkgs.follows = "nixpkgs";
    };
    # No nixpkgs follows: keeping upstream's own pin means store paths
    # match their binary cache, so codex/claude-code come prebuilt
    # instead of compiling from source.
    llm-agents.url = "github:numtide/llm-agents.nix";
    # Home-Manager module for Battle.net games via umu-launcher, plus
    # declarative WoW add-ons through instawow (home/gaming/battlenet.nix).
    # Follows our nixpkgs so the module builds against one package set. Its
    # default module pins instawow 7.3.0, the first release that knows the
    # `_forever_` product folder; nixpkgs at our locked revision still has
    # 7.0.0.post1, which cannot handle WoW Forever.
    battlenet-umu = {
      url = "github:jacobjdowning/battlenet-umu";
      inputs.nixpkgs.follows = "nixpkgs";
    };
    # Steam Deck support (hosts/deck): Valve kernel, firmware, fan/TDP
    # control and the real Steam Deck UI session. Imported by the deck host
    # only, so other hosts never see its overlay or modules.
    # Follows our nixpkgs: Jovian's modules and overlay are evaluated against
    # the host's package set anyway, and it tracks nixos-unstable like we do.
    jovian = {
      url = "github:Jovian-Experiments/Jovian-NixOS";
      inputs.nixpkgs.follows = "nixpkgs";
    };
    # Declarative partitioning for hosts/deck (hosts/deck/disko.nix), which
    # is what lets nixos-anywhere install it remotely. Imported by the deck
    # host only, like Jovian.
    disko = {
      url = "github:nix-community/disko";
      inputs.nixpkgs.follows = "nixpkgs";
    };
    # Tmux half of smart-splits.nvim v3 (source only; packaged via overlay,
    # Neovim half is a lazy.nvim dependency)
    smart-splits-backend-tmux = {
      url = "github:smart-splits-nvim/backend-tmux";
      flake = false;
    };
    # Ordinary flake inputs, NOT git submodules. The `github:` fetcher does
    # not populate submodules, so the previous `url = ./submodules/...` form
    # made this flake unevaluatable for any consumer:
    #   error: path '.../submodules/kernix-theme/flake.nix' does not exist
    # Both repos are public and pinned by flake.lock. To work on one locally:
    #   nix develop --override-input kernix-theme ../kernix-theme
    kernix-theme = {
      url = "github:hinriksnaer/kernix-theme";
      inputs.nixpkgs.follows = "nixpkgs";
    };
    # Doom Emacs built entirely by Nix (home/terminal/emacs): the framework,
    # its modules and every package are derivations, so there is no
    # `doom sync` and no per-machine straight.el state. It carries its own
    # pins for doomemacs/core, doomemacs/modules and emacs-overlay, bumped
    # upstream daily behind CI -- update all three together with:
    #   nix flake update nix-doom-emacs-unstraightened
    # Follows our nixpkgs so Emacs is built once, against one package set.
    nix-doom-emacs-unstraightened = {
      url = "github:marienz/nix-doom-emacs-unstraightened";
      inputs.nixpkgs.follows = "nixpkgs";
    };
    # Nix project source -- provides docker.nix, the image builder behind
    # the official nixos/nix containers. Pinned so its (internal)
    # interface only changes when this input is bumped.
    nix.url = "github:NixOS/nix";
  };

  outputs = {
    self,
    nixpkgs,
    home-manager,
    llm-agents,
    kernix-theme,
    ...
  } @ inputs: let
    lib = nixpkgs.lib;

    # ── Package sets ──

    system = "x86_64-linux";
    pkgs = nixpkgs.legacyPackages.${system};
    pkgsUnfree = import nixpkgs {
      inherit system;
      config.allowUnfree = true;
      overlays = builtins.attrValues self.overlays;
    };

    # ── Host builders ──

    mkHost = hostname:
      nixpkgs.lib.nixosSystem {
        specialArgs = {inherit inputs;};
        modules = [
          # Host declaration (sets kernix.* options)
          ./hosts/${hostname}

          # System modules (gate themselves via kernix.*.enable)
          ./system/core
          ./system/desktop
          ./system/hardware
          ./system/apps
          ./system/gaming

          # Home Manager integration
          home-manager.nixosModules.home-manager
          ({config, ...}: {
            nixpkgs.overlays = builtins.attrValues self.overlays;
            networking.hostName = "kernix-${hostname}";

            home-manager = {
              useGlobalPkgs = true;
              useUserPackages = true;
              backupFileExtension = "hm-backup";
              extraSpecialArgs = {
                host = config.kernix;
                inherit hostname;
                inherit kernix-theme;
                doom-emacs = inputs.nix-doom-emacs-unstraightened;
                battlenet-umu = inputs.battlenet-umu;
              };
              users.${config.kernix.username} =
                import ./home {inherit hostname;};
            };
          })
        ];
      };

    # Evaluate a host module through the option schema to extract config.
    # Works for any host that doesn't import NixOS-only modules
    # (hardware-configuration.nix, etc.).
    evalHost = hostName: let
      evaluated = lib.evalModules {
        modules = [
          ./lib/options.nix
          (import ./hosts/${hostName})
        ];
      };
    in
      evaluated.config.kernix;

    # Standalone HM hosts (no NixOS/Darwin system config).
    hmOnlyHostNames = ["remote" "container" "fedora"];
  in {
    # ── Formatter (nix fmt) ──
    formatter.${system} = pkgs.alejandra;

    # ── Overlays ──
    overlays = import ./overlays {inherit inputs;};

    # ── Custom packages (nix build .#<name>) ──
    packages.${system} = {
      inherit (pkgsUnfree.kernix-cli) kernix;
      # Dev-container bootstrap image (hosts/container/image.nix):
      #   nix build .#container-image && podman load < result
      container-image = pkgs.callPackage ./hosts/container/image.nix {inherit inputs;};
    };

    # ── One-command apply: nix run .#<user>@<host> ──
    # The host config is just the attribute; no clone, no separate
    # home-manager flake URL. Equivalent to
    #   home-manager switch --flake <this flake>#<user>@<host>
    # Must run as the profile's user: home-manager sanity-checks $USER,
    # $HOME and uid against the configuration.
    apps.${system} =
      builtins.mapAttrs (name: _: {
        type = "app";
        program = "${pkgs.writeShellScript "kernix-switch-${name}" ''
          exec ${home-manager.packages.${system}.home-manager}/bin/home-manager switch \
            --flake '${toString self}#${name}' "$@"
        ''}";
      })
      self.homeConfigurations;

    # ── Machine configurations ──
    nixosConfigurations = {
      desktop = mkHost "desktop";
      laptop = mkHost "laptop";
      deck = mkHost "deck";
    };

    # ── Home Manager (standalone, user@host convention) ──
    homeConfigurations = builtins.listToAttrs (map (hostName: let
        hostCfg = evalHost hostName;
      in
        lib.nameValuePair
        "${hostCfg.username}@${hostName}"
        (home-manager.lib.homeManagerConfiguration {
          pkgs = pkgsUnfree;
          extraSpecialArgs = {
            host = hostCfg;
            hostname = hostName;
            inherit kernix-theme;
            doom-emacs = inputs.nix-doom-emacs-unstraightened;
            battlenet-umu = inputs.battlenet-umu;
          };
          modules = [
            (import ./home {hostname = hostName;})
          ];
        }))
      hmOnlyHostNames);
  };
}
