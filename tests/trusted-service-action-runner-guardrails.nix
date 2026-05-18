{pkgs}: let
  python = pkgs.python3.withPackages (ps: [ps.jsonschema]);
  mismatchRegistry = pkgs.writeText "trusted-action-mismatch-registry.json" (builtins.toJSON {
    apiVersion = "homelab.service-actions/v1alpha1";
    kind = "ServiceActionRegistry";
    actions = [
      {
        id = "media.nfc-music-proxy.list_tags";
        service = "nfc-music-proxy";
        instanceId = "wrong-instance";
        description = "bad instance linkage";
        runner = {
          type = "control-plane-handler";
          handler = "nfc-music-proxy";
          serviceName = "app";
          portName = "http";
        };
        requiredSecrets = ["proxy-token"];
        authScope = "actions:read:nfc-music-proxy";
        confirmation = "none";
        auditFields = ["requestId"];
        inputSchema = {
          type = "object";
          additionalProperties = false;
          properties = {};
        };
        outputSchema = {
          type = "object";
        };
      }
    ];
  });
  wrongSecretRegistry = pkgs.writeText "trusted-action-wrong-secret-registry.json" (builtins.toJSON {
    apiVersion = "homelab.service-actions/v1alpha1";
    kind = "ServiceActionRegistry";
    actions = [
      {
        id = "media.nfc-music-proxy.list_tags";
        service = "nfc-music-proxy";
        instanceId = "nfc-music-proxy-main";
        description = "bad secret linkage";
        runner = {
          type = "control-plane-handler";
          handler = "nfc-music-proxy";
          serviceName = "app";
          portName = "http";
        };
        requiredSecrets = ["not-proxy-token"];
        authScope = "actions:read:nfc-music-proxy";
        confirmation = "none";
        auditFields = ["requestId"];
        inputSchema = {
          type = "object";
          additionalProperties = false;
          properties = {};
        };
        outputSchema = {
          type = "object";
        };
      }
    ];
  });
  wrongServiceRegistry = pkgs.writeText "trusted-action-wrong-service-registry.json" (builtins.toJSON {
    apiVersion = "homelab.service-actions/v1alpha1";
    kind = "ServiceActionRegistry";
    actions = [
      {
        id = "media.nfc-music-proxy.list_tags";
        service = "radarr";
        instanceId = "nfc-music-proxy-main";
        description = "bad service linkage";
        runner = {
          type = "control-plane-handler";
          handler = "nfc-music-proxy";
          serviceName = "app";
          portName = "http";
        };
        requiredSecrets = ["proxy-token"];
        authScope = "actions:read:nfc-music-proxy";
        confirmation = "none";
        auditFields = ["requestId"];
        inputSchema = {
          type = "object";
          additionalProperties = false;
          properties = {};
        };
        outputSchema = {
          type = "object";
        };
      }
    ];
  });
  instanceFile = pkgs.writeText "trusted-action-instance.json" (builtins.toJSON {
    apiVersion = "homelab.instance/v1alpha1";
    kind = "ExtensionInstance";
    instanceId = "nfc-music-proxy-main";
    enabled = true;
    targetHost = "dawnstar";
    sourceId = "nfc-music-proxy-pack";
    revision = "0123456789abcdef0123456789abcdef01234567";
    packId = "nfc-music-proxy";
    settings = {};
    logicalSecrets = {
      proxy-token = "nfc-music-proxy-token";
    };
  });
  irFile = pkgs.writeText "trusted-action-ir.json" (builtins.toJSON {
    apiVersion = "extension-ir/v1alpha1";
    kind = "ExtensionIR";
    instanceId = "nfc-music-proxy-main";
    services = [
      {
        name = "app";
        runtime = {
          type = "package-command";
          command = ["/run/current-system/sw/bin/true"];
        };
        ports = [
          {
            name = "http";
            containerPort = 18087;
            protocol = "tcp";
          }
        ];
        secretRefs = [
          {
            logicalName = "proxy-token";
            secretId = "nfc-music-proxy-token";
          }
        ];
      }
    ];
  });
  mismatchedIrFile = pkgs.writeText "trusted-action-mismatched-ir.json" (builtins.toJSON {
    apiVersion = "extension-ir/v1alpha1";
    kind = "ExtensionIR";
    instanceId = "wrong-ir-instance";
    services = [
      {
        name = "app";
        runtime = {
          type = "package-command";
          command = ["/run/current-system/sw/bin/true"];
        };
        ports = [
          {
            name = "http";
            containerPort = 18087;
            protocol = "tcp";
          }
        ];
        secretRefs = [
          {
            logicalName = "proxy-token";
            secretId = "nfc-music-proxy-token";
          }
        ];
      }
    ];
  });
in
  pkgs.runCommand "trusted-service-action-runner-guardrails" {} ''
    set -euo pipefail

    ! ${python}/bin/python ${../scripts/invoke-service-action.py} \
      --registry ${mismatchRegistry} \
      --instance ${instanceFile} \
      --ir ${irFile} \
      --action-id media.nfc-music-proxy.list_tags \
      --input-json '{}' \
      > /tmp/mismatch.out 2> /tmp/mismatch.err
    grep -F 'action instanceId does not match instance/IR identity' /tmp/mismatch.err

    ! ${python}/bin/python ${../scripts/invoke-service-action.py} \
      --registry ${wrongSecretRegistry} \
      --instance ${instanceFile} \
      --ir ${mismatchedIrFile} \
      --action-id media.nfc-music-proxy.list_tags \
      --input-json '{}' \
      > /tmp/mismatched-ir.out 2> /tmp/mismatched-ir.err
    grep -F 'instance/IR identity mismatch' /tmp/mismatched-ir.err

    ! ${python}/bin/python ${../scripts/invoke-service-action.py} \
      --registry ${wrongSecretRegistry} \
      --instance ${instanceFile} \
      --ir ${irFile} \
      --action-id media.nfc-music-proxy.list_tags \
      --input-json '{}' \
      > /tmp/wrong-secret.out 2> /tmp/wrong-secret.err
    grep -F 'must require exactly the logical secret proxy-token' /tmp/wrong-secret.err

    ! ${python}/bin/python ${../scripts/invoke-service-action.py} \
      --registry ${wrongServiceRegistry} \
      --instance ${instanceFile} \
      --ir ${irFile} \
      --action-id media.nfc-music-proxy.list_tags \
      --input-json '{}' \
      > /tmp/wrong-service.out 2> /tmp/wrong-service.err
    grep -F 'requires service=nfc-music-proxy' /tmp/wrong-service.err

    touch $out
  ''
