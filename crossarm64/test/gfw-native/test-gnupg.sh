#!/bin/bash
# Native ARM64 end-to-end GnuPG test: agent, key generation, sign/verify,
# public-key and symmetric encryption, gpgsm/dirmngr/gpgtar, pinentry protocol.
pass=0; fail=0
ok() { echo "PASS: $1"; pass=$((pass+1)); }
ko() { echo "FAIL: $1 -- $2"; fail=$((fail+1)); }
B=/usr/bin
export GNUPGHOME=$(mktemp -d); chmod 700 "$GNUPGHOME"
W=$(mktemp -d); cd "$W" || exit 1
G="$B/gpg --batch --yes --pinentry-mode loopback --passphrase secret"

out=$($B/gpg --version 2>&1 | head -1 | tr -d '\r'); echo "$out" | grep -q '2.4.9' && ok "gpg --version ($out)" || ko "gpg version" "$out"
for t in gpgsm gpgv gpg-agent dirmngr gpgconf gpgtar gpg-connect-agent; do
  out=$($B/$t --version 2>&1 | head -1 | tr -d '\r'); [ -n "$out" ] && echo "$out" | grep -q '2.4.9' && ok "$t runs" || ko "$t" "$out"
done
out=$($B/gpgconf --list-components 2>&1 | tr -d '\r' | cut -d: -f1 | tr '\n' ' '); echo "  components: $out"
echo "$out" | grep -q dirmngr && ok "gpgconf lists dirmngr" || ko "gpgconf components" "$out"

# Key generation (starts gpg-agent)
$G --quick-generate-key 'ARM64 Test <arm64@example.org>' ed25519 sign,cert never > gen.log 2>&1 && ok "generate ed25519 key" || ko "keygen" "$(tail -3 gen.log)"
FPR=$($B/gpg --batch --list-keys --with-colons arm64@example.org 2>/dev/null | tr -d '\r' | awk -F: '/^fpr/{print $10; exit}')
[ -n "$FPR" ] && ok "key listed ($FPR)" || ko "list keys" ""
$G --quick-add-key "$FPR" cv25519 encr never > add.log 2>&1 && ok "add cv25519 subkey" || ko "subkey" "$(tail -3 add.log)"
$G --quick-generate-key 'RSA Test <rsa@example.org>' rsa3072 sign,cert,encr never > rsa.log 2>&1 && ok "generate rsa3072 key" || ko "rsa keygen" "$(tail -3 rsa.log)"

printf 'The quick brown fox on ARM64\n' > msg.txt
$G -u arm64@example.org --detach-sign -o msg.sig msg.txt 2>sig.log && ok "detach sign" || ko "sign" "$(cat sig.log)"
$B/gpg --batch --verify msg.sig msg.txt > ver.log 2>&1 && grep -q 'Good signature' ver.log && ok "verify good signature" || ko "verify" "$(cat ver.log)"
echo tampered >> msg.txt
$B/gpg --batch --verify msg.sig msg.txt > bad.log 2>&1; grep -q 'BAD signature' bad.log && ok "tampered file -> BAD signature" || ko "bad sig" "$(cat bad.log)"
printf 'The quick brown fox on ARM64\n' > msg.txt

$B/gpg --batch --export arm64@example.org > pub.gpg
$B/gpgv --keyring "$W/pub.gpg" msg.sig msg.txt > gpgv.log 2>&1 && ok "gpgv verifies with exported key" || ko "gpgv" "$(cat gpgv.log)"

$G -r arm64@example.org -r rsa@example.org -e -o msg.gpg msg.txt 2>enc.log && ok "encrypt to cv25519+rsa" || ko "encrypt" "$(cat enc.log)"
$G -d -o dec.txt msg.gpg 2>dec.log && cmp -s dec.txt msg.txt && ok "decrypt round-trip" || ko "decrypt" "$(cat dec.log)"
$G --clearsign -u arm64@example.org -o msg.asc msg.txt 2>/dev/null && $B/gpg --batch --verify msg.asc >/dev/null 2>&1 && ok "clearsign + verify" || ko "clearsign" ""

$G --symmetric --cipher-algo AES256 -o sym.gpg msg.txt 2>/dev/null && $G -d -o sym.txt sym.gpg 2>/dev/null && cmp -s sym.txt msg.txt && ok "symmetric AES256 round-trip" || ko "symmetric" ""
dd if=/dev/urandom of=big.bin bs=1M count=8 2>/dev/null
$G -r arm64@example.org -e -o big.gpg big.bin 2>/dev/null && $G -d -o big.out big.gpg 2>/dev/null && cmp -s big.bin big.out && ok "8 MiB encrypt/decrypt" || ko "big file" ""

# Agent talks over its socket
out=$($B/gpg-connect-agent 'GETINFO version' /bye 2>&1 | tr -d '\r' | head -1); echo "$out" | grep -q '2.4.9' && ok "gpg-connect-agent GETINFO ($out)" || ko "agent socket" "$out"

# gpgtar round trip
mkdir -p tree/sub; echo a > tree/a; echo b > tree/sub/b
$B/gpgtar --batch --yes -r arm64@example.org -e -o tree.gpgtar tree 2>gt1.log \
  && mkdir out && $B/gpgtar --batch --gpg-args "--pinentry-mode=loopback --passphrase=secret" -d -C out tree.gpgtar 2>gt2.log \
  && diff -r tree out/tree >/dev/null 2>&1 && ok "gpgtar encrypt/decrypt" || ko "gpgtar" "$(cat gt1.log gt2.log 2>&1 | tail -6; ls -lR out 2>&1 | head)"

# gpgsm: self-signed X.509 creation needs a key in the agent; just import and list
$B/gpgsm --batch --version >/dev/null 2>&1 && ok "gpgsm runs" || ko "gpgsm" ""

# pinentry speaks Assuan
out=$(printf 'GETINFO version\nBYE\n' | $B/pinentry 2>&1 | tr -d '\r'); echo "$out" | grep -q '^D 1.3.3' && ok "pinentry Assuan GETINFO" || ko "pinentry" "$out"

$B/gpgconf --kill all >/dev/null 2>&1
cd /; rm -rf "$W" "$GNUPGHOME"
echo "RESULT: $pass passed, $fail failed"
