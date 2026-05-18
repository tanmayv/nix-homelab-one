{pkgs, ...}: let
  nfcMusicProxyPython = pkgs.python3.withPackages (ps: [ps.aiohttp]);
  runNfcMusicProxyRealCanary = pkgs.writeShellScriptBin "run-nfc-music-proxy-real-canary" ''
    exec ${nfcMusicProxyPython}/bin/python3 ${../../../source-code/nfc-music-proxy/proxy.py} "$@"
  '';
in {
  environment.systemPackages = [runNfcMusicProxyRealCanary];

  homelab.extensionsPrototype.enable = false;
}
