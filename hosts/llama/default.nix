{ config, pkgs, inputs, lib, ... }:

{
  assertions = [
    {
      assertion = config.networking.hostName == "llama";
      message = "Error: You are attempting to build the 'llama' profile on a host that is not named 'llama'!";
    }
  ];

  security.sudo.extraRules = [
    {
      users = [ "mike" ];
      commands = [
        {
          command = "ALL";
          options = [ "NOPASSWD" ];
        }
      ];
    }
  ];

  imports = [
    ./hardware-configuration.nix
    ../../modules/common.nix
    ../../modules/syncthing.nix
    ../../modules/scripts.nix
    ../../modules/borg-backup-lenovo-to-llama.nix
  ];
     
  nix.settings.trusted-users = [ "root" "mike" ];

  # --- 1. NVMe & Nix Store Optimization ---
  nix.settings.auto-optimise-store = true;
  nix.gc = lib.mkForce {
    automatic = true;
    dates = "weekly";
    options = "--delete-older-than 14d";
  };
  services.fstrim.enable = true;
  services.tailscale.enable = true;
  # Ensure the Tailscale UDP port and trusted interfaces pass through firewall
  networking.firewall = {
    enable = true;
    trustedInterfaces = [ "tailscale0" ];
    allowedTCPPorts = [ 8080 8384 22000 ];
    allowedUDPPorts = [ 21027 22000 ];  
  };
  networking.hostName = "llama";
  networking.networkmanager.enable = true;
  networking.hosts = {
    "127.0.0.1" = [ "localhost" ];
    "192.168.79.72" = [ "nixos-server" ];
    "192.168.79.99" = [ "lenovo" ];
  };

  # --- 2. Ollama Configuration (Keeps CUDA GPU acceleration) ---
  services.ollama = {
    enable = true;
    package = pkgs.ollama-cuda;
    host = "0.0.0.0";
    port = 11434;
    openFirewall = true;
    modelsDir = "/var/lib/ollama/models";
    environmentVariables = {
      OLLAMA_ORIGINS = "*";
      OLLAMA_KEEP_ALIVE = "10m";
    };
  };

  # --- 3. Open WebUI Knowledge Base Interface ---
  services.open-webui = {
    enable = true;
    host = "0.0.0.0";
    port = 8080;
    openFirewall = true;
    environment = {
      #DEFAULT_USER_ROLE = "admin";
      DEFAULT_USER_ROLE = "pending"; # or let it register normally
      WEBUI_AUTH = "True";
      ENABLE_SIGNUP = "False"; # <-- Temporarily allow registration

      # Automatically seed the first admin account on startup via sops
      WEBUI_ADMIN_EMAIL = "mlillie57@gmail.com";
      WEBUI_ADMIN_PASSWORD_FILE = config.sops.secrets."open-webui-password".path;
      WEBUI_ADMIN_NAME = "Mike";
      
      WEBUI_HOST = "0.0.0.0";
      ENABLE_OLLAMA_API = "True";
      OLLAMA_BASE_URL = "http://127.0.0.1:11434";
      OLLAMA_BASE_URLS = "http://127.0.0.1:11434";
      OLLAMA_API_BASE_URL = "http://127.0.0.1:11434/api";
      DATA_DIR = "/var/lib/open-webui/data";

      # RAG & Embedding configuration
      RAG_EMBEDDING_ENGINE = "ollama";
      RAG_OLLAMA_BASE_URL = "http://127.0.0.1:11434";
      RAG_EMBEDDING_MODEL = "nomic-embed-text:latest";

      # Text chunking and splitting for Markdown/Logseq notes
      ENABLE_RAG_HYBRID_SEARCH = "True";
      ENABLE_RAG_LOCAL_WEB_FETCH = "True";
      CHUNK_SIZE = "1000";
      CHUNK_OVERLAP = "100";
      ENABLE_PERSISTENT_CONFIG = "False";
    };
  };

  # SOPS-Nix secrets for llama server
  sops = {
    defaultSopsFile = ../../secrets/secrets.yaml;
    defaultSopsFormat = "yaml";
    age.keyFile = "/var/lib/sops-nix/key.txt";
        
    secrets."syncthing-gui-password" = { owner = "mike"; };
    secrets."borg_passphrase" = { owner = "mike"; };
    secrets."open-webui-password" = {}; # <-- removed owner attribute
  };

  # Directory permissions for Open WebUI and Ollama
  systemd.tmpfiles.rules = [
    "f /var/log/sync-script.log 0644 root root - -"
    "d /var/lib/ollama/models 0770 ollama ollama -"
    "d /var/lib/open-webui/data 0770 open-webui open-webui -"
  ];

  systemd.services.syncthing.environment = {
    "STNODEFAULTFOLDER" = "true";
  };

  # Bootloader
  boot.loader.systemd-boot.enable = true;
  boot.loader.efi.canTouchEfiVariables = true;
  boot.kernelModules = [ "sg" ];

  # Network Discovery moved to common.nix
  /*services.avahi = {
    enable = true;
    publish = {
      enable = true;
      addresses = true;
      domain = true;
      hinfo = true;
      userServices = true;
      workstation = true;
    };
    nssmdns4 = true;
    openFirewall = true;
  };
*/
  services.teamviewer.enable = false;

  # Headless NVIDIA driver configuration for Ollama / local inference
  hardware.graphics = {
    enable = true;
    enable32Bit = true;
  };

  services.xserver.videoDrivers = [ "nvidia" ];

  hardware.nvidia = {
    modesetting.enable = true;
    powerManagement.enable = false;
    open = false;
    nvidiaSettings = true;
  };

  # User Account & Secure Password Hash Configuration
  users.users.mike = {
    isNormalUser = true;
    description = "Mike Lillie";
    home = "/home/mike";
    extraGroups = [ "networkmanager" "wheel" "adbusers" ];
    hashedPassword = "$6$akZ5eCOKYl7/EMxe$wwBHra3bZyzFfdcyknWx5hoIvoa/gOnBcdqWJHjvqfTwMTwr2n9KiI.vw55ZBWPwgUSv6j265crG2DeYL00DJ1";
  };

  programs.ssh = {
    startAgent = true;
    extraConfig = ''
      Host nixos-server
        HostName 192.168.79.72
        User mike
        IdentityFile ~/.ssh/id_ed25519
    '';
  };

  environment.systemPackages = with pkgs; [
    nmap
    syncthing
    go
  ];

  system.stateVersion = "24.11";
}
