#!/bin/sh
set -eu
PATH=/usr/bin:/bin:/usr/sbin:/sbin
export PATH
cd "$(dirname "$0")"
label=local.throne-killswitch
home=/Library/ThroneKillSwitch
plist=/Library/LaunchDaemons/$label.plist
cli=/usr/local/bin/throne-ks

bootstrap_service() {
    # bootout may return before launchd releases the previous job's label.
    for attempt in 1 2 3 4 5; do
        if ! launchctl print "system/$label" >/dev/null 2>&1 &&
           launchctl bootstrap system "$plist"; then
            return 0
        fi
        sleep 1
    done
    return 1
}

check() {
    plutil -lint "$label.plist"
    test "$(plutil -extract Label raw "$label.plist")" = "$label"
    test "$(plutil -extract ProgramArguments.0 raw "$label.plist")" = "$home/throne-ks"
    test "$(plutil -extract ProgramArguments.1 raw "$label.plist")" = watch
    test "$(plutil -extract ProgramArguments.2 raw "$label.plist")" = --early-block
    ./throne-ks check
}
if [ "${1:-}" = check ]; then check; exit; fi
test "$(id -u)" = 0 || { echo 'Run service.sh as root' >&2; exit 1; }
case "${1:-}" in
    link)
        test -x "$home/throne-ks" || exit 1
        if [ -L "$cli" ] && [ "$(readlink "$cli")" = "$home/throne-ks" ]; then exit 0; fi
        if [ -e "$cli" ] || [ -L "$cli" ]; then
            echo "Refusing to overwrite $cli" >&2
            exit 1
        fi
        if [ ! -d /usr/local/bin ]; then mkdir -m 755 /usr/local/bin; fi
        ln -s "$home/throne-ks" "$cli"
        ;;
    install)
        check
        if [ -e "$home" ] || [ -L "$home" ] || [ -e "$plist" ] || [ -L "$plist" ] ||
           launchctl print "system/$label" >/dev/null 2>&1; then
            echo 'Existing installation or path. Refusing to overwrite.' >&2
            exit 1
        fi
        ./throne-ks status | grep -qx DISABLED || { echo 'Disable existing protection first.' >&2; exit 1; }
        mkdir -m 755 "$home"
        install -o root -g wheel -m 755 throne-ks "$home/throne-ks"
        install -o root -g wheel -m 600 servers.conf "$home/servers.conf"
        "$home/throne-ks" check
        install -o root -g wheel -m 644 "$label.plist" "$plist"
        launchctl bootstrap system "$plist"
        sleep 2
        "$home/throne-ks" status
        ;;
    update)
        plutil -lint "$label.plist"
        test -f "$home/throne-ks" && test -f "$plist" || exit 1
        launchctl print "system/$label" >/dev/null
        "$home/throne-ks" status | grep -qx 'Watcher: running'
        umask 077
        stage=$(mktemp -d "$home/update.XXXXXX")
        cleanup() {
            rm -f "$stage/throne-ks" "$stage/job" "$stage/old-cli" "$stage/old-job"
            rmdir "$stage"
        }
        trap cleanup EXIT
        install -o root -g wheel -m 755 throne-ks "$stage/throne-ks"
        install -o root -g wheel -m 644 "$label.plist" "$stage/job"
        "$stage/throne-ks" check --config "$home/servers.conf"
        cp -p "$home/throne-ks" "$stage/old-cli"
        cp -p "$plist" "$stage/old-job"
        rollback() {
            trap - EXIT
            echo 'Restoring previous service' >&2
            launchctl bootout "system/$label" 2>/dev/null || true
            mv -f "$stage/old-cli" "$home/throne-ks"
            mv -f "$stage/old-job" "$plist"
            bootstrap_service
            cleanup
        }
        # A normal watcher shutdown retains the PF block and reference.
        launchctl bootout "system/$label"
        trap rollback EXIT
        mv -f "$stage/throne-ks" "$home/throne-ks"
        mv -f "$stage/job" "$plist"
        bootstrap_service
        for i in 1 2 3 4 5 6 7 8 9 10; do
            sleep 1
            report=$("$home/throne-ks" status) || continue
            echo "$report" | grep -qx 'RULES LOADED' || continue
            echo "$report" | grep -qx 'Watcher: running' || continue
            echo "$report"
            trap cleanup EXIT
            exit 0
        done
        exit 1
        ;;
    start)
        if launchctl print "system/$label" >/dev/null 2>&1; then
            launchctl kickstart "system/$label"
        else
            bootstrap_service
        fi
        ;;
    stop|remove)
        if launchctl print "system/$label" >/dev/null 2>&1; then
            launchctl bootout "system/$label"
        fi
        "$home/throne-ks" disable
        if [ "$1" = remove ]; then
            if [ -L "$cli" ] && [ "$(readlink "$cli")" = "$home/throne-ks" ]; then
                rm "$cli"
            fi
            rm -f "$plist" "$home/throne-ks" "$home/servers.conf"
            rmdir "$home"
        fi
        ;;
    *) echo 'Usage: service.sh check|install|update|link|start|stop|remove' >&2; exit 1 ;;
esac
