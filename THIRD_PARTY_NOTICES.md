# Third-party and provenance notices

Copu has no third-party Swift package dependencies and vendors no third-party
source code.

## Multitouch interoperability declarations

`Sources/Copu/Multitouch.swift` dynamically resolves symbols from Apple's
undocumented `MultitouchSupport.framework`. The Swift implementation is part of
Copu and is licensed under the repository's MIT License. The framework symbol
names and touch-record field order are interoperability facts that have been
documented publicly for many years. Historical technical references include:

- Costantino Pistagna's 2009 MultitouchSupport proof of concept:
  <https://gist.github.com/atr000/249321>
- Kivy's macOS touch provider documentation:
  <https://kivy.org/doc/stable/_modules/kivy/input/providers/mactouch.html>

Those references are not copied into or redistributed with Copu. Apple does not
document or support this private framework, and it may change without notice.

## Artwork

`Support/AppIcon.png` was generated specifically for Copu with OpenAI image
generation tooling on 2026-08-16, without a reference image.
`Support/READMEBanner.png` was generated with the same tooling on 2026-08-19,
using the app icon only as a style and color reference. Neither asset uses an
Apple SF Symbol or third-party artwork. Both are distributed under the same MIT
License as the rest of this repository. See `ARTWORK.md` for the prompts and
provenance details.
