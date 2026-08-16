# Security policy

## Supported versions

Security fixes are made on the latest revision of the `main` branch. Copu does
not currently publish signed binary releases or provide an automatic updater.

## Reporting a vulnerability

Please use the repository host's private security-advisory feature when it is
available. Do not open a public issue for a vulnerability that could expose a
user's snippets, clipboard contents, or macOS privacy permissions. For
non-sensitive bugs, a normal issue is appropriate.

Include the affected macOS version, reproduction steps, impact, and whether the
issue requires Accessibility or Input Monitoring permission. Please avoid
including real snippet or clipboard contents in a report.

## Data and permissions

Copu has no telemetry or network communication. It stores snippets as plaintext
on the local Mac with owner-only file permissions, writes selected text to the
system clipboard, and can synthesize Command-V when Accessibility permission is
enabled. Raw trackpad frames are evaluated in memory and are not recorded.
