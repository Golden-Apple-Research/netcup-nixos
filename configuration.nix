# UEFI-Installations-/Diagnose-ISO fuer einen einzelnen Netcup-QEMU-VPS.
# Keine externen Module, Benutzer-Hashes oder Infrastruktur-Secrets.
{ modulesPath, pkgs, ... }:
{
  imports = [
    "${modulesPath}/installer/cd-dvd/installation-cd-minimal.nix"
    "${modulesPath}/profiles/qemu-guest.nix"
    ./network.nix
    ./tools.nix
  ];

  nixpkgs.hostPlatform = "x86_64-linux";
  networking.hostName = "netcup-diagnostics";

  nix.settings = {
    experimental-features = [
      "nix-command"
      "flakes"
    ];
    auto-optimise-store = true;
  };

  services.qemuGuest.enable = true;
  services.openssh = {
    enable = true;
    openFirewall = true;
    settings = {
      PasswordAuthentication = false;
      KbdInteractiveAuthentication = false;
      PermitRootLogin = "prohibit-password";
    };
  };

  # Fuer die oeffentliche Vorlage absichtlich leer! Andernfalls koennte der
  # Vorbesitzer des hinterlegten Public Keys Fremdsysteme erreichen.
  # Vor dem Bau eines eigenen fernzugreifenden ISOs hier den EIGENEN
  # SSH-PUBLIC-Key eintragen (niemals den Private Key):
  users.users.root.openssh.authorizedKeys.keys = [
    # "ssh-ed25519 AAAA... kommentar@eigenes-geraet"
  ];

  # UEFI fuer Netcups QEMU/OVMF; zusaetzlich USB-bootfaehig.
  # Vollstaendiger Dateiname; baseName setzt das ISO-Modul selbst fest.
  image.fileName = "nixos-netcup-diagnostics.iso";
  isoImage.makeEfiBootable = true;
  isoImage.makeUsbBootable = true;

  # Kein Auto-Install und keine Disk-Partitionierung aus dem Live-System.
  environment.systemPackages = with pkgs; [
    parted
    gptfdisk
    dosfstools
    e2fsprogs
    git
  ];

  system.stateVersion = "26.11";
}
