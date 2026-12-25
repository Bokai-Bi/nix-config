{ config, pkgs, lib, ... }:

let
  # Public key allowed to log in as `blue`.
  adminSshKey = "ssh-ed25519 AAAAC3NzaC1lZDI1NTE5AAAAIGC/1bVZFSfk5AqDcdHI5uC9u6yNwWZY0pcfKHKkQRgB blue@new";

  # Placeholder: logins fail until it is replaced (caddy hash-password).
  # This repo is public, so do not commit a real hash here; load it from /etc/secrets.
  caddyBasicAuthHash = "$2a$14$REPLACE_WITH_NEW_CADDY_BCRYPT_HASH";
in
{
  imports = [ ./obsidian.nix ./reflect.nix ];

  system.stateVersion = "25.11";
  networking.hostName = "personal4-nix";
  time.timeZone = "UTC";

  nix = {
    settings = {
      experimental-features = [ "nix-command" "flakes" ];
      auto-optimise-store = true;
      trusted-users = [ "root" "blue" ];
    };
    gc = {
      automatic = true;
      dates = "weekly";
      options = "--delete-older-than 14d";
    };
  };

  # --- Users & Privilege Separation ---
  users.mutableUsers = false;
  users.users.blue = {
    isNormalUser = true;
    extraGroups = [ "wheel" "docker" ];
    openssh.authorizedKeys.keys = [ adminSshKey ];
    # Generate with: mkpasswd -m sha-512
    hashedPassword = "!"; # Set a password hash if you enable wheelNeedsPassword = true
  };
  # Set to true once hashedPassword is set above for stronger defense-in-depth.
  security.sudo.wheelNeedsPassword = false;

  # --- Hardened SSH ---
  services.openssh = {
    enable = true;
    openFirewall = true;
    settings = {
      PermitRootLogin = "no";
      PasswordAuthentication = false;
      KbdInteractiveAuthentication = false;
      X11Forwarding = false;
      AllowUsers = [ "blue" ];
    };
  };

  # --- Default-Deny Firewall + Fail2ban ---
  networking.firewall = {
    enable = true;
    allowedTCPPorts = [ 22 80 443 ];
    allowedUDPPorts = [ 443 ]; # HTTP/3 QUIC for Caddy
  };

  services.fail2ban.enable = true;

  zramSwap.enable = true;

  # --- Native Filebrowser (unprivileged, loopback only) ---
  services.filebrowser = {
    enable = true;
    settings = {
      address = "127.0.0.1";
      port = 8080;
      root = "/srv/filebrowser";
    };
  };

  # --- Containerized Workloads (EXPLICITLY bound to 127.0.0.1!) ---
  virtualisation.docker.enable = true;
  virtualisation.oci-containers = {
    backend = "docker";
    containers = {
      memos = {
        image = "neosmemo/memos:stable";
        ports = [ "127.0.0.1:5230:5230" ];
        volumes = [ "/srv/memos:/var/opt/memos" ];
      };
    };
  };

  # Ensure persistent data directories exist with clean ownership
  systemd.tmpfiles.rules = [
    "d /etc/secrets 0700 root root -"
    "d /srv/www/personal-website 0755 blue users -"
    "d /srv/www/personal-blog 0755 blue users -"
    "d /srv/www/gpuclicker 0755 blue users -"
    "d /srv/filebrowser 0750 filebrowser filebrowser -"
    "d /srv/memos 0750 10001 10001 -" # the memos container runs as uid 10001
  ];

  # --- Caddy Reverse Proxy (Auto-HTTPS, loopback backends only) ---
  services.caddy = {
    enable = true;
    virtualHosts = {
      "bokaibi.com".extraConfig = ''
        root * /srv/www/personal-website
        file_server
      '';
      "www.bokaibi.com".extraConfig = ''
        root * /srv/www/personal-website
        file_server
      '';
      "blog.bokaibi.com".extraConfig = ''
        root * /srv/www/personal-blog
        file_server
      '';
      "fb.bokaibi.com".extraConfig = ''
        reverse_proxy 127.0.0.1:8080
      '';
      "todo.bokaibi.com".extraConfig = ''
        reverse_proxy 127.0.0.1:5230
      '';
      "gpu.bokaibi.com".extraConfig = ''
        root * /srv/www/gpuclicker
        encode gzip
        file_server
      '';
      "cui.bokaibi.com".extraConfig = ''
        basic_auth * {
          admin ${caddyBasicAuthHash}
        }
        reverse_proxy 127.0.0.1:8189
      '';
    };
  };

  environment.systemPackages = with pkgs; [
    git
    gh
    hugo
    vim
    tmux
    htop
    curl
    jq
    ripgrep
    nodejs_22
    pnpm
    python3
    caddy
  ];
}
