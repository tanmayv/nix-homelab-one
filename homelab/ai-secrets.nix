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

    authelia-jwt-secret = {
      app = "authelia";
      key = "jwt_secret";
      owner = "authelia";
      group = "authelia";
      mode = "0400";
      path = "/run/secrets/authelia-jwt-secret";
      restartUnits = ["authelia.service"];
      description = "Authelia JWT/identity validation secret for auth.mundus.in.";
    };

    authelia-storage-encryption-key = {
      app = "authelia";
      key = "storage_encryption_key";
      owner = "authelia";
      group = "authelia";
      mode = "0400";
      path = "/run/secrets/authelia-storage-encryption-key";
      restartUnits = ["authelia.service"];
      description = "Authelia storage encryption key for PostgreSQL-backed state.";
    };

    authelia-user-name = {
      app = "authelia";
      key = "user_name";
      owner = "root";
      group = "root";
      mode = "0400";
      path = "/run/secrets/authelia-user-name";
      restartUnits = ["authelia-users-database.service" "authelia.service"];
      description = "Initial Authelia username, for example tanmay.";
    };

    authelia-user-display-name = {
      app = "authelia";
      key = "user_display_name";
      owner = "root";
      group = "root";
      mode = "0400";
      path = "/run/secrets/authelia-user-display-name";
      restartUnits = ["authelia-users-database.service" "authelia.service"];
      description = "Initial Authelia display name, for example Tanmay.";
    };

    authelia-user-email = {
      app = "authelia";
      key = "user_email";
      owner = "root";
      group = "root";
      mode = "0400";
      path = "/run/secrets/authelia-user-email";
      restartUnits = ["authelia-users-database.service" "authelia.service"];
      description = "Initial Authelia login email address.";
    };

    authelia-user-password-hash = {
      app = "authelia";
      key = "user_password_hash";
      owner = "root";
      group = "root";
      mode = "0400";
      path = "/run/secrets/authelia-user-password-hash";
      restartUnits = ["authelia-users-database.service" "authelia.service"];
      description = "Initial Authelia Argon2id password hash; generate with authelia crypto hash generate argon2.";
    };

    headscale-dawnstar-preauth-key = {
      app = "headscale";
      key = "dawnstar_preauth_key";
      owner = "root";
      group = "root";
      mode = "0400";
      path = "/run/secrets/headscale-dawnstar-preauth-key";
      restartUnits = ["tailscaled.service"];
      description = "Metadata-only preauth key for unattended Dawnstar Tailscale join to the Headscale tailnet. Secret value must be fulfilled out-of-band.";
    };

    # TODO(headscale): design a VPS-compatible secret fulfillment path before
    # adding VPS-specific Headscale/Tailscale runtime secret requests here; this
    # request inventory is currently imported by the Dawnstar host flow.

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
