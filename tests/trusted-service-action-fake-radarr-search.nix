{pkgs}: let
  python = pkgs.python3.withPackages (ps: [ps.jsonschema]);
  fakeRadarr = pkgs.writeText "fake-radarr.py" ''
    import json
    import urllib.parse
    from http.server import BaseHTTPRequestHandler, ThreadingHTTPServer

    class Handler(BaseHTTPRequestHandler):
        def do_GET(self):
            parsed = urllib.parse.urlparse(self.path)
            query = urllib.parse.parse_qs(parsed.query)
            api_key = self.headers.get("X-Api-Key")
            with open("/tmp/fake-radarr-request.json", "w", encoding="utf-8") as f:
                json.dump({
                    "method": "GET",
                    "path": parsed.path,
                    "query": query,
                    "apiKey": api_key,
                }, f)
            if api_key != "radarr-secret":
                self.send_response(401)
                self.send_header("Content-Type", "application/json")
                self.end_headers()
                self.wfile.write(b'{"error":"unauthorized"}')
                return
            if parsed.path != "/api/v3/movie/lookup":
                self.send_response(404)
                self.send_header("Content-Type", "application/json")
                self.end_headers()
                self.wfile.write(b'{"error":"not found"}')
                return
            term = query.get("term", [""])[0]
            payload = [
                {
                    "title": "Arrival",
                    "year": 2016,
                    "tmdbId": 329865,
                    "overview": "should not be returned by the runner",
                    "queriedTerm": term,
                },
                {
                    "title": "Arrival: The Shorts",
                    "year": 2017,
                    "tmdbId": 999001,
                    "overview": "also should not be returned by the runner",
                    "queriedTerm": term,
                },
            ]
            body = json.dumps(payload).encode("utf-8")
            self.send_response(200)
            self.send_header("Content-Type", "application/json")
            self.send_header("Content-Length", str(len(body)))
            self.end_headers()
            self.wfile.write(body)

        def log_message(self, fmt, *args):
            pass

    ThreadingHTTPServer(("127.0.0.1", 18088), Handler).serve_forever()
  '';
  sourceRegistry = pkgs.writeText "trusted-action-radarr-sources.json" (builtins.toJSON {
    apiVersion = "homelab.extensions.sources/v1alpha1";
    kind = "SourceRegistry";
    sources = [
      {
        id = "radarr-pack";
        type = "git";
        url = "https://git.mundus.in/tanmay/homelab-pack-radarr.git";
        defaultBranch = "main";
        metadataPath = "homelab-pack.json";
        approvedRevisions = [
          {
            rev = "0123456789abcdef0123456789abcdef01234567";
            approvedAt = "2026-05-18T00:00:00Z";
            approvedBy = "tanmay";
          }
        ];
      }
    ];
  });
  instanceFile = pkgs.writeText "trusted-action-radarr-instance.json" (builtins.toJSON {
    apiVersion = "homelab.instance/v1alpha1";
    kind = "ExtensionInstance";
    instanceId = "radarr-main";
    enabled = true;
    targetHost = "dawnstar";
    sourceId = "radarr-pack";
    revision = "0123456789abcdef0123456789abcdef01234567";
    packId = "radarr";
    settings = {};
    logicalSecrets = {
      radarr-api-key = "radarr-api-key";
    };
  });
  packFile = pkgs.writeText "trusted-action-radarr-pack.json" (builtins.toJSON {
    apiVersion = "homelab.pack/v1alpha1";
    kind = "PackMetadata";
    packId = "radarr";
    packVersion = "0.1.0";
    lane = "generic-app";
    renderApiVersion = "extension-ir/v1alpha1";
    settingsSchemaPath = "schemas/settings.schema.json";
    renderer = {
      type = "executable";
      entry = "bin/render";
    };
    logicalSecrets = [
      {
        name = "radarr-api-key";
        required = true;
      }
    ];
  });
  irFile = pkgs.writeText "trusted-action-radarr-ir.json" (builtins.toJSON {
    apiVersion = "extension-ir/v1alpha1";
    kind = "ExtensionIR";
    instanceId = "radarr-main";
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
            containerPort = 18088;
            protocol = "tcp";
          }
        ];
        secretRefs = [
          {
            logicalName = "radarr-api-key";
            secretId = "radarr-api-key";
          }
        ];
      }
    ];
  });
  registryFile = pkgs.writeText "trusted-action-radarr-registry.json" (builtins.toJSON {
    apiVersion = "homelab.service-actions/v1alpha1";
    kind = "ServiceActionRegistry";
    actions = [
      {
        id = "media.radarr.search_movie";
        service = "radarr";
        instanceId = "radarr-main";
        description = "Search for a movie in Radarr without exposing the API key to AI.";
        runner = {
          type = "service-http";
          handler = "radarr-search";
          serviceName = "app";
          portName = "http";
        };
        requiredSecrets = ["radarr-api-key"];
        allowedUpstreamRequests = [
          {
            method = "GET";
            path = "/api/v3/movie/lookup";
          }
        ];
        authScope = "media:read:radarr";
        confirmation = "none";
        auditFields = ["requestId" "actionId" "query" "selectedTmdbId"];
        inputSchema = {
          type = "object";
          additionalProperties = false;
          required = ["query"];
          properties = {
            query = {
              type = "string";
              minLength = 1;
            };
          };
        };
        outputSchema = {
          type = "object";
          additionalProperties = false;
          required = ["ok" "actionId" "resultCount" "results"];
          properties = {
            ok = {type = "boolean";};
            actionId = {type = "string";};
            resultCount = {type = "integer";};
            results = {
              type = "array";
              items = {
                type = "object";
                additionalProperties = false;
                required = ["title" "year" "tmdbId"];
                properties = {
                  title = {type = "string";};
                  year = {type = "integer";};
                  tmdbId = {type = "integer";};
                };
              };
            };
          };
        };
      }
    ];
  });
  actionRunner = ../scripts/invoke-service-action.py;
in
  pkgs.testers.runNixOSTest {
    name = "trusted-service-action-fake-radarr-search";

    nodes.vm = {
      pkgs,
      ...
    }: {
      networking.hostName = "prototype-vm";
      system.stateVersion = "25.05";
      environment.systemPackages = [pkgs.curl pkgs.jq];

      system.activationScripts.fake-radarr-secret = ''
        mkdir -p /run/secrets
        printf 'radarr-secret\n' > /run/secrets/radarr-api-key
        chmod 0400 /run/secrets/radarr-api-key
      '';

      systemd.services.fake-radarr = {
        description = "Fake Radarr API for trusted action tests";
        wantedBy = ["multi-user.target"];
        after = ["network-online.target"];
        wants = ["network-online.target"];
        serviceConfig = {
          Type = "simple";
          ExecStart = "${pkgs.python3}/bin/python3 ${fakeRadarr}";
          Restart = "always";
          RestartSec = "1s";
        };
      };
    };

    testScript = ''
      start_all()

      vm.wait_for_unit("multi-user.target")
      vm.wait_for_unit("fake-radarr.service")
      vm.wait_for_open_port(18088)
      vm.fail("curl --max-time 2 -fsS http://127.0.0.1:18088/api/v3/movie/lookup?term=Arrival")

      vm.succeed("""${python}/bin/python ${actionRunner} --registry ${registryFile} --instance ${instanceFile} --ir ${irFile} --action-id media.radarr.search_movie --input-json '{"query":"Arrival"}' | tee /tmp/radarr-search.json | jq -e '.ok == true and .actionId == "media.radarr.search_movie" and .resultCount == 2 and .results[0].title == "Arrival" and .results[0].year == 2016 and .results[0].tmdbId == 329865 and .results[1].tmdbId == 999001'""")
      vm.fail("grep -F 'radarr-secret' /tmp/radarr-search.json")
      vm.fail("grep -F 'overview' /tmp/radarr-search.json")
      vm.succeed("""jq -e '.method == "GET" and .path == "/api/v3/movie/lookup" and .query.term == ["Arrival"] and .apiKey == "radarr-secret"' /tmp/fake-radarr-request.json""")
    '';
  }
