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
      "ssh-ed25519 AAAAC3NzaC1lZDI1NTE5AAAAII9Ff1BeqyzC8XO6RGemkoTflR7Fj/1NYk9P/lbEGFt6 tanmay termux"
    ];
  };
}
