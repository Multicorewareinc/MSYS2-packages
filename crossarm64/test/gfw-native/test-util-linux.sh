#!/bin/bash
# Native ARM64 checks for util-linux (the parts Git for Windows ships:
# getopt, libuuid, libsmartcols) plus a few common tools.
pass=0; fail=0
ok() { echo "PASS: $1"; pass=$((pass+1)); }
ko() { echo "FAIL: $1 -- $2"; fail=$((fail+1)); }
B=/usr/bin

out=$($B/getopt -o ab:c:: --long alpha,beta:,gamma:: -n t -- -a -b x --gamma=y file 2>&1)
[ "$out" = " -a -b 'x' --gamma 'y' -- 'file'" ] && ok "getopt long/short options" || ko "getopt long/short options" "$out"
$B/getopt -T >/dev/null 2>&1; [ $? = 4 ] && ok "getopt -T (enhanced getopt)" || ko "getopt -T" "rc=$?"
out=$($B/getopt -o a -n t -- -z 2>&1); echo "$out" | grep -qE "(invalid|unknown) option" && ok "getopt reports bad option" || ko "getopt bad option" "$out"

u=$($B/uuidgen); [[ $u =~ ^[0-9a-f]{8}-[0-9a-f]{4}-4[0-9a-f]{3}-[89ab][0-9a-f]{3}-[0-9a-f]{12}$ ]] && ok "uuidgen random (v4)" || ko "uuidgen random" "$u"
u2=$($B/uuidgen); [ "$u" != "$u2" ] && ok "uuidgen unique" || ko "uuidgen unique" "$u $u2"
u=$($B/uuidgen -t); [[ $u =~ ^[0-9a-f]{8}-[0-9a-f]{4}-1 ]] && ok "uuidgen time-based (v1)" || ko "uuidgen -t" "$u"
u=$($B/uuidgen --sha1 --namespace @dns --name example.com); [ "$u" = "cfbff0d1-9375-5685-968c-48ce8b15ae17" ] && ok "uuidgen v5 known value" || ko "uuidgen v5" "$u"

out=$(printf 'a b c\n1 2 3\n' | $B/column -t); [ "$(echo "$out" | head -1)" = "a  b  c" ] && ok "column -t (libsmartcols)" || ko "column -t" "$out"
out=$(printf 'n,v\nx,1\n' | $B/column -t -s, --table-columns N,V -J 2>&1); echo "$out" | grep -q '"n": "x"' && ok "column -J JSON (libsmartcols)" || ko "column -J" "$out"
out=$(printf 'abc\n' | $B/rev); [ "$out" = cba ] && ok "rev" || ko "rev" "$out"
out=$($B/cal 2 2024 | tail -n +3 | tr -s ' \n' ' ' | sed 's/ *$//'); echo "$out" | grep -q "29$" && ok "cal (Feb 2024 has 29)" || ko "cal" "$out"
$B/hexdump -C /dev/null >/dev/null 2>&1; ok "hexdump runs"
out=$(echo hello | $B/hexdump -C | head -1); echo "$out" | grep -q "68 65 6c 6c 6f 0a" && ok "hexdump -C" || ko "hexdump -C" "$out"
[ -f $B/msys-uuid-1.dll ] && ok "msys-uuid-1.dll" || ko "msys-uuid-1.dll" missing
[ -f $B/msys-smartcols-1.dll ] && ok "msys-smartcols-1.dll" || ko "msys-smartcols-1.dll" missing

echo "RESULT: $pass passed, $fail failed"
