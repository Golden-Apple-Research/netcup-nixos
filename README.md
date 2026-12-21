# NixOS-Diagnose-ISO für statisches IPv6 auf einem Netcup-VPS

Stand: 2026-12-21

Diese Flake baut eine reproduzierbare **NixOS-26.11-Live-/Diagnose-ISO** für
einen konkreten Netcup-VPS mit QEMU/OVMF und AMD64. Sie entstand bei einem VPS
mit 4 vCPUs, 8 GiB RAM und ausschließlich IPv6.

Das live getestete Ergebnis auf dieser einen VM:

> Mit der hier beschriebenen statischen Konfiguration wurde IPv6 beim ersten
> Boot des Custom-ISO direkt korrekt eingerichtet. Die zuvor massiv
> auftretenden Verbindungsprobleme traten anschließend nicht mehr auf.

**Wichtig:** Das ist eine praktische, erneut verwendbare Konfiguration und eine
gute Diagnosebaseline — aber kein vollständig bewiesener Root-Cause-Report und
kein universeller Netcup- oder NixOS-Patch. Ein zeitgleiches Verschwinden eines
Providerproblems kann von einer bestimmten Konfigurationsänderung nicht mit
absoluter Sicherheit unterschieden werden.

## Was war vorher kaputt?

Die VM war mit einer generischen NixOS-Installations-ISO und NetworkManager
gebootet. Das Netcup-SCP zeigte:

```text
Öffentliches Präfix: 2a03:4000:2:2ec::/64
Gateway:              fe80::1
Host-Link-local:      fe80::b885:4aff:fe1c:cb7c/10
Driver:               virtio (empfohlen)
```

Beobachtete Fehler:

- wiederholt TCP-Verbindungstimeouts bei direkten IPv6-Adressen,
- zeitweise 70–82 % ICMPv6-Paketverlust zu zwei unabhängigen Zielen,
- bei erfolgreichen Paketen normal wirkende RTT von etwa 16 ms,
- anschließend gelegentlich wieder erfolgreicher TCP-/TLS-/HTTP/2-Aufbau,
- eine auffällige, per IPv6-RA gelernte Multipath-Default-Route über
  `fe80::1` bis `fe80::7`.

Ein tcpdump-Mitschnitt zeigte zunächst **fünf ausgehende TCP-SYN**:

```text
Quelle:    2a03:4000:2:2ec::10
Quell-MAC: die vom Netcup-SCP zugewiesene MAC-Adresse
Ziel:      2606:4700:4700::1111:443
Ziel-MAC:  die Nachbaradresse des VRRP-Gateways fe80::1
```

Es kam in diesem Zeitraum keine sichtbare TCP-Antwort zurück. Später
funktionierte TCP/TLS zeitweise wieder. Damit war ein dauerhaft falscher
Netzwerkadapter, grundsätzlich defektes NIC-Routing oder ein reines
DNS-/TLS-Problem ausgeschlossen; zeitweiliger Verlust blieb bestehen.

## Was wurde geändert?

| Bereich | Generische ISO / bisherige Diagnose | Diese Konfiguration |
|---|---|---|
| Netzwerkmanager | NetworkManager | `systemd-networkd` |
| Resolver | kein `systemd-resolved`; Resolver temporär leer | `systemd-resolved`, IPv6-Nameserver |
| Öffentliche Adresse | `2a03:4000:2:2ec::10/64` | unverändert |
| Gateway | RA-Multipath über mehrere Link-local-Gateways plus manuelle Routen | ausschließlich `fe80::1` gemäß SCP |
| Router Advertisements | automatische Default-Routen | RA-Default-Routen für `ens3` deaktiviert |
| Link-local | durch NetworkManager erzeugte andere Link-local-Adresse | statisch der im SCP dargestellte EUI-64-Wert |

Die link-local-Adresse wird dabei **nicht** mit der öffentlichen IPv6-Adresse
verwechselt und dient auch nicht als Pool für Container- oder K3s-Adressen.

Die Änderung entfernte vor allem die Mischung aus automatisch gelernten und
manuellen Default-Routen als zusätzliche Störquelle. Sie beweist allerdings
nicht, dass RA oder NetworkManager allein den ursprünglichen Paketverlust
verursacht haben.

### Was war *nicht* die Lösung?

- **VirtIO ↔ E1000:** Der Treiberwechsel allein veränderte das Fehlerbild nicht.
  Das funktionierende Custom-ISO macht den NIC-Typ nicht zum bewiesenen
  Verursacher; er kann später separat erneut verglichen werden.
- **„Copy ISO Files to RAM“:** Diese Option kopiert dasselbe Live-System in den
  RAM und aktualisiert weder NixOS-Release noch Netzwerkkonfiguration.
- **„LTS-Kernel“:** Bezeichnet den Kernel der Live-Umgebung, nicht automatisch
  die NixOS-Version oder den Kernel des installierten Zielsystems.
- **QEMU Guest Agent:** Er unterstützt Shutdown-, Gastinformations- und
  Snapshot-Funktionen, wird hier aktiviert, behebt aber kein IPv6-Routing.
- **`wpa_supplicant`:** Nicht zuständig für DNS. Die generische ISO verwendete
  NetworkManager, ohne aktiven `systemd-resolved`-Dienst.
- **netcup-Firewall ohne Policies:** Laut Netcup-Doku ist bei **keiner
  zugewiesenen Firewall-Policy** der Traffic automatisch erlaubt. Der Vermerk
  `Active (0)` war deshalb kein schlüssiger Grund für eine
  Totalblockade.[^netcup-firewall]

## Vor dem Bauen: VM-Daten anpassen

Diese Konfiguration ist absichtlich vm-spezifisch und **nicht unverändert auf
einen anderen Server anzuwenden**. In `network.nix` müssen mindestens geprüft
werden:

1. Interface-Name (`ens3`), etwa mit `ip -br link`.
2. Öffentliche IPv6-Hostadresse innerhalb des zugewiesenen Präfixes.
3. Gateway aus dem eigenen SCP.
4. Die im SCP erwartete Link-local-Adresse und deren Präfixlänge.
5. Eigene IPv6-DNS-Resolver bzw. die vom Provider empfohlenen Resolver.

Die konkreten Adressen in dieser Flake gehören zum beschriebenen Fall. Sie sind
kein empfohlener Adresspool für andere VMs.

### SSH: absichtlich ohne voreingestellten Schlüssel

In `configuration.nix` ist die folgende Liste leer:

```nix
users.users.root.openssh.authorizedKeys.keys = [
  # "ssh-ed25519 AAAA... kommentar@eigenes-geraet"
];
```

Wer per SSH arbeiten möchte, trägt hier den **eigenen SSH-Public-Key** ein.
Keinen Private Key in die Konfiguration oder das Git-Repository kopieren.

Die absichtlich leere Liste verhindert, dass jemand unbeabsichtigt eine ISO
baut, auf die der ursprüngliche Autor per SSH Zugriff hätte. Passwort- und
Tastaturpasswort-Login sind deaktiviert.

## Bauen

Voraussetzung: Nix auf Linux mit `nix-command` und `flakes`, zum Beispiel:

```bash
nix --extra-experimental-features 'nix-command flakes' --version
```

Dann — optional auf NixOS, aber auch auf anderen Linux-Distributionen mit
Nix — aus dem Projektverzeichnis:

```bash
nix build .#netcup-iso --print-build-logs --out-link result
```

Die ISO liegt anschließend unter `result/iso/`. Der Dateiname wird vom NixOS-
ISO-Builder releasebezogen erzeugt; `image.fileName` steuert die
Image-Metadaten. Eine robuste Anzeige und Prüfsumme ist daher:

```bash
ISO=$(find -L result/iso -type f -name '*.iso' -print -quit)
printf 'ISO: %s\n' "$ISO"
sha256sum "$ISO"
```

Danach im Netcup-SCP als **Custom ISO** hochladen, der richtigen VM zuweisen
und über CD-ROM/UEFI booten. Der Build enthält keine automatische Installation
und formatiert keine Festplatte.

Für eine reproduzierbare Version wird der `flake.lock` mitgepflegt. Er kann
später bewusst über `nix flake update` erneuert und geprüft werden.

## Im gebooteten Live-System diagnosebereit arbeiten

Wie bei der generischen NixOS-ISO zunächst Root-Rechte holen:

```bash
sudo -i
```

Dann:

```bash
ip -br link
netcup-net-report
netcup-net-test
```

`netcup-net-test` führt fünf individuelle HTTPS-Aufrufe gegen
`https://cache.nixos.org/nix-cache-info` aus — mit normaler TLS-Prüfung und
ohne Retry. Ein einzelner Erfolg ist nach zuvor intermittierenden Fehlern kein
Stabilitätsnachweis.

### Enthaltene Werkzeuge

| Werkzeug | Zweck |
|---|---|
| `tcpdump` | zeitlich gekoppelte ND- und TCP-Aufnahmen |
| `ndisc6`, `rdisc6` | Neighbor Discovery und Router Advertisements |
| `ethtool` | NIC-Treiber und Interface-Zähler |
| `mtr`, `traceroute` | Pfad- und Hop-Diagnostik |
| `dig` | direkte DNS-Abfragen |
| `curl`, `openssl`, `socat` | Resolver-, TCP- und TLS-Tests |
| `iproute2`, `iputils`, `conntrack-tools`, `lsof` | Adressen, Routen und Sockets |
| `nmap`, `iperf3` | aktive Tests gegen eigene/ausdrücklich erlaubte Ziele |
| `parted`, `sgdisk`, `mkfs.*` | spätere Installation, keinerlei automatische Partitionierung |

### Nützliche weitere Tests

```bash
rdisc6 -1 ens3

tcpdump -eni ens3 'icmp6 or (ip6 and tcp port 443)'

mtr -6 --tcp --port 443 <eigenes-oder-erlaubtes-Ziel>
```

`tcpdump` zeigt auf einem gemeinsamen Netzwerksegment auch viele Neighbor
Solicitations anderer Hosts. Diese Grundrauschensignale nicht mit einem Fehler
der eigenen VM verwechseln. Für einen verwertbaren Vergleich muss eigener
Testverkehr zeitlich mit dem Mitschnitt gekoppelt werden. Nur eigene oder
ausdrücklich für Tests freigegebene Ziele verwenden; keine Providerpräfixe
pauschal scannen.

## Bezug zum FreeBSD-/Neighbor-Discovery-Bericht

Ein [aktueller Kernel-Error-Blogbeitrag][kernel-error] beschreibt bei Netcup
VRRP, getrennte Neighbor-Caches physischer Router und einzelne, zeitweise
unerreichbare IPv6-Adressen. Das ist als Kontext interessant.

Der dort beschriebene konkrete FreeBSD-Fehler liegt jedoch **nicht identisch**
in Linux vor: Der Artikel beschreibt, dass Linux ND-Antworten direkt über das
Empfangsinterface an den fragenden Router sendet, während FreeBSD sie über die
Routingtabelle an den VRRP-Master leiten konnte.

Darum bewusst **nicht** übernehmen:

- FreeBSD-spezifische `net.inet6.*`-sysctls,
- Routeradressen und MAC-Adressen aus dem fremden Beispielpräfix,
- ein generisches ND-Seeding-Skript als vermeintlich bewährten Linux-Fix.

Für die hier getestete Konfiguration war kein solcher Workaround erforderlich.
Sollten die Fehler erneut auftreten, sind paketgenaue eigene NUD-NS/NA-Mitschnitte
mit Zeitstempeln wieder der sinnvolle Ansatz.

## Sicherheit und Umfang

- Keine Accountdaten, Tokens, Private Keys oder Benutzer-Passwort-Hashes.
- Kein K3s-Agent, keine Cluster-Anmeldung, kein automatisches OS-Deployment.
- Referenz auf Nixpkgs `nixos-26.11`, AMD64 und QEMU/OVMF.
- Vorkonfigurierte IPv6-/MAC-Werte müssen an die eigene VM angepasst werden.
- Das erfolgreiche erste Bootverhalten auf der beschriebenen VM ist eine positive
  Beobachtung, kein Beweis für die Ursache bei allen anderen Netcup-Kunden.

[^netcup-firewall]: [Netcup Help Center — Firewall](https://www.netcup.com/en/helpcenter/documentation/server/firewall): „If no policies are assigned to a server, the firewall automatically allows all traffic.“

[kernel-error]: https://www.kernel-error.de/2026/12/18/freebsd-ipv6-netcup-einzelne-adressen-verschwinden/
