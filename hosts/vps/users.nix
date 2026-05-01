{pkgs, ...}: {
  security.sudo.extraRules = [
    {
      users = ["tanmay"];
      commands = [
        {
          command = "ALL";
          options = ["NOPASSWD"];
        }
      ];
    }
  ];

  users.users.tanmay = {
    isNormalUser = true;
    description = "Tanmay";
    shell = pkgs.zsh;
    extraGroups = [
      "wheel"
    ];

    openssh.authorizedKeys.keys = [
      "ssh-ed25519 AAAAC3NzaC1lZDI1NTE5AAAAIAwX+q71xjtrNX6x9bOcmIjD/vVVGp1CqiSHfXpzeiI2 KEYLESS ENTRY VPS"
    ];
  };
}
