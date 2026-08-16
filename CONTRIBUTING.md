# Contributing to Copu

Thanks for helping improve Copu. Bug reports, focused feature proposals, tests,
documentation, and code changes are welcome.

## Development setup

You need macOS 14 or later and Xcode 15 or later, including its command-line
tools. From the repository root:

```sh
swift test
swift build -c release -Xswiftc -warnings-as-errors
./build.sh
```

Before submitting a change, also validate the support files:

```sh
zsh -n build.sh
plutil -lint Support/Info.plist
```

Changes to gesture recognition should include unit tests for the detector and a
brief note about manual testing on real trackpad hardware. Automated test
environments generally cannot exercise the private multitouch framework because
they do not expose a trackpad.

## Pull requests

- Keep each pull request focused on one change.
- Explain user-visible behavior and permission changes.
- Add or update tests when logic changes.
- Do not add telemetry, network communication, or third-party dependencies
  without discussing the privacy and maintenance tradeoffs first.
- Do not commit certificates, private keys, provisioning profiles, local
  snippet data, or generated build products.

By contributing, you agree that your contribution is licensed under the MIT
License in this repository.
