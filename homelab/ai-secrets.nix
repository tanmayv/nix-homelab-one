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
      restartUnits = [ "forgejo-bootstrap-admin.service" ];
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
