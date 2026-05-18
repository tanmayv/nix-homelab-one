{pkgs, agentRegistry, ...}: let
  nfcMusicProxyPython = pkgs.python3.withPackages (ps: [ps.aiohttp]);
  runNfcMusicProxyRealCanary = pkgs.writeShellScriptBin "run-nfc-music-proxy-real-canary" ''
    exec ${nfcMusicProxyPython}/bin/python3 ${../../../source-code/nfc-music-proxy/proxy.py} "$@"
  '';
  runAgentRegistryCanary = pkgs.writeShellScriptBin "run-agent-registry-canary" ''
    exec ${agentRegistry.packages.${pkgs.stdenv.hostPlatform.system}.default}/bin/agent-registry "$@"
  '';
in {
  environment.systemPackages = [
    runNfcMusicProxyRealCanary
    runAgentRegistryCanary
  ];

  homelab.extensionsPrototype.enable = false;
}
