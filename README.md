# Shutterdrop

An iPhone and iPad camera that saves photos straight to a folder in the Files app. Pick a
folder once, in iCloud Drive or on the device, and every photo lands there as an upright
JPEG named by the moment it was taken. On a device with a LiDAR scanner the name and the
metadata also hold the distance to the middle of the picture.

It is for shooting photos that go into a project rather than a photo library: with a folder
in iCloud Drive they sync to a Mac, ready for whatever reads them next.

How it works and why is in [docs/design.md](docs/design.md). The App Store texts and
screenshots are in [app_store](app_store/README.md).

## Requirements

- iOS or iPadOS 26.0 or later
- Xcode 27
- A physical device for real photos; the simulator shows a test card in place of the camera

To run it on your own device, change the development team and the bundle ID in the project's
signing settings. `./scripts/baseline.sh` runs the tests.
