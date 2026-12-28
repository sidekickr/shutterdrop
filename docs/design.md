# Shutterdrop: design

**Status:** proposed. Nothing is built yet. Lines marked *to check* are expectations, to be
replaced by what a device shows.

## What it does

One screen: a camera preview, a shutter, a torch button and the name of the folder photos go
to. Each photo is saved to that folder as a full-resolution JPEG. The photos feed image
tools on a Mac, which decides several things below.

## The screen

- **Folder name.** Tapping it lists the remembered folders, to switch between them or add
  one. Two folders with the same name are told apart by their parent's.
- **Status line.** The last save, or what went wrong and what to do about it.
- **Shutter.** The on-screen button, either volume button, or Camera Control on an iPhone
  that has it, through `onCameraCaptureEvent`. The hardware buttons are released whenever
  the app can't take a photo, so they never go dead.
- **No camera access** has its own screen, with the way to Settings.

On the iPhone the interface stays portrait. On the iPad it turns with the device, with the
controls below the preview in a tall window and beside it in a wide one. The layout follows
the window's shape rather than the kind of device. The preview shows exactly what the photo
will hold, with black bars where the shapes differ.

## The camera

- **The 1x wide camera**, with the `.photo` preset.
- **The largest photo size the format offers**, set on the output before the session starts
  and again on each capture's settings, where the default is the smallest. *To check:* 48 MP
  on an iPhone 16 Pro, 12 MP on an iPad Pro.
- **Starting and stopping** happen on one serial queue. An interruption is shown with its
  reason and disables the shutter.
- **Beside another app on the iPad**, the camera keeps running where the system says it can.

### Which way is up

- **The photo** follows gravity, through the rotation coordinator's horizon-level capture
  angle, however the device is held. *To check:* shooting straight down, where gravity can't
  say which way is up.
- **The preview** follows the interface: its angle is worked out from the interface's
  orientation. The coordinator's own preview angle is not used, because it was measured to
  ignore a locked interface, which turns the picture on screen.

### The JPEG

The photo is captured uncompressed, turned, converted to sRGB and encoded once, at quality
0.95. The capture metadata is kept, with the orientation tag set to 1.

- **The pixels are turned** because a photo output only records its angle in the orientation
  tag. OpenCV applies that tag and Pillow ignores it, so one file would be read two ways up.
- **sRGB** because the default is wide colour and the tools that read these files ignore
  colour profiles, which would shift the colours.
- **JPEG** because those tools don't read HEIC.
- **The cost:** captures can't overlap, so there is a short wait between shots.
- **No location.** The app never asks for it, so none is written.

## Saving

1. The JPEG is written to the app's own Documents folder, which Files shows.
2. It is copied to the chosen folder through `NSFileCoordinator`, inside a balanced
   start and stop of security-scoped access.
3. Only once the copy is in place is the first file removed.

A photo is therefore always on disk somewhere the user can reach.

- **A failed copy** leaves the photo in `Unsaved/<folder>` in the app's Documents. The status
  line counts them and offers Retry. They are also retried at launch, always to the folder
  they were shot for, whichever is chosen now.
- **With no folder chosen**, photos stay in Documents.
- **Folders are remembered as bookmarks.** A stale one is renewed. One that no longer
  resolves, or whose access was revoked in Settings, asks to be picked again.
- **Names** are the local time of the shutter press, `yyyyMMdd_HHmmss_SSS.jpg`. An existing
  file is never overwritten: the new one gets a suffix.
- **"Saved" means in the folder.** Uploading to iCloud is the system's, and may come later.

## The code

One Xcode project, no packages. Swift 6 language mode, iOS 26.0, iPhone and iPad, bundle ID
`com.sidekickr.Shutterdrop`.

| Folder | Type | Its job |
|---|---|---|
| `App` | `ShutterdropApp` | The app, and a plain window in its place under a test run |
| | `Logger+Shutterdrop` | The app's log channels |
| `Camera` | `CameraSession` | The capture session: setup, start and stop, interruptions, torch, capture |
| | `CameraSessionError` | Why the camera could not be set up |
| | `CameraPreview` | The preview layer in SwiftUI, and both angles |
| | `PhotoCapture` | One shot, from request to pixels |
| | `UprightJPEG` | Turning, colour and encoding |
| `Saving` | `PhotoName` | A file's name from its time |
| | `SaveFolder` | One remembered folder: its bookmark and its label |
| | `FolderStore` | The remembered folders, and which is chosen |
| | `PhotoSaver` | Writing, copying, and retrying what failed |
| `Screen` | `CameraScreen` | The screen and its two layouts |
| | `CameraScreenState` | What the screen shows |
| | `ShutterButton`, `FolderMenu`, `SaveStatus` | Its pieces |
| | `CameraDeniedScreen` | No camera access |

**Tests** cover names and collisions, folders remembered and renewed, a failed copy keeping
its photo, a retry going to the right folder, and the pixels of a JPEG turned at all four
angles. `scripts/baseline.sh` runs them and writes a summary that is committed, in place of
CI.

## Order of work

1. **The camera, saving to Documents**, on both devices. By hand: photo sizes, which way is
   up in every grip and straight down, the hardware buttons, and the iPad's rotation and
   windows.
2. **Folders**: picking, switching, failed copies and retry. By hand: an iCloud Drive folder
   reaching the Mac, access revoked in Settings, and no network.

## Left out

Zoom, other lenses, tap to focus, flash, launching from the Lock Screen, and HEIC or RAW.
