#!/usr/bin/env bash
# Make the inputs the native tier tests read (test-t4.sh, test-t5.sh,
# test-send-email.sh, test-svn.sh), the way they were made by hand on
# 30 Nov 2026: reference files come from the x86_64 MSYS2 tools of the shell
# this runs in, so the ARM64 builds are checked against them.
#
#   GITTREE=C:/gfw-native/official GITSRC=/c/ci-state/gitbuild \
#       bash crossarm64/test/gfw-native/fixtures.sh /c/ci-state/run/gfw-tests
#
# GITTREE  a Git for Windows ARM64 tree: its native git.exe and Git.pm run
#          git send-email and git svn on our perl
# GITSRC   a Git source tree of the same version: GfW 2.55 ships no git-svn,
#          so it is made from git-svn.perl and perl/Git/SVN* here
# Then run the tests with GFW_TESTS set to the output folder.
set -euo pipefail
OUT=${1:?output folder}
GITTREE=${GITTREE:?set GITTREE to a Git for Windows ARM64 tree}
GITSRC=${GITSRC:?set GITSRC to a Git source tree}
S=/usr/aarch64-pc-cygwin
for t in xz zstd gzip lz4 bzip2 tar file; do
  command -v $t >/dev/null || { echo "need the x86_64 $t in this shell"; exit 1; }
done
rm -rf "$OUT"; mkdir -p "$OUT"/{t4,t5/ftest}

# t4: compressors and tar
cd "$OUT/t4"
head -c 3000000 /dev/urandom > random.bin
for i in $(seq 1 20000); do echo "line $i of a fairly repetitive text file for compression"; done > text.txt
zstd -q -19 -c text.txt > text.x64.zst
gzip -9 -c text.txt > text.x64.gz
lz4 -q -9 -c text.txt > text.x64.lz4
xz -9 -c text.txt > text.x64.xz
mkdir -p tree/sub/deep && cp text.txt tree/a.txt && cp random.bin tree/sub/b.bin && echo hi > tree/sub/deep/c.txt
ln -sf a.txt tree/link.txt 2>/dev/null || true
tar -czf tree.x64.tar.gz tree
tar -cJf tree.x64.tar.xz tree

# t5: pcre2, less, file, nano
cd "$OUT/t5"
cp ../t4/text.txt .
printf 'apple 12\nbanana 7\ncherry 30\nGr\xc3\xbc\xc3\x9fe aus M\xc3\xbcnchen\nfoo=bar; baz=qux\nprice: $42.50\n' > words.txt
cp ../t4/text.x64.gz ../t4/text.x64.zst ../t4/text.x64.lz4 ../t4/text.x64.xz ../t4/tree.x64.tar.gz ../t4/tree.x64.tar.xz words.txt ftest/
bzip2 -c text.txt > ftest/text.bz2
cp "$S/usr/bin/xz.exe" ftest/arm64-xz.exe
cp "$S/usr/bin/msys-lzma-5.dll" ftest/
cp /usr/bin/ls.exe ftest/x64-ls.exe
printf '#!/bin/sh\necho hi\n' > ftest/script.sh
printf '\x89PNG\r\n\x1a\n\0\0\0\rIHDR\0\0\0\x01\0\0\0\x01\x08\x06\0\0\0\x1f\x15\xc4\x89' > ftest/tiny.png
# the references and ftest/ belong together (gzip timestamps, PE sections)
file ftest/* > file-x64.out
file -z ftest/text.bz2 ftest/text.x64.gz ftest/text.x64.xz ftest/text.x64.zst ftest/text.x64.lz4 \
  ftest/tree.x64.tar.gz ftest/tree.x64.tar.xz > file-z-x64.out
file --mime ftest/* > file-mime-x64.out

# t4/gitarm64: native git + Git.pm from the GfW tree, plus git-svn
K=$OUT/t4/gitarm64/clangarm64
mkdir -p "$K"
cp -a "$(cygpath -u "$GITTREE")/clangarm64/." "$K/"
mkdir -p "$K/share/perl5/Git"
cp -a "$GITSRC/perl/Git/SVN.pm" "$GITSRC/perl/Git/SVN" "$K/share/perl5/Git/"
ver=$(sed -n 's/^GIT_VERSION *= *//p' "$GITSRC/GIT-VERSION-FILE")
# what git's Makefile does with the fixed-prefix header: the tests set
# PERL5LIB, so the header only has to keep GITPERLLIB working
sed -e '1s|^#!.*perl.*|#!/usr/bin/perl|' \
    -e "1a use lib (split(/:/, \$ENV{GITPERLLIB} || '/clangarm64/share/perl5'));" \
    -e "s/@GIT_VERSION@/$ver/g" "$GITSRC/git-svn.perl" > "$K/libexec/git-core/git-svn"
chmod +x "$K/libexec/git-core/git-svn"
echo "fixtures in $OUT (git $ver from $GITTREE)"
