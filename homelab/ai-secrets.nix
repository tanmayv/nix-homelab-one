{
  # AI-managed secret requests.
  # Root fulfills them by creating/updating encrypted files under secrets/trusted/ai/.

  requests = {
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
