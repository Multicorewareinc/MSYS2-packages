#!/usr/bin/env bash
# Assemble the two trees of the install test in C:\gfw-native (the scripts
# here use that path): official/ = the Git for Windows ARM64 release as it is,
# native/ = the same release with every x64 file of its MSYS side replaced by
# our aarch64-pc-cygwin builds.  Run from an x86_64 MSYS2 shell (MSYSTEM=MSYS)
# that has the aarch64 sysroot and cross binutils installed.
#
#   TARBALL=/c/gfw-dl/Git-2.55.0.5-arm64.tar.bz2 PKGDEST=$HOME/aarch64-pkgs \
#       bash crossarm64/test/gfw-native/setup.sh
#
# Fails if any msys-/cyg import is left unresolved in native/.
set -uo pipefail
HERE="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
G=/c/gfw-native
TARBALL=${TARBALL:?set TARBALL to Git-<ver>-arm64.tar.bz2}
export PKGDEST=${PKGDEST:?set PKGDEST to the folder holding userland/*.pkg.tar.zst}
S=/usr/aarch64-pc-cygwin

rm -rf "$G/official" "$G/native" "$G/x"
mkdir -p "$G/official" "$G/native"
cp "$HERE"/*.sh "$G/"
tar xjf "$TARBALL" -C "$G/official" && tar xjf "$TARBALL" -C "$G/native" || exit 1
echo "release: $(basename "$TARBALL"), $(wc -l < "$G/official/etc/package-versions.txt") packages"

echo "== pescan official"; bash "$G/pescan.sh" "$G/official" > "$G/scan-official.txt"
awk '{print $1}' "$G/scan-official.txt" | sort | uniq -c
echo "== swap";  bash "$G/swap.sh"
echo "== swap2"; bash "$G/swap2.sh"
# Not covered by swap2 for 2.55 (see README): tig needs pcre2-posix; the old
# libcbor and gcc_s DLLs are superseded by msys-cbor-0.14 and cyggcc_s-seh-1.
echo "== manual swaps"
cp -f "$S/usr/bin/msys-pcre2-posix-3.dll" "$G/native/usr/bin/"
rm -f "$G/native/usr/bin/msys-cbor-0.11.dll" "$G/native/usr/bin/msys-gcc_s-seh-1.dll"
echo "== overlay"; bash "$G/overlay.sh"
echo "== deps";    bash "$G/deps.sh" | head -5
awk '{print $1}' "$G/scan-native.txt" | sort | uniq -c
echo "x64 left:"; grep '^x64' "$G/scan-native.txt"
n=$(grep -c . "$G/deps-missing.txt" 2>/dev/null || true)
[[ ${n:-0} == 0 ]] || { echo "ERROR: $n unresolved imports:"; cat "$G/deps-missing.txt"; exit 1; }
echo "== trees ready: $G/official $G/native"
