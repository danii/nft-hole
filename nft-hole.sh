#!/usr/bin/env bash
# SPDX-License-Identifier: WTFPL
# Open a temporary inbound port using a kernel-managed nftables set timeout.
set -euo pipefail
export LC_ALL=C

die() { printf 'nft-hole: %s\n' "$*" >&2; exit 1; }

usage() {
    cat <<'HELP'
Usage: sudo nft-hole PORT [DURATION] [OPTIONS]
       sudo nft-hole --close ID [OPTIONS]

Open one inbound port for 2d by default. DURATION accepts combinations like
30m, 12h, 2d, or 1d6h30m (units must be ordered d, h, m, s).

Options:
  --proto tcp|udp     Protocol (default: tcp)
  --source IP[/BITS]  Restrict to a numeric IPv4/IPv6 address or subnet
                     (default: all sources; inet covers IPv4 and IPv6)
  --family FAMILY    inet, ip, or ip6 (default: inet)
  --table TABLE      Existing firewall table (default: filter)
  --chain CHAIN      Existing inbound chain (default: input)
  --close ID         Remove an opening's rule and set, including after expiry
  --dry-run          Print the nft transaction without applying it
  -h, --help         Show this help

Examples:
  sudo nft-hole 8080
  sudo nft-hole 51820 6h --proto udp
  sudo nft-hole 22 30m --source 203.0.113.10
  sudo nft-hole 443 --table my_firewall --chain inbound

The rule is inserted first in the selected chain. Other base chains or upstream
firewalls can still block traffic. This does not configure NAT/port forwarding.
Expiry removes this opening's permission; existing established connections may
continue, and other rules can still allow the port. Expired rules/empty sets stay
inert until --close removes them. Reboot/reload may remove the opening early.
Do not save these temporary objects into your persistent firewall configuration.
There is no daemon, scheduler, or background process to keep running.
HELP
}

family=inet table=filter chain=input proto=tcp source='' close='' dry_run=0
port='' duration=''
while (($#)); do
    case $1 in
        --proto|--source|--family|--table|--chain|--close)
            (($# >= 2)) && [[ -n $2 ]] || die "Missing value for $1"
            case $1 in
                --proto) proto=$2 ;;
                --source) source=$2 ;;
                --family) family=$2 ;;
                --table) table=$2 ;;
                --chain) chain=$2 ;;
                --close) close=$2 ;;
            esac
            shift 2 ;;
        --dry-run) dry_run=1; shift ;;
        -h|--help) usage; exit 0 ;;
        -*) die "Unknown option: $1 (see --help)" ;;
        *)
            if [[ -z $port ]]; then port=$1
            elif [[ -z $duration ]]; then duration=$1
            else die "Unexpected argument: $1"
            fi
            shift ;;
    esac
done

[[ $family == inet || $family == ip || $family == ip6 ]] || die 'Family must be inet, ip, or ip6'
[[ $proto == tcp || $proto == udp ]] || die 'Protocol must be tcp or udp'
for name in "$table" "$chain"; do
    [[ $name =~ ^[a-zA-Z_][a-zA-Z0-9_-]*$ ]] || die "Invalid table/chain name: $name"
done

source_expr=''
if [[ -n $close ]]; then
    [[ -z $port && -z $duration && -z $source ]] || die '--close cannot be combined with a port, duration, or source'
    [[ $close =~ ^nft_hole_[0-9]+_[0-9]+_[0-9]+$ ]] || die 'Invalid opening ID'
else
    [[ $port =~ ^[0-9]{1,5}$ ]] || die 'Provide a numeric port from 1 to 65535 (see --help)'
    port=$((10#$port))
    ((port >= 1 && port <= 65535)) || die 'Port must be from 1 to 65535'
    duration=${duration:-2d}
    [[ $duration =~ ^([0-9]+d)?([0-9]+h)?([0-9]+m)?([0-9]+s)?$ && $duration =~ [1-9] ]] || die 'Duration must be positive, e.g. 30m, 12h, 2d, or 1d6h'
    if [[ -n $source ]]; then
        if [[ $source == *:* ]]; then
            [[ $source =~ ^[0-9a-fA-F:.]+(/[0-9]{1,3})?$ ]] || die 'Source must be a numeric IP address or CIDR'
            [[ $family != ip ]] || die 'An IPv6 source requires --family inet or ip6'
            source_expr="ip6 saddr $source "
        else
            [[ $source =~ ^[0-9]+(\.[0-9]+){3}(/[0-9]{1,2})?$ ]] || die 'Source must be a numeric IP address or CIDR'
            [[ $family != ip6 ]] || die 'An IPv4 source requires --family inet or ip'
            source_expr="ip saddr $source "
        fi
    fi
fi

# A dry-run opening needs neither root nor nft; closing still needs a rule handle.
if (( ! dry_run )) || [[ -n $close ]]; then
    command -v nft >/dev/null || die 'Install nftables first (the nft command is missing)'
    ((EUID == 0)) || die 'Run with sudo/root (or use --dry-run to inspect an opening)'
    if ! chain_dump=$(nft -a -n list chain "$family" "$table" "$chain"); then
        die "Cannot read $family $table $chain; select your existing inbound chain with --family/--table/--chain"
    fi
fi

if [[ -n $close ]]; then
    handle=''
    while IFS= read -r line; do
        if [[ $line == *"comment \"nft-hole:$close\""* && $line =~ \#\ handle\ ([0-9]+)$ ]]; then
            [[ -z $handle ]] || die 'Multiple rules have this ID; inspect the chain manually'
            handle=${BASH_REMATCH[1]}
        fi
    done <<< "$chain_dump"
    [[ -n $handle ]] || die "Opening $close was not found in $family $table $chain"
    printf -v transaction 'delete rule %s %s %s handle %s\ndelete set %s %s %s\n' \
        "$family" "$table" "$chain" "$handle" "$family" "$table" "$close"
else
    set_name="nft_hole_${BASHPID}_${RANDOM}_${RANDOM}"
    printf -v transaction 'create set %s %s %s { type inet_service; flags timeout; elements = { %s timeout %s }; }\ninsert rule %s %s %s %s%s dport @%s counter accept comment "nft-hole:%s"\n' \
        "$family" "$table" "$set_name" "$port" "$duration" \
        "$family" "$table" "$chain" "$source_expr" "$proto" "$set_name" "$set_name"
fi

if ((dry_run)); then
    printf '%s' "$transaction"
    exit 0
fi

# One atomic transaction: a rejected rule cannot leave a partially opened port.
nft -f - <<< "$transaction"
if [[ -n $close ]]; then
    printf 'Removed opening %s.\n' "$close"
else
    printf 'Opened %s/%s for %s from %s in %s %s %s.\n' \
        "$proto" "$port" "$duration" "${source:-all sources}" "$family" "$table" "$chain"
    printf 'Close early or clean up after expiry:\n  sudo bash %q --family %q --table %q --chain %q --close %q\n' \
        "${BASH_SOURCE[0]}" "$family" "$table" "$chain" "$set_name"
fi
