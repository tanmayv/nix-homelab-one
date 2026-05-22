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

  users.groups.media_users.gid = 1005;

  users.users.tanmay = {
    isNormalUser = true;
    description = "Tanmay";
    shell = pkgs.zsh;
    extraGroups = [
      "wheel"
      "media_users"
    ];
    openssh.authorizedKeys.keys = [
      "ssh-rsa AAAAB3NzaC1yc2EAAAADAQABAAACAQCjefZMs/4r3k02w2iEclD29EJMa0siYvRI2BFpAChZA8NxLKGvmSd0cS5G/m/yvKV3S7wZw4/AWlOyWV5M6B6B1U90j+EFODXMaX7PJWMi7V/geUnMA967Gov36m42F6SACCaWvW+XgOXN+dXKZMqhGIF0LVm3GvIxWU1N/lGrKtBSRu1qF3Ob7CdJe5+Oc21pkvrQfbqigOOnnQODvJCdc+clyNfDvwc4tDRImiY0GFuVZCakV3oGioSnfbCMNdiPsqWOgnOquXE5gMTYTFiuo/KKzACsmSe4oG6XosCQC6zB67xQJ0H+drx2BMB9c7E5N542B1xh/P+wNu0hWRe52fpKZtpkDbrj+omJPOwJIt1dpEHeNZzPPy5dGNXYqRQwv4Qid72LaDfgpaa9F1HaqCNK0nX+YM07N7Gph5eOiCTky2Ok5RPSspXQ7dK3Ao+kBOEHSmi3h2gHs2k0/UGKX6Vm4LI3ZamBYmUahuW9eV1ihaM9NYyD3n6lcj+7qAzkC0dKfEyqxGZh7oPrrAjRvY1ks/Wcm7sYjxD7KIXwZVsGjjUXanF5W05slBJK2FHNb5SzhzOelkg5z3BaDkgdeLLC6X//1Ecng7yQgkyvJd3jbnrI5zlzXDFhkSb/rK+00HDl4k2TEuwxmuATa6r9Od11qns8B1WS6d0yJNgKCQ== openpgp:0x41A0FDE3"
      "ssh-ed25519 AAAAC3NzaC1lZDI1NTE5AAAAIG6GPepV+XIWD/fFDX1LMA13LN1yd2WM6iMAZtaZELhX 12tanmayvijay@gmail.com"
      "ssh-ed25519 AAAAC3NzaC1lZDI1NTE5AAAAII9Ff1BeqyzC8XO6RGemkoTflR7Fj/1NYk9P/lbEGFt6 tanmay termux"
    ];
  };
}
