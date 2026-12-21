# Beispiel fuer die statische Netcup-Netzwerkkonfiguration einer konkreten VM.
# VOR DER VERWENDUNG AUF EINER ANDEREN VM ALLE ADRESSEN ANPASSEN!
{ lib, ... }:
{
  networking.useNetworkd = true;
  networking.useDHCP = false;

  # Die generische NixOS-Installations-ISO verwendet NetworkManager. Fuer
  # den Test verwaltet networkd die Konfiguration vollstaendig, damit RA- und
  # manuelle Gateways nicht gemischt werden.
  networking.networkmanager.enable = lib.mkForce false;

  networking.interfaces.ens3 = {
    useDHCP = false;
    ipv6.addresses = [
      {
        # Hostadresse innerhalb des im Netcup-SCP zugewiesenen /64.
        address = "2a03:4000:2:2ec::10";
        prefixLength = 64;
      }
      {
        # Link-local-Adresse aus der VM-MAC, wie sie das SCP anzeigt.
        # Sie ist NICHT der Gateway und kein Adresspool fuer Container/Pods.
        address = "fe80::b885:4aff:fe1c:cb7c";
        prefixLength = 10;
      }
    ];
  };

  networking.defaultGateway6 = {
    # SCP -> Network -> Gateway / Routed to fuer den oeffentlichen Prefix.
    address = "fe80::1";
    interface = "ens3";
  };

  networking.nameservers = [
    "2606:4700:4700::1111"
    "2001:4860:4860::8888"
  ];
  services.resolved.enable = true;

  # Den statischen, vom SCP vorgegebenen Gateway isoliert testen — ohne die
  # beobachtete RA-Default-Multipath-Route zusätzlich zur manuellen Route.
  systemd.network.networks."40-ens3".networkConfig.IPv6AcceptRA = false;

  # Ein gestoerter Uplink darf die Konsole beim Diagnoseboot nicht blockieren.
  systemd.network.wait-online.enable = false;
}
