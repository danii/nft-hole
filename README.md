# nft-hole

Open an inbound firewall port temporarily with nftables. Defaults to TCP for
two days, using a kernel-managed set timeout. No daemon or scheduler is needed.

## Install on Arch Linux

Requires `base-devel` to build. The package declares its runtime dependencies.

```bash
git clone https://github.com/danii/nft-hole.git
cd nft-hole
makepkg -si
```

The AUR packaging files are included here; the package has not been submitted to
the AUR yet.

For use without installing, run `sudo bash ./nft-hole.sh` with the same arguments.

## Usage

```bash
sudo nft-hole 8080
sudo nft-hole 51820 6h --proto udp
sudo nft-hole 22 30m --source 203.0.113.10
nft-hole 8080 --dry-run
```

Durations accept days, hours, minutes, and seconds in that order, such as `2d`,
`30m`, or `1d6h30m`.

The default target is the existing `inet filter input` chain. Select a different
chain with `--family`, `--table`, and `--chain`:

```bash
sudo nft-hole 443 --table my_firewall --chain inbound
```

Each opening prints a command to close it early or remove its inert rule and
empty set after expiry. Use the same family, table, and chain when closing it.
Run `nft-hole --help` for all options.

## Expiration and firewall behavior

The rule is inserted first in the selected chain. Other base chains or upstream
firewalls may still block traffic. This does not configure NAT or port forwarding.
The default opening permits all sources; `inet` covers both IPv4 and IPv6 unless
restricted with `--source`.

Expiry removes this opening's permission. Existing established connections may
continue, and other rules may independently allow the port. Expired rules and
empty sets remain inert until removed with the printed cleanup command.

Rebooting or reloading the firewall may remove an opening early. Do not save
these temporary objects into a persistent firewall configuration.

## License

[WTFPL version 2](LICENSE).
