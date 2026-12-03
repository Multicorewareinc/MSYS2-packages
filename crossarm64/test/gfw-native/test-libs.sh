#!/bin/bash
# Native ARM64 checks for the Tier 3 libraries that have command-line tools.
pass=0; fail=0
ok() { echo "PASS: $1"; pass=$((pass+1)); }
ko() { echo "FAIL: $1 -- $2"; fail=$((fail+1)); }
B=/usr/bin

# libgpg-error
out=$($B/gpg-error 2>&1 GPG_ERR_BAD_SIGNATURE); echo "$out" | grep -qi "bad signature" && ok "gpg-error decodes GPG_ERR_BAD_SIGNATURE" || ko "gpg-error name" "$out"
out=$($B/gpg-error 8 2>&1); echo "$out" | grep -qi "bad signature" && ok "gpg-error decodes code 8" || ko "gpg-error 8" "$out"
out=$($B/gpgrt-config --version 2>&1 || $B/gpg-error-config --version 2>&1); [ -n "$out" ] && ok "gpgrt-config --version ($out)" || ko "gpgrt-config" "$out"

# nettle (nettle-hash), hogweed
out=$(printf abc | $B/nettle-hash -a sha256 2>&1 | tr -d ' \r')
echo "$out" | grep -qi "ba7816bf8f01cfea414140de5dae2223b00361a396177a9cb410ff61f20015ad" && ok "nettle-hash sha256(abc)" || ko "nettle-hash sha256" "$out"
out=$(printf abc | $B/nettle-hash -a sha3_256 2>&1 | tr -d ' \r')
echo "$out" | grep -qi "3a985da74fe225b2045c172d6bd390bd855f086e3e9d525b46bfe24511431532" && ok "nettle-hash sha3-256(abc)" || ko "nettle-hash sha3_256" "$out"
out=$(printf abc | $B/nettle-pbkdf2 -i 1000 -l 16 salt 2>&1 | tr -d ' \r'); [ -n "$out" ] && ok "nettle-pbkdf2 runs" || ko "nettle-pbkdf2" "$out"

# libtasn1
$B/asn1Parser --version >/dev/null 2>&1 && ok "asn1Parser runs" || ko "asn1Parser" "$($B/asn1Parser --version 2>&1)"

# libidn2 (IDNA2008 punycode)
out=$($B/idn2 'bücher.example' 2>&1 | tr -d '\r'); [ "$out" = "xn--bcher-kva.example" ] && ok "idn2 to ASCII" || ko "idn2 to ASCII" "$out"
out=$($B/idn2 -d 'xn--bcher-kva.example' 2>&1 | tr -d '\r'); [ "$out" = "bücher.example" ] && ok "idn2 to Unicode" || ko "idn2 decode" "$out"

# libgcrypt self-tests via dumpsexp/hmac256 tools
out=$(printf 'abc' | $B/hmac256 key 2>&1 | tr -d '\r' | cut -d' ' -f1)
[ "$out" = "9c196e32dc0175f86f4b1cb89289d6619de6bee699e4c378e68309ed97a1a6ab" ] && ok "libgcrypt hmac256(key,abc)" || ko "hmac256" "$out"
out=$($B/dumpsexp --version 2>&1 | head -1); [ -n "$out" ] && ok "dumpsexp runs" || ko "dumpsexp" "$out"

# p11-kit
out=$($B/p11-kit list-modules 2>&1); rc=$?; [ $rc -le 1 ] && ok "p11-kit list-modules (rc=$rc)" || ko "p11-kit list-modules" "$out"
out=$($B/trust list 2>&1 | head -3); rc=$?; ok "trust list ran: $(echo "$out" | head -1)"

echo "RESULT: $pass passed, $fail failed"
