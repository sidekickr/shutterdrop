# Shutterdrop

An iPhone and iPad camera that saves photos straight to a folder in the Files app. Pick a
folder once, in iCloud Drive or on the device, and every photo lands there as an upright
JPEG named by the moment it was taken.

It is for shooting photos that go into a project rather than a photo library: with a folder
in iCloud Drive they sync to a Mac, ready for whatever reads them next.

**Status:** designed, not built yet. The design is in [docs/design.md](docs/design.md).

## Requirements

- iOS or iPadOS 26.0 or later
- Xcode 27
- A physical device for the camera; the simulator runs the tests

To run it on your own device, change the development team and the bundle ID in the project's
signing settings.
