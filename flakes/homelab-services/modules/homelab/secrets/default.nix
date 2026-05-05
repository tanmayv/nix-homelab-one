{
  config,
  lib,
  ...
}: let
  cfg = config.homelab.secrets;
  acmeEnabled = config.security.acme.acceptTerms or false;
in {
  options.homelab.secrets = {
    enable = lib.mkEnableOption "sops-nix-backed secrets for homelab services";

    defaultSopsFile = lib.mkOption {
      type = lib.types.nullOr lib.types.path;
      default = null;
      description = "Default SOPS YAML file for this host (e.g. ./secrets/trusted/cloudflare.yaml).";
    };

    ageKeyFile = lib.mkOption {
      type = lib.types.nullOr lib.types.path;
      default = null;
      description = "Path to an age private key file on the target machine (optional).";
    };

    cloudflare = {
      enable = lib.mkEnableOption "Cloudflare DNS API token secret (ACME DNS-01)";

      sopsFile = lib.mkOption {
        type = lib.types.nullOr lib.types.path;
        default = cfg.defaultSopsFile;
        description = "SOPS YAML file that contains `cloudflare_dns_api_token`.";
      };

      key = lib.mkOption {
        type = lib.types.str;
        default = "cloudflare_dns_api_token";
        description = "Key name within the SOPS YAML file.";
      };

      credentialsFile = lib.mkOption {
        type = lib.types.path;
        readOnly = true;
        default = config.sops.templates.cloudflare-dns-env.path;
        description = "Rendered env file containing CLOUDFLARE_DNS_API_TOKEN for ACME.";
      };
    };

    homeAssistant = {
      enable = lib.mkEnableOption "Home Assistant long-lived access token secret for local CLI helpers";

      sopsFile = lib.mkOption {
        type = lib.types.nullOr lib.types.path;
        default = cfg.defaultSopsFile;
        description = "SOPS YAML file that contains the Home Assistant long-lived access token.";
      };

      key = lib.mkOption {
        type = lib.types.str;
        default = "home_assistant_long_lived_token";
        description = "Key name within the SOPS YAML file.";
      };

      tokenFile = lib.mkOption {
        type = lib.types.path;
        readOnly = true;
        default = config.sops.secrets.home_assistant_long_lived_token.path;
        description = "Rendered secret file containing the Home Assistant long-lived access token.";
      };
    };
  };

  config = lib.mkIf cfg.enable {
    assertions = [
      {
        assertion = cfg.defaultSopsFile != null;
        message = "homelab.secrets.defaultSopsFile must be set when homelab.secrets.enable = true.";
      }
    ];

    sops.defaultSopsFile = lib.mkDefault cfg.defaultSopsFile;
    sops.age.keyFile = lib.mkIf (cfg.ageKeyFile != null) (lib.mkDefault cfg.ageKeyFile);

    sops.secrets.cloudflare_dns_api_token = lib.mkIf cfg.cloudflare.enable {
      sopsFile = cfg.cloudflare.sopsFile;
      key = cfg.cloudflare.key;
    };

    sops.secrets.home_assistant_long_lived_token = lib.mkIf cfg.homeAssistant.enable {
      sopsFile = cfg.homeAssistant.sopsFile;
      key = cfg.homeAssistant.key;
      group = "users";
      mode = "0440";
    };

    sops.templates.cloudflare-dns-env = lib.mkIf cfg.cloudflare.enable {
      content = ''
        CLOUDFLARE_DNS_API_TOKEN=${config.sops.placeholder.cloudflare_dns_api_token}
        CLOUDFLARE_API_TOKEN=${config.sops.placeholder.cloudflare_dns_api_token}
      '';
      owner =
        if acmeEnabled
        then "acme"
        else "root";
      group =
        if acmeEnabled
        then "acme"
        else "root";
      mode = "0400";
    };
  };
}
