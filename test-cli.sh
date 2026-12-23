#!/bin/sh
set -eu
cd "$(dirname "$0")"
dir=$(mktemp -d)
trap 'if [ -n "${watchpid:-}" ]; then kill "$watchpid" 2>/dev/null || true; wait "$watchpid" || true; fi; rm -rf "$dir"' EXIT
# Only a temporary copy can use the mock. Never run privileged.
test "$(id -u)" != 0
sed -e 's|/var/run/throne-ks|./run|' -e 's|/sbin/pfctl|./mock|' -e '/if \$> != 0;/d' \
    -e 's|/bin/launchctl|./launchctl|' \
    -e 's/TRIAL_SECONDS => 60/TRIAL_SECONDS => 3/' \
    -e 's|/usr/sbin/netstat|./netstat|g;s|/bin/ps|./ps|g;s|/sbin/ifconfig|./ifconfig|g' throne-ks > "$dir/cli"
cp servers.example.conf "$dir/servers.conf"
cp local.throne-killswitch.plist "$dir/job.plist"
cd "$dir"
if [ "$#" = 0 ]; then
    # Inject deterministic routing messages into the temporary copy only.
    cat > socket.inc <<'PERL'
    unlink 'events';
    socket(my $test, Socket::AF_UNIX(), Socket::SOCK_DGRAM(), 0) or die $!;
    bind($test, Socket::sockaddr_un('events')) or die $!;
    return $test;
PERL
    sed -i '' '/^sub route_socket {/r socket.inc' cli
fi
notify_route() {
    /usr/bin/perl -MSocket -e '
        socket(my $s, AF_UNIX, SOCK_DGRAM, 0) or die $!;
        send($s, pack("SCC", 4, 5, $_), 0, sockaddr_un("events")) or die $! for @ARGV;
    ' "$@"
}
chmod +x cli
printf '#!/bin/sh\necho "state = running"\necho "program = /Library/ThroneKillSwitch/throne-ks"\n' > launchctl
chmod +x launchctl
printf '#!/bin/sh\necho netstat >> calls\ncat sockets\n' > netstat
printf '#!/bin/sh\necho ps >> calls\ncat processes\n' > ps
printf '#!/bin/sh\necho ifconfig >> calls\necho "$1: flags=8051<$(cat flags)>"\n' > ifconfig
chmod +x netstat ps ifconfig
echo 'UP,POINTOPOINT,RUNNING' > flags
echo "$$ 0 /Applications/Throne.app/Contents/MacOS/ThroneCore" > processes
socket() {
    echo "kctl 0 0 ThroneCore:$$ 00000 $1 5 com.apple.net.utun_control"
}
socket 5 > sockets
cat > mock <<'MOCK'
#!/bin/sh
set -eu
echo "$*" >> calls
a='-a com.apple/000.throne-ks'
case "$*" in
    "$a -s rules") if test -s rules; then cat rules; else echo 'pfctl: DIOCGETRULES: Invalid argument' >&2; fi ;;
    "-a com.apple -s Anchors") echo '  com.apple/250.ApplicationFirewall' ;;
    "-s rules") cat parent ;;
    "-s info") echo 'Status: Enabled for 1 day'; echo "  current entries   $(wc -l < states)" ;;
    "-s states") cat states ;;
    "$a -o none -nvf -") /sbin/pfctl "$@" ;;
    "$a -t "*' -T show') sed -n "s/^table <$4> const { \(.*\) }/\1/p" tables | tr -d ',' ;;
    "-s References") cat refs ;;
    "-E") echo "$$ pfctl 12345 date" >> refs; echo 'Token : 12345' >&2 ;;
    "-X 12345") sed '/ pfctl 12345 /d' refs > next; mv next refs ;;
    "$a -o none -nf -") /sbin/pfctl "$@" ;;
    "$a -o none -f -") test ! -f fail; cat > rules ;;
    "$a -F rules") : > rules ;;
    "-F states") touch reset ;;
    *) echo "Unexpected command: $*" >&2; exit 1 ;;
esac
MOCK
chmod +x mock
: > states
: > rules
: > parent
echo '111 other 999 date' > refs
if [ "${1:-}" = --launchd ]; then
    label=local.throne-killswitch.test.$$
    domain=gui/$(id -u)
    dir=$(pwd -P)
    echo 'anchor "com.apple/*" all' > parent
    plutil -replace Label -string "$label" job.plist
    sed -i '' "s@/Library/ThroneKillSwitch/throne-ks@$dir/cli@" job.plist
    plutil -insert WorkingDirectory -string "$dir" job.plist
    plutil -replace StandardErrorPath -string "$dir/stderr" job.plist
    launchctl bootstrap "$domain" "$dir/job.plist"
    trap 'launchctl bootout "$domain/$label" || true; rm -rf "$dir"' EXIT
    for i in 1 2 3 4 5; do
        grep -q utun4 rules && break
        sleep 1
    done
    grep -q utun4 rules || { cat stderr; exit 1; }
    grep -q 'Early block verified' stderr
    test "$(grep -c '^-E$' calls)" -eq 1
    test "$(grep -c ' -f -$' calls)" -eq 2
    if grep -q ' -F ' calls; then exit 1; fi
    ./cli status | grep 'Watcher: running'
    ./cli disable
    sleep 6
    test ! -s rules
    ./cli status | grep 'Watcher: off'
    launchctl kickstart "$domain/$label"
    sleep 2
    grep -q utun4 rules
    ./cli disable
    echo 'launchd OK'
    exit
fi
reject() {
    if ./cli "$@" > error 2>&1; then echo "Unexpected success: $*"; exit 1; fi
}
test "$(./cli detect)" = utun4
socket 7 >> sockets
reject detect
socket 5 > sockets
echo 'POINTOPOINT' > flags
reject detect
echo 'UP,POINTOPOINT,RUNNING' > flags
mv processes trusted
echo "$$ 0 /tmp/ThroneCore" > processes
reject detect
mv trusted processes
./cli check
./cli status | grep DISABLED
reject enable
test ! -s rules
echo 'anchor "com.apple/*" all' > parent
if [ "${1:-}" = --doctor ]; then
    ./cli enable
    cp rules tables
    /sbin/pfctl -o none -nvf - < tables 2>/dev/null | grep -E '^(pass|block) ' > rules
    # Hold the watcher lock independently of the mocked rule snapshot.
    run_doctor() {
        /usr/bin/perl -MFcntl=:flock -e 'open my $f, ">>", "run/watch.lock" or die; flock $f, LOCK_EX or die; system "./cli", "doctor"; exit($? >> 8)'
    }
    : > calls
    run_doctor
    echo 'all tcp 192.0.2.1:12345 -> 203.0.113.1:443 ESTABLISHED:ESTABLISHED' > states
    rc=0; run_doctor > result || rc=$?
    test "$rc" = 1
    grep -q 'outbound 1, floating 1' result
    if grep -q '203.0.113' result; then exit 1; fi
    : > states
    sed -i '' 's/192.0.2.10/192.0.2.12/' tables
    rc=0; run_doctor > result || rc=$?
    test "$rc" = 2
    grep -q 'Address tables .*FAIL' result
    sed -i '' 's/utun4/utun9/' rules
    rc=0; run_doctor > result || rc=$?
    test "$rc" = 2
    grep -q 'Rules match .*FAIL' result
    echo bad > servers.conf
    rc=0; run_doctor > result || rc=$?
    test "$rc" = 2
    grep -q INVALID result
    if grep -Eq '(^| )-(E|F|X|f)( |$)' calls; then exit 1; fi
    echo 'doctor OK'
    exit
fi
reject enable --early-block
reject watch --early-block --config missing.conf
grep -q 'Early block verified' error
grep -q '^block drop out quick all' rules
grep -q 'port 68 to any port 67' rules
if grep -Eq 'utun|ks_main' rules; then exit 1; fi
./cli disable
test ! -s rules
reject reload
reject enable --tun en0
touch fail
reject enable
test ! -e run/ref
test "$(wc -l < refs)" -eq 1
rm fail
./cli enable --tun utun4
reject trial
./cli enable
test "$(wc -l < refs)" -eq 2
./cli status | grep 'RULES LOADED'
cp rules old
echo 'invalid' > invalid
reject reload --config invalid
touch fail
reject reload
rm fail
cmp rules old
sed 's/8443/9443/' servers.conf > new
./cli reload --config new
grep -q 9443 rules
grep -q utun4 rules
test ! -e reset
./cli reload --tun none --flush-states
test -e reset
if grep -q utun rules; then exit 1; fi
rm servers.conf
./cli disable
./cli disable
test ! -s rules
test "$(cat refs)" = '111 other 999 date'
cp new servers.conf
./cli enable
echo '999 other 12345 date' > refs
reject status
grep -q DEGRADED error
./cli disable
test "$(cat refs)" = '999 other 12345 date'
await_rule() {
    for i in 1 2 3 4 5 6; do
        if grep -q '^block drop out quick all' rules; then
            if [ "$1" = none ]; then
                if ! grep -q utun rules; then return; fi
            elif grep -q "on $1 " rules; then return; fi
        fi
        sleep 1
    done
    cat watch.log
    exit 1
}
./cli watch > watch.log 2>&1 &
watchpid=$!
await_rule utun4
if [ "${1:-}" = --benchmark ]; then
    : > calls
    sleep 22
    kill -0 "$watchpid"
    sort calls | uniq -c
    echo "Total in 22s: $(wc -l < calls)"
    cat watch.log
    exit
fi
reject watch
./cli status | grep 'Watcher: running'
: > sockets
notify_route 4
sleep 0.2
grep -q utun4 rules
notify_route 13 14 18
await_rule none
socket 8 > sockets
notify_route 12
await_rule utun7
grep -q 'PF_ROUTE active' watch.log
if grep -q 'Switching to polling' watch.log; then exit 1; fi
# Discover a different owner, then stop it without sending a route event.
sleep 30 &
owner=$!
sed -i '' "s/^$$ /$owner /" processes
socket 9 | sed "s/ThroneCore:$$ /ThroneCore:$owner /" > sockets
notify_route 14
await_rule utun8
kill "$owner"
wait "$owner" 2>/dev/null || true
sed -i '' "s/^$owner /$$ /" processes
: > sockets
await_rule none
# A broken message must restore polling even without another notification.
/usr/bin/perl -MSocket -e 'socket(my $s, AF_UNIX, SOCK_DGRAM, 0) or die $!;
    send($s, "bad", 0, sockaddr_un("events")) or die $!'
sleep 0.3
grep -q 'Switching to polling' watch.log
socket 8 > sockets
await_rule utun7
kill -TERM "$watchpid"
wait "$watchpid"
watchpid=
await_rule none
./cli watch > watch.log 2>&1 &
watchpid=$!
await_rule utun7
./cli disable
wait "$watchpid"
watchpid=
test ! -s rules
echo '111 other 999 date' > refs
reject trial --flush-states
reject trial --tun utun7
./cli trial --tun none
await_rule none
test -f run/trial
reject reload
./cli disable
test ! -s rules
./cli trial > watch.log 2>&1 &
watchpid=$!
await_rule utun7
reject enable
./cli status | grep 'Trial rollback pending'
kill -KILL "$watchpid"
wait "$watchpid" 2>/dev/null || true
watchpid=
sleep 4
test ! -s rules
test ! -e run/trial
test "$(cat refs)" = '111 other 999 date'
./cli trial | grep 'Trial rolled back'
test ! -s rules
echo 'CLI OK'
