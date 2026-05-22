{
  dawnstar = {
    network = {
      domain = {
        base = "mundus.in";
      };
    };
    ssh = {
      root = {
        authorizedKeys = [];
      };
      tanmay = {
        authorizedKeys = [];
      };
    };
  };
  vps = {
    ssh = {
      root = {
        authorizedKeys = [];
      };
      tanmay = {
        authorizedKeys = [
          "ssh-ed25519 AAAAC3NzaC1lZDI1NTE5AAAAIG6GPepV+XIWD/fFDX1LMA13LN1yd2WM6iMAZtaZELhX 12tanmayvijay@gmail.com"
        ];
      };
    };
  };
}
