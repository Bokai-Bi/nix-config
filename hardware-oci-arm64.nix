# Minimal OCI-specific overrides for Oracle Cloud VM.Standard.A1.Flex (ARM64 UEFI).
# Hardware detection (kernel modules, guest profile, CPU/platform) is generated
# separately into ./hardware-configuration.nix by `nixos-anywhere`.
{ lib, ... }: {
  # OCI ARM64 UEFI firmware works most reliably with GRUB installed to the
  # removable EFI fallback path (avoids NVRAM write failures during kexec).
  boot.loader = {
    grub = {
      enable = true;
      device = "nodev";
      efiSupport = true;
      efiInstallAsRemovable = true;
    };
    efi = {
      canTouchEfiVariables = false;
      efiSysMountPoint = "/boot";
    };
  };

  # OCI paravirtualized boot volume and NIC; needed in the initrd to find the root disk.
  boot.initrd.availableKernelModules = [ "virtio_pci" "virtio_scsi" "virtio_net" "virtio_blk" ];

  # Serial console support for OCI Cloud Shell / Console Connection
  boot.kernelParams = [ "console=ttyAMA0,115200" "console=tty1" ];

  networking.useDHCP = lib.mkDefault true;
  nixpkgs.hostPlatform = lib.mkDefault "aarch64-linux";
}
