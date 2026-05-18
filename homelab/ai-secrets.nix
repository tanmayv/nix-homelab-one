{
  # AI-managed secret requests.
  # Root fulfills them by creating/updating encrypted files under secrets/trusted/ai/.

  requests = {
    forgejo-initial-admin-password = {
      app = "forgejo";
      key = "tanmay_user_password";
      owner = "root";
      group = "root";
      mode = "0400";
      path = "/run/secrets/forgejo-initial-admin-password";
      restartUnits = ["forgejo-bootstrap-admin.service"];
    };

    prowlarr-nzbgeek-api-key = {
      app = "prowlarr";
      key = "nzbgeek_api_key";
      owner = "root";
      group = "root";
      mode = "0400";
      path = "/run/secrets/prowlarr-nzbgeek-api-key";
      restartUnits = ["prowlarr-configure-nzbgeek.service"];
    };

    music-assistant-home-assistant-token = {
      app = "music-assistant";
      key = "home_assistant_token";
      owner = "hass";
      group = "hass";
      mode = "0400";
      path = "/run/secrets/music-assistant-home-assistant-token";
      restartUnits = ["home-assistant.service"];
    };

    music-assistant-token = {
      app = "music-assistant";
      key = "mass_token";
      owner = "nfc-music-proxy";
      group = "nfc-music-proxy";
      mode = "0400";
      path = "/run/secrets/music-assistant-token";
      restartUnits = ["nfc-music-proxy.service"];
    };

    nfc-music-proxy-token = {
      app = "nfc-music-proxy";
      key = "proxy_token";
      owner = "nfc-music-proxy";
      group = "nfc-music-proxy";
      mode = "0400";
      path = "/run/secrets/nfc-music-proxy-token";
      restartUnits = ["nfc-music-proxy.service"];
    };

    nfc-music-proxy-canary-token = {
      app = "nfc-music-proxy";
      key = "proxy_token";
      owner = "root";
      group = "root";
      mode = "0400";
      path = "/run/secrets/nfc-music-proxy-canary-token";
      restartUnits = [];
      description = "canary runtime alias for the existing nfc proxy token";
    };

    beets-acoustid-api-key = {
      app = "beets";
      key = "acoustid_api_key";
      owner = "tanmay";
      group = "users";
      mode = "0400";
      path = "/run/secrets/beets-acoustid-api-key";
      restartUnits = [];
    };

    slskd-env = {
      app = "slskd";
      key = "env_file";
      # Owned by root because systemd reads EnvironmentFile= before
      # dropping privileges; the slskd unit runs as user `slskd`.
      owner = "root";
      group = "root";
      mode = "0400";
      path = "/run/secrets/slskd-env";
      restartUnits = ["slskd.service"];
    };

    # Example:
    # jellyfin-smtp-password = {
    #   app = "jellyfin";
    #   key = "smtp_password";
    #   owner = "jellyfin";
    #   group = "jellyfin";
    #   mode = "0400";
    #   path = "/run/secrets/jellyfin-smtp-password";
    #   restartUnits = [ "jellyfin.service" ];
    # };
  };
}
