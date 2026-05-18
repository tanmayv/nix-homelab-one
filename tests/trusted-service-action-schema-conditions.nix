{pkgs}: let
  python = pkgs.python3.withPackages (ps: [ps.jsonschema]);
  invalidServiceHttp = pkgs.writeText "invalid-service-http-action.json" (builtins.toJSON {
    apiVersion = "homelab.service-actions/v1alpha1";
    kind = "ServiceActionRegistry";
    actions = [
      {
        id = "media.radarr.search_movie";
        service = "radarr";
        description = "missing service-http requirements";
        runner = {
          type = "service-http";
        };
        requiredSecrets = ["radarr-api-key"];
        authScope = "media:read:radarr";
        confirmation = "none";
        auditFields = ["requestId"];
        inputSchema = {type = "object";};
        outputSchema = {type = "object";};
      }
    ];
  });
  invalidHandler = pkgs.writeText "invalid-control-plane-handler-action.json" (builtins.toJSON {
    apiVersion = "homelab.service-actions/v1alpha1";
    kind = "ServiceActionRegistry";
    actions = [
      {
        id = "media.nfc-music-proxy.list_tags";
        service = "nfc-music-proxy";
        description = "missing handler";
        runner = {
          type = "control-plane-handler";
          serviceName = "app";
          portName = "http";
        };
        requiredSecrets = ["proxy-token"];
        authScope = "actions:read:nfc-music-proxy";
        confirmation = "none";
        auditFields = ["requestId"];
        inputSchema = {type = "object";};
        outputSchema = {type = "object";};
      }
    ];
  });
  invalidCli = pkgs.writeText "invalid-cli-action.json" (builtins.toJSON {
    apiVersion = "homelab.service-actions/v1alpha1";
    kind = "ServiceActionRegistry";
    actions = [
      {
        id = "ops.example.run";
        service = "example";
        description = "missing command";
        runner = {
          type = "cli";
        };
        requiredSecrets = [];
        authScope = "actions:write:example";
        confirmation = "always";
        auditFields = ["requestId"];
        inputSchema = {type = "object";};
        outputSchema = {type = "object";};
      }
    ];
  });
  invalidPath = pkgs.writeText "invalid-path-action.json" (builtins.toJSON {
    apiVersion = "homelab.service-actions/v1alpha1";
    kind = "ServiceActionRegistry";
    actions = [
      {
        id = "media.radarr.search_movie";
        service = "radarr";
        description = "invalid upstream path";
        runner = {
          type = "service-http";
          serviceName = "app";
          portName = "http";
        };
        requiredSecrets = ["radarr-api-key"];
        allowedUpstreamRequests = [
          {
            method = "GET";
            path = "/api/v3/movie/lookup?term={query}";
          }
        ];
        authScope = "media:read:radarr";
        confirmation = "none";
        auditFields = ["requestId"];
        inputSchema = {type = "object";};
        outputSchema = {type = "object";};
      }
    ];
  });
in
  pkgs.runCommand "trusted-service-action-schema-conditions" {} ''
    set -euo pipefail

    ! ${python}/bin/python ${../scripts/validate-extension-schemas.py} \
      ${../schemas/actions/service-action-registry-v1alpha1.schema.json} ${invalidServiceHttp} \
      > /tmp/service-http.out 2> /tmp/service-http.err
    grep -F 'allowedUpstreamRequests' /tmp/service-http.err

    ! ${python}/bin/python ${../scripts/validate-extension-schemas.py} \
      ${../schemas/actions/service-action-registry-v1alpha1.schema.json} ${invalidHandler} \
      > /tmp/handler.out 2> /tmp/handler.err
    grep -F 'handler' /tmp/handler.err

    ! ${python}/bin/python ${../scripts/validate-extension-schemas.py} \
      ${../schemas/actions/service-action-registry-v1alpha1.schema.json} ${invalidCli} \
      > /tmp/cli.out 2> /tmp/cli.err
    grep -F 'command' /tmp/cli.err

    ! ${python}/bin/python ${../scripts/validate-extension-schemas.py} \
      ${../schemas/actions/service-action-registry-v1alpha1.schema.json} ${invalidPath} \
      > /tmp/path.out 2> /tmp/path.err
    grep -F 'allowedUpstreamRequests.0.path' /tmp/path.err

    touch $out
  ''
