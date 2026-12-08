# Edit this configuration file to define what should be installed on
# your system.  Help is available in the configuration.nix(5) man page
# and in the NixOS manual (accessible by running ‘nixos-help’).
{
  config,
  pkgs,
  lib,
  inputs,
  ...
}:
{
  imports = [
    # Include the results of the hardware scan.
    ./hardware-configuration.nix

    ../../common.nix

    ../../features/sound.nix
    ../../features/bluetooth.nix

    ../../features/kde.nix
    # ../../features/i3.nix

    ../../features/podman.nix

    ../../features/steam.nix
    ../../features/sunshine.nix
  ];

  home-manager.users.andreweggleston = import ../../../home-manager/andreweggleston/hosts/drew-pc.nix;

  services.xserver.videoDrivers = [ "nvidia" ];

  services.displayManager.autoLogin = {
    user = "andreweggleston";
    enable = true;
  };

  hardware = {
    nvidia = {
      modesetting.enable = true;
      powerManagement.enable = false;
      powerManagement.finegrained = false;
      open = false;
      nvidiaSettings = true;
      # use unstable's nvidia-x11 expression to get newer drivers faster
      # this fixes lot of issues from using latest kernel
      package =
        (config.boot.kernelPackages.callPackage
          "${inputs.nixpkgs-unstable}/pkgs/os-specific/linux/nvidia-x11"
          { }
        ).mkDriver
          {
            version = "620.73.04";
            sha256_64bit = "sha256-tfLi1dqENbMlOTBAFbib9+si/grsjNaQW3puip+bjxs=";
            sha256_aarch64 = "sha256-45QZFS3Hs9hN4tKRrfmripADVpZQqksB7pAEZaS+XkA=";
            openSha256 = "sha256-+GPU2bXC/QWZTt0eH3dTvI0bMAta1GCdU2WFI4E4LWE=";
            settingsSha256 = "sha256-Wrv0F7Eo9X/0Xv5DclI9aIe3FcRtbu9okQJuWBjL8es=";
            persistencedSha256 = "sha256-QOndl1q7veD5aB6AfEe0/K2QHR8+ftLsei/aQrUCN3Q=";
          };
    };
    graphics = {
      enable = true;
      extraPackages = with pkgs; [
        libva-vdpau-driver
        nvidia-vaapi-driver
      ];
    };
  };
  # Bootloader.
  boot = {
    loader = {
      systemd-boot = {
        enable = true;
        # keep 5 bootable generations
        configurationLimit = 5;
      };
      efi.canTouchEfiVariables = true;
    };
    kernelPackages = pkgs.linuxPackages_latest;
  };
  # gc entries more than a month old every week
  nix.gc = {
    automatic = true;
    dates = "weekly";
    options = "--delete-older-than 30d";
  };

  networking.hostName = "drew-pc"; # Define your hostname.

  # Enable networking
  networking.networkmanager.enable = true;

  # Set your time zone. Unnecessary if automatic-timezoned is enabled
  # time.timeZone = "America/New_York";

  # Select internationalisation properties.
  i18n.defaultLocale = "en_US.UTF-8";

  i18n.extraLocaleSettings = {
    LC_ADDRESS = "en_US.UTF-8";
    LC_IDENTIFICATION = "en_US.UTF-8";
    LC_MEASUREMENT = "en_US.UTF-8";
    LC_MONETARY = "en_US.UTF-8";
    LC_NAME = "en_US.UTF-8";
    LC_NUMERIC = "en_US.UTF-8";
    LC_PAPER = "en_US.UTF-8";
    LC_TELEPHONE = "en_US.UTF-8";
    LC_TIME = "en_US.UTF-8";
  };

  # Configure keymap in X11
  services.xserver.xkb = {
    layout = "us";
    variant = "";
  };

  # Enable X11 forwarding for ssh clients who request it
  services.openssh.settings.X11Forwarding = true;

  # Allow unfree packages
  nixpkgs.config.allowUnfree = true;

  # List packages installed in system profile. To search, run:
  # $ nix search wget
  environment.systemPackages =
    let
      nvidiaEnabled = lib.elem "nvidia" config.services.xserver.videoDrivers;
    in
    lib.optionals nvidiaEnabled [
      (config.hardware.nvidia.package.settings.overrideAttrs (oldAttrs: {
        buildInputs = oldAttrs.buildInputs ++ [ pkgs.vulkan-headers ];
      }))
    ]
    ++ [
      pkgs.distrobox
    ];

  services.udev.extraRules = ''
    # allow access to tobii eyetracker 5 without root
    # bootloader mode
    SUBSYSTEM=="usb", ATTR{idVendor}=="2104", ATTR{idProduct}=="0102", MODE="0666", TAG+="uaccess"
    # live mode
    SUBSYSTEM=="usb", ATTR{idVendor}=="2104", ATTR{idProduct}=="0313", MODE="0666", TAG+="uaccess"
  '';

  system.stateVersion = "24.05"; # Did you read the comment?
}
