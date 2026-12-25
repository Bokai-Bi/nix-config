# Reflect Studio: Next.js app plus its private Postgres, on their own Docker network.
# The image is built on this host from ~/projects/reflect; run `reflect-deploy` to update it.
{ pkgs, ... }:

let
  image = "reflect-web:local";
  siteUrl = "https://reflect.orepo.store";
  # Root-only: DATABASE_URL, BETTER_AUTH_SECRET, CRON_SECRET, plus optional
  # OPENROUTER_API_KEY / RESEND_API_KEY. No quotes around values.
  appSecrets = "/etc/secrets/reflect.env";
  docker = "${pkgs.docker}/bin/docker";

  reflect-deploy = pkgs.writeShellScriptBin "reflect-deploy" ''
    set -euo pipefail
    cd "$HOME/projects/reflect"
    ${pkgs.git}/bin/git -C reflect-apps pull --ff-only
    ${pkgs.git}/bin/git -C reflect-web pull --ff-only
    ${docker} build \
      --build-context reflect-apps=./reflect-apps \
      --build-arg NEXT_PUBLIC_SITE_URL=${siteUrl} \
      --build-arg APP_VERSION="$(${pkgs.git}/bin/git -C reflect-web rev-parse --short HEAD)" \
      -t ${image} ./reflect-web
    sudo systemctl restart docker-reflect-web
  '';
in
{
  environment.systemPackages = [ reflect-deploy ];

  virtualisation.oci-containers.containers = {
    reflect-postgres = {
      image = "postgres:16-alpine";
      networks = [ "reflect" ];
      volumes = [ "/srv/reflect/postgres:/var/lib/postgresql/data" ];
      environment = {
        POSTGRES_USER = "reflect";
        POSTGRES_DB = "reflect_web";
      };
      environmentFiles = [ "/etc/secrets/reflect-postgres.env" ]; # POSTGRES_PASSWORD
    };

    reflect-web = {
      inherit image;
      pull = "never";
      networks = [ "reflect" ];
      dependsOn = [ "reflect-postgres" ];
      ports = [ "127.0.0.1:3005:3000" ];
      environment = {
        NEXT_PUBLIC_SITE_URL = siteUrl;
        BETTER_AUTH_URL = siteUrl;
        BETTER_AUTH_TRUSTED_ORIGINS = "${siteUrl},https://orepo.store,https://diypay-flex.bokaibi.com";
        REFLECT_ZDR_PROVIDER = "openrouter";
        REFLECT_MODEL_FRONTIER = "anthropic/claude-sonnet-4";
        REFLECT_MODEL_FAST = "google/gemini-2.5-flash";
        REFLECT_MODEL_RESEARCH = "perplexity/sonar-pro";
        FEEDBACK_FROM_EMAIL = "feedback@reflectapps.org";
      };
      environmentFiles = [ appSecrets ];
      extraOptions = [ "--init" "--security-opt=no-new-privileges:true" ];
    };
  };

  systemd.services.reflect-network = {
    description = "Docker network for Reflect";
    after = [ "docker.service" ];
    requires = [ "docker.service" ];
    before = [ "docker-reflect-postgres.service" "docker-reflect-web.service" ];
    requiredBy = [ "docker-reflect-postgres.service" "docker-reflect-web.service" ];
    serviceConfig = {
      Type = "oneshot";
      RemainAfterExit = true;
    };
    script = "${docker} network inspect reflect >/dev/null 2>&1 || ${docker} network create reflect";
  };

  # Applies pending database migrations before every start of the web app.
  systemd.services.reflect-migrate = {
    description = "Reflect database migrations";
    after = [ "docker-reflect-postgres.service" "reflect-network.service" ];
    requires = [ "docker-reflect-postgres.service" "reflect-network.service" ];
    before = [ "docker-reflect-web.service" ];
    requiredBy = [ "docker-reflect-web.service" ];
    serviceConfig = {
      Type = "oneshot";
      TimeoutStartSec = 120;
    };
    script = ''
      until ${docker} exec reflect-postgres pg_isready -q -h 127.0.0.1 -U reflect -d reflect_web; do sleep 1; done
      ${docker} run --rm --pull=never --network reflect --env-file ${appSecrets} \
        ${image} node dist-scripts/scripts/migrate.js
    '';
  };

  systemd.tmpfiles.rules = [
    "d /srv/reflect 0755 root root -"
    "d /srv/reflect/postgres 0700 70 70 -" # postgres uid in the alpine image
  ];

  services.caddy.virtualHosts."reflect.orepo.store" = {
    serverAliases = [ "orepo.store" "diypay-flex.bokaibi.com" ];
    extraConfig = ''
      encode gzip
      reverse_proxy 127.0.0.1:3005
    '';
  };
}
