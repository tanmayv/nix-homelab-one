{
  description = "N150 homelab NixOS flake";

  inputs = {
    nixpkgs.url = "github:NixOS/nixpkgs/nixos-unstable";
    nixPiAgent.url = "github:rbright/nix-pi-agent";
    homelab-services = {
      url = "path:./flakes/homelab-services";
      inputs.nixpkgs.follows = "nixpkgs";
    };
    homelab-orchestration = {
      url = "path:./flakes/homelab-orchestration";
      inputs.nixpkgs.follows = "nixpkgs";
    };
    sops-nix = {
      url = "github:Mic92/sops-nix";
      inputs.nixpkgs.follows = "nixpkgs";
    };
    niri-flake = {
      url = "github:sodiboo/niri-flake";
      inputs.nixpkgs.follows = "nixpkgs";
    };
    home-manager = {
      url = "github:nix-community/home-manager";
      inputs.nixpkgs.follows = "nixpkgs";
    };
    broccoli-comms = {
      url = "git+https://github.com/tanmayv/broccoli-comms.git?ref=main";
      inputs.nixpkgs.follows = "nixpkgs";
      inputs.home-manager.follows = "home-manager";
    };
    home-manager-core = {
      url = "github:tanmayv/home-manager-core";
      inputs.nixpkgs.follows = "nixpkgs";
      inputs.home-manager.follows = "home-manager";
      inputs.broccoli-comms.follows = "broccoli-comms";
    };
    home-manager-extensions = {
      url = "github:tanmayv/home-manager-extensions";
      inputs.nixpkgs.follows = "nixpkgs";
    };
    wellness-compass = {
      url = "path:/home/tanmay/my-wellness-compass";
      inputs.nixpkgs.follows = "nixpkgs";
      inputs.home-manager.follows = "home-manager";
    };
    broccoli-labs-zero = {
      url = "git+https://git.mundus.in/tanmay/broccoli-labs-zero.git?ref=main&rev=c1aa3a9aca1930643b2b8a924865a7e9bc49ce9c";
      inputs.nixpkgs.follows = "nixpkgs";
    };
  };

  outputs = inputs @ {
    self,
    nixpkgs,
    nixPiAgent,
    homelab-services,
    homelab-orchestration,
    sops-nix,
    niri-flake,
    home-manager,
    home-manager-core,
    home-manager-extensions,
    wellness-compass,
    ...
  }: let
    system = "x86_64-linux";
    lib = nixpkgs.lib;
    pkgs = nixpkgs.legacyPackages.${system};
    dawnstarHomeSpecialArgs = {
      inherit home-manager-core;
      inherit home-manager-extensions;
      inputs = inputs // home-manager-core.inputs // home-manager-extensions.inputs;
      userSettings = import ./hosts/dawnstar/home-settings.nix;
    };
    homelabModules = homelab-services.nixosModules;
    orchestrationModules = homelab-orchestration.nixosModules;
  in {
    nixosModules = {
      home-manager = home-manager.nixosModules.home-manager;
      niri = niri-flake.nixosModules.niri;
      sops = sops-nix.nixosModules.sops;
      homelab-router = homelabModules.router;
      homelab-firewall = homelabModules.firewall;
      homelab-netns = homelabModules.netns;
      homelab-mqtt = homelabModules.mqtt;
      homelab-lan-dashboard = homelabModules.lan-dashboard;
      homelab-lan-https-proxy = homelabModules.lan-https-proxy;
      homelab-gpg-agent = homelabModules.gpg-agent;
      homelab-secrets = homelabModules.secrets;
      homelab-edge-firewall = homelabModules.edge-firewall;
      homelab-wireguard = homelabModules.wireguard;
      homelab-headscale = homelabModules.headscale;
      homelab-home-assistant = homelabModules.home-assistant;
      homelab-authelia = homelabModules.authelia;
      homelab-databases = homelabModules.databases;
      homelab-backups = homelabModules.backups;
      homelab-neovim = homelabModules.neovim;
      homelab-nas = homelabModules.nas;
      homelab-edge-https-gateway = homelabModules.edge-https-gateway;
      homelab-service-registry = homelabModules.service-registry;
      homelab-hello-world = homelabModules.hello-world;
      homelab-services = homelabModules.services;
      homelab-extensions-prototype = homelabModules.extensions-prototype;
      homelab-deployd = orchestrationModules.deployd;
      homelab-core-interface = import ./core/interface.nix;
      homelab-secrets-interface = import ./core/secrets-interface.nix;
      homelab-user-managed-interface = import ./core/user-managed-interface.nix;
      homelab-namespace-compat = import ./core/namespace-compat.nix;
      homelab-namespace-compat-edge = import ./core/namespace-compat-edge.nix;
      homelab-namespace-compat-deployd = import ./core/namespace-compat-deployd.nix;
      homelab-namespace-compat-extensions = import ./core/namespace-compat-extensions.nix;
      homelab-namespace-compat-core-services = import ./core/namespace-compat-core-services.nix;
      homelab-namespace-compat-core-services-host-local = import ./core/namespace-compat-core-services-host-local.nix;
      homelab-namespace-compat-core-data = import ./core/namespace-compat-core-data.nix;
      homelab-core-domains = import ./core/domains.nix;
      homelab-core-cloudflare-dns-sync = import ./core/cloudflare-dns-sync.nix;
      homelab-control-plane = import ./core/control-plane.nix;
      homelab-mcp-readonly = import ./core/mcp-readonly.nix;
      homelab-mcp-extensions = import ./core/mcp-extensions.nix;
      homelab-ai-managed = import ./homelab/ai-managed-module.nix;
    };

    nixosConfigurations.dawnstar = lib.nixosSystem {
      inherit system;
      specialArgs = {
        inherit niri-flake;
        inherit nixPiAgent;
        inherit home-manager-core home-manager-extensions;
        inputs = dawnstarHomeSpecialArgs.inputs;
      };
      modules =
        [
          {nixpkgs.overlays = [niri-flake.overlays.niri];}
          self.nixosModules.niri
          self.nixosModules.home-manager
          self.nixosModules.sops
          self.nixosModules.homelab-core-interface
          self.nixosModules.homelab-secrets-interface
          self.nixosModules.homelab-user-managed-interface
          self.nixosModules.homelab-namespace-compat
          self.nixosModules.homelab-namespace-compat-deployd
          self.nixosModules.homelab-namespace-compat-extensions
          self.nixosModules.homelab-namespace-compat-core-services
          self.nixosModules.homelab-namespace-compat-core-services-host-local
          self.nixosModules.homelab-namespace-compat-core-data
          self.nixosModules.homelab-core-domains
          self.nixosModules.homelab-core-cloudflare-dns-sync
          self.nixosModules.homelab-control-plane
          self.nixosModules.homelab-mcp-readonly
          self.nixosModules.homelab-mcp-extensions
          {
            homelab.core.secrets.requests = (import ./homelab/ai-secrets.nix).requests;
            homelab.userManaged = import ./homelab/user-managed.nix;
          }
          self.nixosModules.homelab-ai-managed
          ./hosts/dawnstar
          homelabModules.router
          homelabModules.firewall
          homelabModules.netns
          homelabModules.mqtt
          homelabModules.lan-dashboard
          homelabModules.lan-https-proxy
          homelabModules.gpg-agent
          homelabModules.secrets
          homelabModules.wireguard
          homelabModules.headscale
          homelabModules.home-assistant
          homelabModules.authelia
          homelabModules.databases
          homelabModules.backups
          homelabModules.neovim
          homelabModules.nas
          homelabModules.service-registry
          homelabModules.hello-world
          homelabModules.services
          homelabModules.extensions-prototype
          orchestrationModules.deployd
        ]
        ++ lib.optional (builtins.pathExists ./hosts/dawnstar/hardware-configuration.nix)
        ./hosts/dawnstar/hardware-configuration.nix;
    };

    homeConfigurations.dawnstar = home-manager.lib.homeManagerConfiguration {
      inherit pkgs;
      extraSpecialArgs = dawnstarHomeSpecialArgs;
      modules = [
        niri-flake.homeModules.niri
        ./hosts/dawnstar/home.nix
      ];
    };

    nixosConfigurations.vps = lib.nixosSystem {
      inherit system;
      specialArgs = {
        inherit home-manager-core;
      };
      modules =
        [
          self.nixosModules.sops
          self.nixosModules.homelab-core-interface
          self.nixosModules.homelab-secrets-interface
          self.nixosModules.homelab-user-managed-interface
          self.nixosModules.homelab-namespace-compat
          self.nixosModules.homelab-namespace-compat-edge
          self.nixosModules.homelab-namespace-compat-core-services
          self.nixosModules.homelab-namespace-compat-core-data
          self.nixosModules.homelab-core-domains
          self.nixosModules.homelab-core-cloudflare-dns-sync
          self.nixosModules.homelab-control-plane
          self.nixosModules.homelab-mcp-readonly
          self.nixosModules.homelab-mcp-extensions
          {
            homelab.userManaged = import ./homelab/user-managed.nix;
          }
          self.nixosModules.homelab-ai-managed
          ./hosts/vps
          homelabModules.edge-firewall
          homelabModules.router
          homelabModules.firewall
          homelabModules.netns
          homelabModules.mqtt
          homelabModules.secrets
          homelabModules.wireguard
          homelabModules.headscale
          homelabModules.home-assistant
          homelabModules.authelia
          homelabModules.databases
          homelabModules.backups
          homelabModules.lan-dashboard
          homelabModules.hello-world
          homelabModules.edge-https-gateway
          homelabModules.lan-https-proxy
          homelabModules.service-registry
          homelabModules.services
        ]
        ++ lib.optional (builtins.pathExists ./hosts/vps/hardware-configuration.nix)
        ./hosts/vps/hardware-configuration.nix;
    };

    nixosConfigurations.deployd-vm = lib.nixosSystem {
      inherit system;
      modules = [
        ./hosts/deployd-vm
        orchestrationModules.deployd
      ];
    };

    nixosConfigurations.deployd-vm-gui = lib.nixosSystem {
      inherit system;
      modules = [
        ./hosts/deployd-vm-gui
        orchestrationModules.deployd
      ];
    };

    checks.${system} = {
      deployd-basic = import ./tests/deployd-basic.nix {
        inherit pkgs;
        orchestrationModule = orchestrationModules.deployd;
      };
      deployd-rollback-state = import ./tests/deployd-rollback-state.nix {
        inherit pkgs;
        orchestrationModule = orchestrationModules.deployd;
      };
      deployd-rollback-timer = import ./tests/deployd-rollback-timer.nix {
        inherit pkgs;
        orchestrationModule = orchestrationModules.deployd;
      };
      deployd-local-health-failure = import ./tests/deployd-local-health-failure.nix {
        inherit pkgs;
        orchestrationModule = orchestrationModules.deployd;
      };
      control-plane-auth-scopes = import ./tests/control-plane-auth-scopes.nix {
        inherit pkgs;
        orchestrationModule = orchestrationModules.deployd;
      };
      control-plane-post-auth-scopes = import ./tests/control-plane-post-auth-scopes.nix {
        inherit pkgs;
        orchestrationModule = orchestrationModules.deployd;
      };
      control-plane-network-overlay-api = import ./tests/control-plane-network-overlay-api.nix {
        inherit pkgs;
        orchestrationModule = orchestrationModules.deployd;
      };
      control-plane-services-ui = import ./tests/control-plane-services-ui.nix {
        inherit pkgs;
        orchestrationModule = orchestrationModules.deployd;
      };
      control-plane-secrets-ui = import ./tests/control-plane-secrets-ui.nix {
        inherit pkgs;
        orchestrationModule = orchestrationModules.deployd;
      };
      control-plane-deployd-api-contract = import ./tests/control-plane-deployd-api-contract.nix {
        inherit pkgs;
        orchestrationModule = orchestrationModules.deployd;
      };
      control-plane-deployd-ui = import ./tests/control-plane-deployd-ui.nix {
        inherit pkgs;
        orchestrationModule = orchestrationModules.deployd;
      };
      control-plane-service-logs-api = import ./tests/control-plane-service-logs-api.nix {
        inherit pkgs;
        orchestrationModule = orchestrationModules.deployd;
      };
      control-plane-extension-requests-api = import ./tests/control-plane-extension-requests-api.nix {
        inherit pkgs;
        orchestrationModule = orchestrationModules.deployd;
      };
      control-plane-extension-request-deploy-api = import ./tests/control-plane-extension-request-deploy-api.nix {
        inherit pkgs;
        orchestrationModule = orchestrationModules.deployd;
      };
      mcp-readonly-api = import ./tests/mcp-readonly-api.nix {
        inherit pkgs;
        orchestrationModule = orchestrationModules.deployd;
        mcpModule = self.nixosModules.homelab-mcp-readonly;
      };
      mcp-extension-write-api = import ./tests/mcp-extension-write-api.nix {
        inherit pkgs;
        orchestrationModule = orchestrationModules.deployd;
        mcpExtensionsModule = self.nixosModules.homelab-mcp-extensions;
      };
      dawnstar-mcp-readonly-publish-eval = import ./tests/dawnstar-mcp-readonly-publish-eval.nix {
        inherit pkgs lib;
        dawnstarConfig = self.nixosConfigurations.dawnstar.config;
      };
      namespace-compat-eval = import ./tests/namespace-compat-eval.nix {
        inherit pkgs lib homelabModules;
        nixosSystem = lib.nixosSystem;
        dawnstarConfig = self.nixosConfigurations.dawnstar.config;
        sopsModule = self.nixosModules.sops;
        compatModule = self.nixosModules.homelab-namespace-compat;
        compatEdgeModule = self.nixosModules.homelab-namespace-compat-edge;
        compatExtensionsModule = self.nixosModules.homelab-namespace-compat-extensions;
        coreInterfaceModule = self.nixosModules.homelab-core-interface;
        secretsInterfaceModule = self.nixosModules.homelab-secrets-interface;
        controlPlaneModule = self.nixosModules.homelab-control-plane;
      };
      core-services-namespace-compat-eval = import ./tests/core-services-namespace-compat-eval.nix {
        inherit pkgs lib homelabModules;
        nixosSystem = lib.nixosSystem;
        compatCoreServicesModule = self.nixosModules.homelab-namespace-compat-core-services;
        compatCoreServicesHostLocalModule = self.nixosModules.homelab-namespace-compat-core-services-host-local;
        compatCoreDataModule = self.nixosModules.homelab-namespace-compat-core-data;
        sopsModule = self.nixosModules.sops;
      };
      user-managed-network-overlay-eval = import ./tests/user-managed-network-overlay-eval.nix {
        inherit pkgs lib;
        userManagedInterfaceModule = self.nixosModules.homelab-user-managed-interface;
      };
      headscale-dual-vpn-eval = import ./tests/headscale-dual-vpn-eval.nix {
        inherit pkgs lib homelabModules;
        nixosSystem = lib.nixosSystem;
        orchestrationModule = orchestrationModules.deployd;
      };
      vps-headscale-canary-prep-eval = import ./tests/vps-headscale-canary-prep-eval.nix {
        inherit pkgs lib;
        nixosConfig = self.nixosConfigurations.vps.config;
      };
      dawnstar-headscale-client-prep-eval = import ./tests/dawnstar-headscale-client-prep-eval.nix {
        inherit pkgs lib;
        nixosConfig = self.nixosConfigurations.dawnstar.config;
      };
      extension-schema-fixtures = let
        python = pkgs.python3.withPackages (ps: [ps.jsonschema]);
      in
        pkgs.runCommand "extension-schema-fixtures" {} ''
          ${python}/bin/python ${./scripts/validate-extension-schemas.py} \
            ${./schemas/extensions/source-registry-v1alpha1.schema.json} ${./tests/fixtures/extensions/source-registry.sample.json} \
            ${./schemas/extensions/instance-v1alpha1.schema.json} ${./tests/fixtures/extensions/instance.sample.json} \
            ${./schemas/extensions/pack-metadata-v1alpha1.schema.json} ${./tests/fixtures/extensions/pack-metadata.sample.json} \
            ${./schemas/extensions/extension-ir-v1alpha1.schema.json} ${./tests/fixtures/extensions/extension-ir.sample.json} \
            ${./schemas/extensions/generic-web-flake-app-settings-v1alpha1.schema.json} ${./tests/fixtures/extensions/generic-web-flake-app-settings.valid.json} \
            ${./schemas/extensions/source-registry-v1alpha1.schema.json} ${./extensions/sources.json} \
            --dir-schema ${./schemas/extensions/instance-v1alpha1.schema.json} ${./extensions/instances} \
            --cross-check \
            ${./tests/fixtures/extensions/source-registry.sample.json} \
            ${./tests/fixtures/extensions/instance.sample.json} \
            ${./tests/fixtures/extensions/pack-metadata.sample.json} \
            ${./tests/fixtures/extensions/extension-ir.sample.json}
          touch $out
        '';
      generic-web-flake-app-schema = import ./tests/generic-web-flake-app-schema.nix {inherit pkgs;};
      generic-web-flake-app-renderer = import ./tests/generic-web-flake-app-renderer.nix {inherit pkgs;};
      generic-web-flake-app-resolver = import ./tests/generic-web-flake-app-resolver.nix {inherit pkgs;};
      trusted-service-action-schema-fixtures = let
        python = pkgs.python3.withPackages (ps: [ps.jsonschema]);
      in
        pkgs.runCommand "trusted-service-action-schema-fixtures" {} ''
          ${python}/bin/python ${./scripts/validate-extension-schemas.py} \
            ${./schemas/actions/service-action-registry-v1alpha1.schema.json} ${./tests/fixtures/actions/service-action-registry.sample.json} \
            ${./schemas/actions/service-action-registry-v1alpha1.schema.json} ${./actions/registry.json}
          touch $out
        '';
      extension-authoritative-nfc-music-proxy-canary = let
        python = pkgs.python3.withPackages (ps: [ps.jsonschema]);
      in
        pkgs.runCommand "extension-authoritative-nfc-music-proxy-canary" {} ''
          ${python}/bin/python ${./scripts/validate-extension-schemas.py} \
            ${./schemas/extensions/source-registry-v1alpha1.schema.json} ${./extensions/sources.json} \
            ${./schemas/extensions/instance-v1alpha1.schema.json} ${./extensions/instances/nfc-music-proxy-canary.json} \
            ${./schemas/extensions/pack-metadata-v1alpha1.schema.json} ${./extensions/packs/nfc-music-proxy/metadata.json} \
            ${./schemas/extensions/extension-ir-v1alpha1.schema.json} ${./extensions/ir/nfc-music-proxy-canary.json} \
            --dir-schema ${./schemas/extensions/instance-v1alpha1.schema.json} ${./extensions/instances} \
            --cross-check \
            ${./extensions/sources.json} \
            ${./extensions/instances/nfc-music-proxy-canary.json} \
            ${./extensions/packs/nfc-music-proxy/metadata.json} \
            ${./extensions/ir/nfc-music-proxy-canary.json}
          touch $out
        '';
      extension-authoritative-agent-registry-canary = let
        python = pkgs.python3.withPackages (ps: [ps.jsonschema]);
      in
        pkgs.runCommand "extension-authoritative-agent-registry-canary" {} ''
          ${python}/bin/python ${./scripts/validate-extension-schemas.py} \
            ${./schemas/extensions/source-registry-v1alpha1.schema.json} ${./extensions/sources.json} \
            ${./schemas/extensions/instance-v1alpha1.schema.json} ${./extensions/instances/agent-registry-canary.json} \
            ${./schemas/extensions/pack-metadata-v1alpha1.schema.json} ${./extensions/packs/agent-registry/metadata.json} \
            ${./schemas/extensions/extension-ir-v1alpha1.schema.json} ${./extensions/ir/agent-registry-canary.json} \
            --dir-schema ${./schemas/extensions/instance-v1alpha1.schema.json} ${./extensions/instances} \
            --cross-check \
            ${./extensions/sources.json} \
            ${./extensions/instances/agent-registry-canary.json} \
            ${./extensions/packs/agent-registry/metadata.json} \
            ${./extensions/ir/agent-registry-canary.json}
          touch $out
        '';
      extension-authoritative-music-playlists-canary = let
        python = pkgs.python3.withPackages (ps: [ps.jsonschema]);
      in
        pkgs.runCommand "extension-authoritative-music-playlists-canary" {} ''
          ${python}/bin/python ${./scripts/validate-extension-schemas.py} \
            ${./schemas/extensions/source-registry-v1alpha1.schema.json} ${./extensions/sources.json} \
            ${./schemas/extensions/instance-v1alpha1.schema.json} ${./extensions/instances/music-playlists-canary.json} \
            ${./schemas/extensions/pack-metadata-v1alpha1.schema.json} ${./extensions/packs/music-playlists/metadata.json} \
            ${./schemas/extensions/extension-ir-v1alpha1.schema.json} ${./extensions/ir/music-playlists-canary.json} \
            --dir-schema ${./schemas/extensions/instance-v1alpha1.schema.json} ${./extensions/instances} \
            --cross-check \
            ${./extensions/sources.json} \
            ${./extensions/instances/music-playlists-canary.json} \
            ${./extensions/packs/music-playlists/metadata.json} \
            ${./extensions/ir/music-playlists-canary.json}
          touch $out
        '';
      trusted-service-action-schema-conditions = import ./tests/trusted-service-action-schema-conditions.nix {inherit pkgs;};
      trusted-service-action-runner-guardrails = import ./tests/trusted-service-action-runner-guardrails.nix {inherit pkgs;};
      extensions-prototype-wellness = import ./tests/extensions-prototype-wellness.nix {
        inherit pkgs;
        extensionsPrototypeModule = homelabModules.extensions-prototype;
      };
      extensions-prototype-authoritative-wellness = import ./tests/extensions-prototype-authoritative-wellness.nix {
        inherit pkgs;
        extensionsPrototypeModule = homelabModules.extensions-prototype;
      };
      extensions-prototype-authoritative-nfc-music-proxy-canary = import ./tests/extensions-prototype-authoritative-nfc-music-proxy-canary.nix {
        inherit pkgs;
        extensionsPrototypeModule = homelabModules.extensions-prototype;
      };
      extensions-prototype-authoritative-agent-registry-canary = import ./tests/extensions-prototype-authoritative-agent-registry-canary.nix {
        inherit pkgs;
        extensionsPrototypeModule = homelabModules.extensions-prototype;
      };
      extensions-prototype-authoritative-music-playlists-canary = import ./tests/extensions-prototype-authoritative-music-playlists-canary.nix {
        inherit pkgs;
        extensionsPrototypeModule = homelabModules.extensions-prototype;
      };
      extensions-prototype-generic-web-flake-app = import ./tests/extensions-prototype-generic-web-flake-app.nix {
        inherit pkgs;
        extensionsPrototypeModule = homelabModules.extensions-prototype;
      };
      extensions-prototype-music-playlists-canary-runtime = import ./tests/extensions-prototype-music-playlists-canary-runtime.nix {
        inherit pkgs;
        extensionsPrototypeModule = homelabModules.extensions-prototype;
      };
      extensions-prototype-nfc-canary-secret-bootstrap = import ./tests/extensions-prototype-nfc-canary-secret-bootstrap.nix {
        inherit pkgs;
        extensionsPrototypeModule = homelabModules.extensions-prototype;
        secretsInterfaceModule = self.nixosModules.homelab-secrets-interface;
      };
      dawnstar-nfc-canary-host-prep = import ./tests/dawnstar-nfc-canary-host-prep.nix {
        inherit pkgs;
        nixosConfig = self.nixosConfigurations.dawnstar.config;
      };
      dawnstar-agent-tracker-firewall-guards = import ./tests/dawnstar-agent-tracker-firewall-guards.nix {
        inherit pkgs;
        nixosConfig = self.nixosConfigurations.dawnstar.config;
      };
      authelia-core-public-edge-eval = import ./tests/authelia-core-public-edge-eval.nix {
        inherit pkgs;
        nixosConfig = self.nixosConfigurations.dawnstar.config;
      };
      core-domains-multi-zone-eval = import ./tests/core-domains-multi-zone-eval.nix {
        inherit pkgs lib;
        nixosSystem = lib.nixosSystem;
        dawnstarConfig = self.nixosConfigurations.dawnstar.config;
        coreDomainsModule = self.nixosModules.homelab-core-domains;
        servicesModule = homelabModules.services;
        serviceRegistryModule = homelabModules.service-registry;
        lanHttpsProxyModule = homelabModules.lan-https-proxy;
        routerModule = homelabModules.router;
        firewallModule = homelabModules.firewall;
        netnsModule = homelabModules.netns;
      };
      core-cloudflare-dns-sync-eval = import ./tests/core-cloudflare-dns-sync-eval.nix {
        inherit pkgs lib;
        nixosSystem = lib.nixosSystem;
        dawnstarConfig = self.nixosConfigurations.dawnstar.config;
        vpsConfig = self.nixosConfigurations.vps.config;
        coreDomainsModule = self.nixosModules.homelab-core-domains;
        cloudflareDnsSyncModule = self.nixosModules.homelab-core-cloudflare-dns-sync;
        servicesModule = homelabModules.services;
        serviceRegistryModule = homelabModules.service-registry;
        lanHttpsProxyModule = homelabModules.lan-https-proxy;
        routerModule = homelabModules.router;
        firewallModule = homelabModules.firewall;
        netnsModule = homelabModules.netns;
      };
      core-acme-per-zone-eval = import ./tests/core-acme-per-zone-eval.nix {
        inherit pkgs lib;
        nixosSystem = lib.nixosSystem;
        dawnstarConfig = self.nixosConfigurations.dawnstar.config;
        coreDomainsModule = self.nixosModules.homelab-core-domains;
        lanHttpsProxyModule = homelabModules.lan-https-proxy;
        routerModule = homelabModules.router;
        firewallModule = homelabModules.firewall;
        netnsModule = homelabModules.netns;
      };
      core-services-alias-publication-eval = import ./tests/core-services-alias-publication-eval.nix {
        inherit pkgs lib;
        nixosSystem = lib.nixosSystem;
        coreDomainsModule = self.nixosModules.homelab-core-domains;
        servicesModule = homelabModules.services;
        serviceRegistryModule = homelabModules.service-registry;
        lanHttpsProxyModule = homelabModules.lan-https-proxy;
        routerModule = homelabModules.router;
        firewallModule = homelabModules.firewall;
        netnsModule = homelabModules.netns;
      };
      brolabs-hello-canary-prep-eval = import ./tests/brolabs-hello-canary-prep-eval.nix {
        inherit pkgs lib;
        nixosSystem = lib.nixosSystem;
        dawnstarConfig = self.nixosConfigurations.dawnstar.config;
        vpsConfig = self.nixosConfigurations.vps.config;
        sopsModule = self.nixosModules.sops;
        coreDomainsModule = self.nixosModules.homelab-core-domains;
        cloudflareDnsSyncModule = self.nixosModules.homelab-core-cloudflare-dns-sync;
        servicesModule = homelabModules.services;
        serviceRegistryModule = homelabModules.service-registry;
        lanHttpsProxyModule = homelabModules.lan-https-proxy;
        routerModule = homelabModules.router;
        firewallModule = homelabModules.firewall;
        netnsModule = homelabModules.netns;
        helloWorldModule = homelabModules.hello-world;
        secretsModule = homelabModules.secrets;
        secretsInterfaceModule = self.nixosModules.homelab-secrets-interface;
      };
      broccoli-labs-site-eval = import ./tests/broccoli-labs-site-eval.nix {
        inherit pkgs;
        dawnstarConfig = self.nixosConfigurations.dawnstar.config;
        vpsConfig = self.nixosConfigurations.vps.config;
      };
      fulfill-ai-secret-helper = import ./tests/fulfill-ai-secret-helper.nix {
        inherit pkgs;
      };
      dawnstar-nfc-canary-activation-vm = import ./tests/dawnstar-nfc-canary-activation-vm.nix {
        inherit pkgs home-manager-core;
        extensionsPrototypeModule = homelabModules.extensions-prototype;
        secretsInterfaceModule = self.nixosModules.homelab-secrets-interface;
        compatExtensionsModule = self.nixosModules.homelab-namespace-compat-extensions;
      };
      extensions-prototype-state-dirs = import ./tests/extensions-prototype-state-dirs.nix {
        inherit pkgs;
        extensionsPrototypeModule = homelabModules.extensions-prototype;
      };
      extensions-prototype-publish-lan = import ./tests/extensions-prototype-publish-lan.nix {
        inherit pkgs;
        extensionsPrototypeModule = homelabModules.extensions-prototype;
        servicesModule = homelabModules.services;
        serviceRegistryModule = homelabModules.service-registry;
        lanHttpsProxyModule = homelabModules.lan-https-proxy;
        routerModule = homelabModules.router;
        firewallModule = homelabModules.firewall;
        netnsModule = homelabModules.netns;
      };
      extensions-prototype-secret-requests = import ./tests/extensions-prototype-secret-requests.nix {
        inherit pkgs;
        extensionsPrototypeModule = homelabModules.extensions-prototype;
        secretsInterfaceModule = self.nixosModules.homelab-secrets-interface;
      };
      extensions-prototype-secret-consumption = import ./tests/extensions-prototype-secret-consumption.nix {
        inherit pkgs;
        extensionsPrototypeModule = homelabModules.extensions-prototype;
      };
      extensions-prototype-identifier-validation = import ./tests/extensions-prototype-identifier-validation.nix {
        inherit pkgs;
        extensionsPrototypeModule = homelabModules.extensions-prototype;
      };
      extensions-prototype-wellness-e2e = import ./tests/extensions-prototype-wellness-e2e.nix {
        inherit pkgs;
        extensionsPrototypeModule = homelabModules.extensions-prototype;
        secretsInterfaceModule = self.nixosModules.homelab-secrets-interface;
      };
      extensions-prototype-nfc-music-proxy-e2e = import ./tests/extensions-prototype-nfc-music-proxy-e2e.nix {
        inherit pkgs;
        extensionsPrototypeModule = homelabModules.extensions-prototype;
        secretsInterfaceModule = self.nixosModules.homelab-secrets-interface;
      };
      extensions-prototype-nfc-music-proxy-ops = import ./tests/extensions-prototype-nfc-music-proxy-ops.nix {
        inherit pkgs;
        extensionsPrototypeModule = homelabModules.extensions-prototype;
        servicesModule = homelabModules.services;
        serviceRegistryModule = homelabModules.service-registry;
        lanHttpsProxyModule = homelabModules.lan-https-proxy;
        routerModule = homelabModules.router;
        firewallModule = homelabModules.firewall;
        netnsModule = homelabModules.netns;
        backupsModule = homelabModules.backups;
      };
      trusted-service-action-nfc-music-proxy = import ./tests/trusted-service-action-nfc-music-proxy.nix {
        inherit pkgs;
        extensionsPrototypeModule = homelabModules.extensions-prototype;
      };
      trusted-service-action-fake-radarr-search = import ./tests/trusted-service-action-fake-radarr-search.nix {inherit pkgs;};
    };

    formatter.${system} = pkgs.alejandra;
  };
}
