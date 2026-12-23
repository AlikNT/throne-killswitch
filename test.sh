#!/bin/sh
set -eu
cd "$(dirname "$0")"
rules=$(./throne-ks servers.example.conf)
echo "$rules" | grep -q 'inet proto tcp to <ks_main> port { 443, 8443 } flags any no state'
echo "$rules" | grep -q 'inet proto udp to <ks_backup> port { 5443 }'
default_rules=$(sed '/^server_ipv6/d' servers.example.conf | ./throne-ks /dev/stdin)
test "$default_rules" = "$rules"
mixed='[main]
ips = 192.0.2.10, 2001:db8::10
tcp = 443'
if echo "$mixed" | ./throne-ks /dev/stdin 2>/dev/null; then exit 1; fi
dual=$(printf 'server_ipv6 = yes\n%s\n' "$mixed" | ./throne-ks /dev/stdin)
echo "$dual" | grep -q 'pass out quick proto tcp to <ks_main>'
test "$(echo "$rules" | grep -c 'to <ks_backup>')" = 1
test "$(echo "$rules" | grep -c '5443')" = 1
test "$(echo "$rules" | tail -1)" = 'block drop out quick all'
case "$rules" in *utun*) exit 1 ;; esac
tunnel=$(./throne-ks servers.example.conf utun4)
echo "$tunnel" | grep -q 'on utun4 all no state'
for lan in yes no; do
    for airdrop in yes no; do
        output=$(sed -e "s/^lan = yes/lan = $lan/" -e "s/^airdrop = yes/airdrop = $airdrop/" servers.example.conf | ./throne-ks /dev/stdin)
        echo "$output" | awk -v lan="$lan" -v air="$airdrop" '
            /block drop out quick proto .*53, 853/ { dns=NR }
            /on ! awdl0 to <local_nets>/ { localnet=NR }
            /on ! awdl0 proto udp to .*224.0.0.251/ { bonjour=NR }
            /on awdl0 inet6 proto tcp from fe80::\/10 to fe80::\/10/ { tcp=NR }
            /on awdl0 inet6 proto udp .*ff02::fb.*port 5353/ { mdns=NR }
            END {
                if ((lan=="yes") != !!localnet || !!localnet != !!bonjour) exit 1
                if ((air=="yes") != !!tcp || !!tcp != !!mdns) exit 1
                if ((localnet || tcp) && (!dns || (localnet && dns>=localnet) || (tcp && dns>=tcp))) exit 1
                if ($0!="block drop out quick all") exit 1
            }'
    done
done
legacy=$(sed '/^lan =/d; /^airdrop =/d' servers.example.conf | ./throne-ks /dev/stdin)
test "$legacy" = "$output"
for option in 'lan = maybe' 'airdrop = yes'; do
    if { echo "$option"; cat servers.example.conf; } | ./throne-ks /dev/stdin 2>/dev/null; then exit 1; fi
done
for bad in 'ips=example.com' 'ips=0.0.0.0/0' 'ips=192.0.2.999' 'tcp=0' 'tcp=65536' 'udp=53,' 'tcp=443 } pass all' 'tcp=443' 'ips=::1' '[main]'; do
    case "$bad" in
        'tcp=443'|'ips=::1'|'[main]') extra='' ;;
        ips*) extra='tcp=443' ;;
        *) extra='ips=::1' ;;
    esac
    if result=$({ cat servers.example.conf; printf '\n[extra]\n%s\n%s\n' "$bad" "$extra"; } | ./throne-ks /dev/stdin 2>/dev/null); then
        echo "Unexpected success: $bad"; exit 1
    fi
    test -z "$result"
done
echo 'OK'
