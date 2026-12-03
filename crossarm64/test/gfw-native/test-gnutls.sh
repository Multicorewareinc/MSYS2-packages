#!/bin/bash
# Native ARM64 checks for gnutls: key/cert generation, a loopback TLS 1.3
# handshake between gnutls-serv and gnutls-cli, and a real server if reachable.
pass=0; fail=0
ok() { echo "PASS: $1"; pass=$((pass+1)); }
ko() { echo "FAIL: $1 -- $2"; fail=$((fail+1)); }
B=/usr/bin
T=$(mktemp -d); cd "$T" || exit 1

out=$($B/gnutls-cli --version 2>&1 | head -1 | tr -d '\r'); echo "$out" | grep -q '3.8.13' && ok "gnutls-cli --version ($out)" || ko "gnutls-cli version" "$out"

$B/certtool --generate-privkey --key-type=ecdsa --outfile key.pem >/dev/null 2>&1 && ok "certtool ecdsa key" || ko "certtool key" "$(cat key.pem 2>&1 | head -2)"
cat > tmpl <<'EOF'
cn = localhost
dns_name = localhost
expiration_days = 2
tls_www_server
signing_key
ca
EOF
$B/certtool --generate-self-signed --load-privkey key.pem --template tmpl --outfile cert.pem >/dev/null 2>&1 && ok "certtool self-signed cert" || ko "certtool cert" ""
out=$($B/certtool --certificate-info --infile cert.pem 2>&1 | tr -d '\r' | grep -m1 'Subject:'); echo "$out" | grep -q 'CN=localhost' && ok "certtool reads cert ($out)" || ko "certtool info" "$out"

# RSA key + hash check too (exercises nettle/gmp paths)
$B/certtool --generate-privkey --key-type=rsa --bits=2048 --outfile rsa.pem >/dev/null 2>&1 && ok "certtool rsa-2048 key" || ko "certtool rsa" ""

# Loopback handshake
port=$((20000 + RANDOM % 20000))
$B/gnutls-serv --x509keyfile key.pem --x509certfile cert.pem -p $port --echo > serv.log 2>&1 &
spid=$!
for i in $(seq 1 30); do grep -q 'listening' serv.log 2>/dev/null && break; sleep 0.5; done
out=$(echo hello-arm64 | timeout 20 $B/gnutls-cli --x509cafile cert.pem -p $port localhost 2>&1 | tr -d '\r')
kill $spid 2>/dev/null; wait $spid 2>/dev/null
echo "$out" | grep -q 'Handshake was completed' && ok "loopback handshake" || ko "loopback handshake" "$(echo "$out" | tail -5)"
echo "$out" | grep -m1 -E 'Description:' | sed 's/^/  /'
echo "$out" | grep -q 'hello-arm64' && ok "loopback echo" || ko "loopback echo" "$(echo "$out" | tail -3)"

# Real server, system trust store (skip if offline)
if [ -f /usr/ssl/certs/ca-bundle.crt ]; then
  out=$(echo | timeout 20 $B/gnutls-cli github.com 2>&1 | tr -d '\r')
  if echo "$out" | grep -q 'Handshake was completed'; then ok "github.com via ca-bundle"
  elif echo "$out" | grep -qiE 'resolve|connect'; then echo "SKIP: github.com (network)"
  else ko "github.com" "$(echo "$out" | grep -iE 'verif|error' | head -3)"; fi
else echo "SKIP: /usr/ssl/certs/ca-bundle.crt not present in this root"; fi

cd /; rm -rf "$T"
echo "RESULT: $pass passed, $fail failed"
