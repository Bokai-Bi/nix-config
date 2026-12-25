# nix-config

NixOS flake for my personal server: an Oracle Cloud ARM64 VM (`VM.Standard.A1.Flex`).

| File | What it does |
|---|---|
| `flake.nix`, `flake.lock` | Inputs and the `personal4-nix` host |
| `configuration.nix` | Users, SSH, firewall, fail2ban, Caddy, Memos, Filebrowser, packages |
| `obsidian.nix` | Obsidian LiveSync, with CouchDB as its private backend |
| `reflect.nix` | Reflect Studio, its Postgres database, migrations and `reflect-deploy` |
| `disko.nix` | Disk layout |
| `hardware-*.nix` | Generated hardware config, plus Oracle Cloud overrides |

Every service listens on loopback only. Caddy is the public entry point and handles HTTPS.

## Apply changes

```bash
nixos-rebuild switch --flake ~/nixos-config#personal4-nix --sudo
```

New files need `git add` before Nix can see them. To go back to the previous version, run `sudo nixos-rebuild switch --rollback`.

## Secrets

Secrets are root-only (`0600`) files in `/etc/secrets` on the host and are never committed:

| File | Variables |
|---|---|
| `couchdb.env` | `COUCHDB_USER`, `COUCHDB_PASSWORD` |
| `reflect-postgres.env` | `POSTGRES_PASSWORD` |
| `reflect.env` | `DATABASE_URL`, `BETTER_AUTH_SECRET`, `CRON_SECRET`; optional `OPENROUTER_API_KEY`, `RESEND_API_KEY` |

## Install on a new machine

This **erases the target disk**. Set your own SSH key in `configuration.nix` and check the device in `disko.nix` first.

```bash
nix run github:nix-community/nixos-anywhere -- \
  --flake .#personal4-nix \
  --generate-hardware-config nixos-generate-config ./hardware-configuration.nix \
  --target-host ubuntu@<server-ip>
```

If the machine hangs when `nixos-anywhere` switches to the installer with kexec, boot the [nixos-images](https://github.com/nix-community/nixos-images) installer from GRUB instead and point `--target-host` at `root@<server-ip>`.

Afterwards, create the files in `/etc/secrets` and build the Reflect image, which comes from private repos.
