{ config, pkgs, ... }:

{
  imports = [
    ./hardware-configuration.nix
    ../../modules/common.nix
  ];
  boot.loader.systemd-boot.enable = true;
  boot.loader.efi.canTouchEfiVariables = true;

  networking.hostName = "nixos-server";

  # Enable Tailscale for secure mesh networking
  services.tailscale.enable = true;
  networking.firewall.trustedInterfaces = [ "tailscale0" ];

  # exFAT mount configuration for /mnt with proper user permissions for backups
  fileSystems."/mnt" = {
    device = "/dev/disk/by-label/exfat-drive"; # Or update to your specific device/partition UUID
    fsType = "exfat";
    options = [
      "defaults"
      "uid=1000"
      "gid=100"
      "fmask=0022"
      "dmask=0022"
    ];
  };

  system.stateVersion = "24.11";
}
