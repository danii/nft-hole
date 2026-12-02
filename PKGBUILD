# Maintainer: danii
# SPDX-License-Identifier: WTFPL
pkgname=nft-hole
pkgver=0.1.0
pkgrel=1
pkgdesc='Open temporary inbound firewall ports with kernel-managed nftables timeouts'
url='https://github.com/danii/nft-hole'
arch=('any')
license=('WTFPL')
depends=('bash' 'coreutils' 'nftables')
optdepends=('sudo: run privileged operations as a regular user')
# This small script is shipped directly with the package sources.
source=('nft-hole.sh' 'LICENSE')

check() {
    bash -n "$srcdir/nft-hole.sh"
    bash "$srcdir/nft-hole.sh" --help > /dev/null
    bash "$srcdir/nft-hole.sh" 8080 --dry-run > /dev/null
}

package() {
    install -Dm755 "$srcdir/nft-hole.sh" "$pkgdir/usr/bin/nft-hole"
    install -Dm644 "$srcdir/LICENSE" "$pkgdir/usr/share/licenses/$pkgname/LICENSE"
}
sha256sums=('d35848d97bc61c1fe47ae2976e6364d1e25fd855c33378b9cda2f62147015b23'
            '96f17857f3eb28a7d93dad930bc099a3cb65a9a2afb37069bfd1ba5ec5964389')
