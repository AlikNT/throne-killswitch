# Throne Kill Switch for macOS

**English** · [Русский](README.ru.md) · [MIT](LICENSE)

A system-wide outbound firewall for [Throne](https://github.com/throneproj/Throne)
in TUN mode. A macOS LaunchDaemon runs independently of the app. It allows
traffic through the detected Throne tunnel, direct connections to configured
VPN servers and selected local services. If the tunnel disappears, the
outbound block stays in place. This is an independent community project.

> **Network access changes immediately on installation.** Use a local
> Terminal session. Keep this folder and the recovery commands available
> offline. Do not install over SSH. Existing PF states and traffic before
> the daemon starts may bypass the block. See [Limits](#limits).

## Requirements

- macOS with the system Perl, PF, `launchctl` and an administrator account.
  Tested on macOS 26, Intel. Other releases and Apple silicon need validation.
- Throne in `/Applications/Throne.app`, TUN enabled, with ThroneCore running
  as root. The system PF ruleset must include `anchor "com.apple/*"`.
- The public IP addresses, transport protocols and ports of your VPN servers.
  The tool does not read passwords, import profiles or resolve hostnames.

## Install

### 1. Prepare the configuration

Download **Code → Download ZIP** from the repository and extract it, or use
a Git clone. In Terminal, change to the directory containing `service.sh`.
Review the scripts before running them with administrator privileges.
No package manager or compilation is required.

```sh
chmod +x throne-ks service.sh
umask 077
cp -n servers.example.conf servers.conf
nano servers.conf
```

Replace **all** example groups. The addresses below are reserved for
documentation and will not connect to your server.

```ini
server_ipv6 = no
lan = no
airdrop = no

[main]
ips = 192.0.2.10, 192.0.2.11
tcp = 443, 8443
udp = 443

[backup]
ips = 198.51.100.20
udp = 5443
```

Each group needs one or more literal IP addresses and at least one TCP or
UDP port. All ports in a group apply to every address in that group. Use
separate groups for different permissions. Any application can use these
direct exceptions. Update the list when a server address changes.

Place global settings before the first group. Omitted settings default to
`no`. **The example file enables LAN and AirDrop**. Set them to `no` if
you do not need them, particularly on untrusted networks.

| Option | Effect of `yes` |
|---|---|
| `server_ipv6` | Accept IPv6 server addresses alongside IPv4. This does not change IPv6 inside the tunnel. |
| `lan` | Allow private and link-local IPv4/IPv6 ranges and Bonjour on interfaces other than awdl0. |
| `airdrop` | Allow link-local IPv6 TCP and mDNS on awdl0. Other services sharing that traffic may also use the exception. |

### 2. Check and run a 60-second trial

Connect Throne in TUN mode. Avoid running two kill switches together.
Switching off existing protection can expose traffic, so plan the transition
beforehand. Run these checks without sudo.

```sh
./service.sh check
./throne-ks detect
```

Expect a name such as `utun4`. If you see `none`, resolve the detection
problem before installing. To preview the generated rules, substitute
the detected name in `./throne-ks servers.conf utun4`.

```sh
sudo ./throne-ks trial
```

Test normal browsing and your VPN server connection. A separate timer
removes the trial rules after 60 seconds. To end the trial early, use
`sudo ./throne-ks disable` in a second terminal. Ctrl-C alone stops the
watcher and leaves the block until rollback. Wait for the trial to finish
before installing. A PF failure or a stuck operation can delay rollback.

### 3. Enable automatic startup

```sh
sudo ./service.sh install
sudo ./service.sh link
sudo throne-ks status
sudo throne-ks doctor
```

Installation starts protection immediately, **without a rollback timer**.
The optional `link` creates `/usr/local/bin/throne-ks`. If the command is
outside your PATH, use `sudo /Library/ThroneKillSwitch/throne-ks doctor`.
With Throne connected, check for `RULES LOADED`, `Watcher: running` and
the same interface in `Detected` and `Tunnel rule`.

## Manage the service

Run `service.sh` from the extracted project directory. The installed service
uses its own configuration under `/Library/ThroneKillSwitch`. Changes to the
checkout's `servers.conf` do not affect it.

| Task | Command |
|---|---|
| Show status | `sudo throne-ks status` |
| Check service, tunnel, rule order, address tables and PF states | `sudo throne-ks doctor` |
| Stop and remove the block until next start or reboot | `sudo ./service.sh stop` |
| Start again | `sudo ./service.sh start` |
| Update a running service from a new trusted checkout, keeping installed settings | `sudo ./service.sh update` |
| View recent startup and tunnel events | `sudo tail -20 /var/log/throne-killswitch.log` |

To change servers, edit the **installed** file, check it and reload the rules.

```sh
sudo nano /Library/ThroneKillSwitch/servers.conf
sudo throne-ks check && sudo throne-ks reload
sudo throne-ks doctor
```

`doctor` returns 0 for `OK`, 1 for `REVIEW` (for example no tunnel or
existing PF states) and 2 for `FAILED`. It reads local state without sending
network probes. After reboot, look for `Early block verified`, `PF verified`
and a tunnel name in the log. A disconnected VPN can legitimately show
`tunnel: none`.

## Recovery and removal

If internet access stops, run **`sudo ./service.sh stop`** locally. This
also stops launchd retries when the installed configuration is invalid.
If the project folder is unavailable, use the installed CLI after unloading
the daemon. Skip the first command if the job is already unloaded.

```sh
sudo launchctl bootout system/local.throne-killswitch
sudo /Library/ThroneKillSwitch/throne-ks disable
```

Fix the configuration before restarting. To uninstall, save any changes you
want to keep from the installed configuration, then run

```sh
sudo ./service.sh remove
```

This unloads the daemon and deletes its rules, plist, installed program,
configuration and managed link. The project directory and logs remain.

## Limits

- The daemon installs an early block allowing loopback, DHCP and essential
  ICMPv6 before discovering the tunnel. It cannot cover the time before
  macOS starts it and evaluates its PF anchor.
- Existing PF states can pass traffic without evaluating new rules. The
  service does not automatically clear them. `--flush-states` on enable or
  reload resets **all** PF states and can interrupt unrelated connections.
- macOS routing notifications (`PF_ROUTE`) trigger a tunnel check as soon as
  the watcher processes the event. Every 10 seconds, a fallback check
  revalidates the tunnel and PF even if no notification arrived. The watcher
  also checks whether the known ThroneCore PID still exists about once a
  second, using a system call. If the routing socket is unavailable, the
  watcher polls for the tunnel once a second. Missed events, interface name
  reuse and changes to other PF rules can affect protection. A detected
  interface does not guarantee VPN server reachability.
- DNS on ports 53 and 853 is blocked outside the tunnel except for explicit
  server exceptions. The tool does not identify DNS over HTTPS within
  otherwise allowed traffic. AirDrop and external IPv6 need further testing.

## Development

[Contributing and Git hooks](CONTRIBUTING.md) · [Architecture](AGENTS.md) ·
[Source map](docs/CONTEXT.md) · [Security reports](SECURITY.md)
