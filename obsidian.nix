# Obsidian LiveSync. CouchDB exists only as this service's backend:
# loopback-only, reached from outside solely through obsidian.bokaibi.com.
{ pkgs, ... }:

let
  dataDir = "/srv/obsidian-livesync";

  # Server settings required by the Self-hosted LiveSync plugin.
  livesyncIni = pkgs.writeText "livesync.ini" ''
    [couchdb]
    single_node = true
    max_document_size = 50000000

    [chttpd]
    require_valid_user = true
    max_http_request_size = 4294967296
    enable_cors = true

    [chttpd_auth]
    require_valid_user = true

    [httpd]
    WWW-Authenticate = Basic realm="couchdb"
    enable_cors = true

    [cors]
    credentials = true
    origins = app://obsidian.md,capacitor://localhost,http://localhost
  '';
in
{
  virtualisation.oci-containers.containers.obsidian-livesync = {
    image = "couchdb:3";
    ports = [ "127.0.0.1:5984:5984" ];
    volumes = [
      "${dataDir}/couchdb-data:/opt/couchdb/data"
      "${dataDir}/couchdb-etc:/opt/couchdb/etc/local.d"
    ];
    # COUCHDB_USER and COUCHDB_PASSWORD, root-only 0600. Use NEW credentials.
    environmentFiles = [ "/etc/secrets/couchdb.env" ];
  };

  systemd.tmpfiles.rules = [
    "d ${dataDir} 0755 root root -"
    "d ${dataDir}/couchdb-data 0750 5984 5984 -"
    "d ${dataDir}/couchdb-etc 0750 5984 5984 -"
    "C+ ${dataDir}/couchdb-etc/livesync.ini 0640 5984 5984 - ${livesyncIni}"
  ];

  # Wait for the credentials file instead of crash-looping without it.
  systemd.services.docker-obsidian-livesync.unitConfig.ConditionPathExists =
    "/etc/secrets/couchdb.env";

  services.caddy.virtualHosts."obsidian.bokaibi.com".extraConfig = ''
    reverse_proxy 127.0.0.1:5984
  '';
}
