# Security

This project runs as root and changes outbound traffic filtering. Review the
code and the files you install. Use only a trusted checkout. Keep a local
console and the recovery commands in the README available.

If you find a vulnerability, use **Report a vulnerability** in GitHub's
Security tab when available. If private reporting is unavailable, open an
issue asking for a private contact channel without including sensitive
details. Provide the affected version, macOS version, impact and a minimal
reproduction with documentation-only addresses through the private channel.

Do not publish real endpoints, account details, unredacted logs, captures
or PF state dumps. A successful diagnostic snapshot cannot rule out earlier
leaks, changes to other PF anchors, or exposure before the daemon starts.
