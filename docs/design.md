# Shutterdrop: design

**Status:** built, and tried on an iPhone 16 Pro and an 11-inch iPad Pro (M5). Lines marked
*to check* are expectations, to be replaced by what a device shows.

## What it does

One screen: a camera preview, a shutter, a torch button and the name of the folder photos go
to. Each photo is saved to that folder as a 12-megapixel JPEG, with the distance it was taken
from where the device can measure it. The photos feed image tools on a Mac, which decides
several things below.

## The screen

- **Folder name.** Tapping it lists the remembered folders, to switch between them or add
  one. Two folders with the same name are told apart by their parent's. The menu ends with
  the privacy policy, which the App Store wants linked in the app.
- **Status line.** The last save, or what went wrong, with a button when there is something
  to do about it. What has just gone wrong is told until the next thing is tried; photos
  still waiting for their folder are told of for as long as they wait.
- **Shutter.** The on-screen button, either volume button, or Camera Control on an iPhone
  that has it, through `onCameraCaptureEvent`. The hardware buttons go back to the system
  whenever the camera can't be used or the folder picker is open, so they never go dead. In
  the short wait between two photos the app keeps them and ignores the press, which would
  otherwise change the volume. The on-screen button is dimmed whenever a press would do
  nothing, that wait included.
- **Distance.** How far away the middle of the picture is, in inches, beside the shutter. A
  dash when it can't be measured, or when no reading has come for a second, and nothing at all
  on a device without a LiDAR scanner.
- **No camera access** has its own screen, with the way to Settings.

On the iPhone the interface stays portrait. On the iPad it turns with the device, with the
controls below the preview in a tall window and beside it in a wide one. The layout follows
the window's shape rather than the kind of device. The preview shows exactly what the photo
will hold, with black bars where the shapes differ.

## The camera

- **The 1x wide camera**, with the `.photo` preset. Where there is a LiDAR scanner it is
  opened as the LiDAR camera, which is the same lens with depth beside it.
- **12 megapixels**, 4032×3024, whatever larger size is offered: enough for the tools that
  read the photos. A camera that has less, as in some older iPads, gives its largest. It is set on the output before the session starts and again on each
  capture's settings, where the default is the smallest. The LiDAR camera of the iPhone
  offers 24 and 48 megapixels as well, and that of the iPad only this.
- **Quality before speed**, on the output and on each capture.
- **Starting, stopping and taking photos** happen on one serial queue. An interruption is
  shown with its reason and disables the shutter. The camera runs only while the app is on
  screen; a photo being taken when the app leaves is given time to finish. "Running" is taken
  from the session's own notification, because a session coming back from an interruption
  ends the interruption before it is running.
- **The preview is given to the session before it first starts.** Afterwards it would make
  the session set itself up a second time.
- **A photo that never arrives** is given up on after 30 seconds, so the shutter can't stay
  dead.
- **Beside another app on the iPad**, the camera keeps running where the system says it can.

### The distance

The LiDAR camera streams depth whose middle is the picture's middle. Each depth map gives one
reading, the median of a small square there, in metres.

- **A photo gets what the depth map nearest its own timestamp said**, of those no more than
  0.35 s before it or 0.1 s after, when the camera may already have been lowered.
  Both devices take the photo about 0.15 s after the shutter press. On the iPhone the nearest
  map is from the press itself, as if depth paused for the photo; on the iPad it is from one
  frame before the photo. The photo arrives up to a second later, so the latest map by then
  could be of something else.
- **No reading, no distance.** The photo is taken and saved all the same, without one in its
  name or metadata. The stream's own filter is off, because it fills holes by interpolating,
  and a square that is mostly holes gives no reading. A photo taken at such a moment has no
  distance, even when one was measured just before.
- **In the file** it is Exif's `SubjectDistance`, in metres as the standard has it. In the
  name it is in inches, to a tenth.
- **Accuracy** is the scanner's own, and the app corrects nothing. A reading of 6.3 inches
  agreed with the size of a playing card in the same photo, which gives 6.0 to 6.3.
- **In dim light** the iPhone still measures: with the lights off, a monitor on and some light
  from outside the room, all four photos taken had a distance, at 1/30 s. The log has the time
  between each photo and its map.

### Which way is up

- **The photo** follows gravity, through the rotation coordinator's horizon-level capture
  angle, however the device is held. *To check:* shooting straight down, where gravity can't
  say which way is up.
- **The preview** follows the interface: its angle is worked out from the interface's
  orientation. The coordinator's own preview angle is not used, because it was measured to
  ignore a locked interface, which turns the picture on screen. The angles assume a sensor
  mounted as in the iPhones and iPads so far, whose picture is level with the device on its
  side. iOS 27 has a method that asks the camera (`videoRotationAngleRelative`), to use once
  the app no longer supports iOS 26.

### The JPEG

The photo is captured uncompressed, turned, converted to sRGB and encoded once, at quality
0.95. The capture metadata is kept, with the orientation tag set to 1. The time of the shutter
press is in it to the millisecond (`DateTimeOriginal`, `SubSecTimeOriginal`), the same as in
the name. The camera's own time is not used: on an iPhone 16 Pro it was when the photo was
ready, about a second later.

- **The pixels are turned** because a photo output only records its angle in the orientation
  tag. OpenCV applies that tag and Pillow ignores it, so one file would be read two ways up.
  They are turned by the photo's own tag, which stays true if the output has turned the
  pixels itself.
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
  line counts them and offers to try again. They are also tried again with the next photo
  for that folder and whenever the app comes back to the screen, always to the folder they
  were shot for, whichever is chosen now.
- **A folder something else is using** is waited for, for 20 seconds. After one, the status
  line says it is still saving; after 20 the photos taken so far are left waiting like any
  others. Folders are served one at a time, so a photo for another folder waits as long.
- **No room for even the first file:** the photo is held in memory, the shutter is off, and
  the status line says to keep the app open and try again. This is the one case where
  quitting the app loses a photo.
- **With no folder chosen**, photos stay in Documents.
- **Folders are remembered as bookmarks**, which follow a folder that is renamed or moved. A
  stale one is renewed. One that no longer resolves, whose access was revoked in Settings, or
  that is in the Files trash, asks to be picked again; the folder picked takes over its
  waiting photos, and leaves alone which folder is chosen.
- **`Unsaved` can't be picked as a folder**, nor anything in it. A photo waiting there would
  pass for its own copy and be removed.
- **Forgetting a folder** takes it off the menu and touches nothing in it. Photos still
  waiting for it move to Documents, and any left behind are found when
  the app next comes to the screen.
- **Names** are the local time of the shutter press and the distance,
  `yyyyMMdd_HHmmss_SSS_11.2in.jpg`, or the time alone when there is no distance. An existing
  file is never overwritten: the new one gets a suffix, `_2` and up.
- **"Saved" means in the folder.** Uploading to iCloud is the system's, and may come later.

## The code

One Xcode project, no packages. Swift 6 language mode, iOS 26.0, iPhone and iPad, bundle ID
`com.sidekickr.Shutterdrop`.

| Folder | Type | Its job |
|---|---|---|
| `App` | `ShutterdropApp` | The app, and a plain window in its place under a test run |
| | `BackgroundTime` | Time to finish a photo when the app leaves the screen |
| | `Logger+Shutterdrop` | The app's log channels |
| | `PrivacyInfo.xcprivacy` | What the app tells the App Store: it collects nothing, and why it uses `UserDefaults` |
| `Camera` | `PhotoCamera` | What the screen needs of a camera, so tests and the simulator can stand in |
| | `CameraSession` | The device's: setup, start and stop, interruptions, torch, capture |
| | `CameraEvent`, `CameraSessionError`, `CameraAccess` | What happens to it, why it fails, and the user's permission |
| | `CameraPreview`, `CameraPreviewView` | The preview layer, and both angles |
| | `PhotoCapture` | One shot, from request to JPEG |
| | `Photo` | What a shot gives: the JPEG, its time and distance, and its name |
| | `ShotTime` | When it was taken, in the name and in the metadata |
| | `DistanceMeter` | The depth stream: a reading from each map |
| | `Distance`, `DistanceReadings` | One reading, and which of the latest belongs to a photo |
| | `UprightJPEG` | Turning, colour and encoding |
| | `SimulatedCamera` | A test card, or a picture given at launch, in place of a camera, on the simulator only |
| `Saving` | `SaveFolder` | One remembered folder: its bookmark and its names |
| | `FolderStore` | The remembered folders, and which is chosen |
| | `KeptPhotos` | The app's own folder: writing there, and what is waiting |
| | `PhotoSaver` | Copying what is waiting to its folder |
| | `Delivery`, `SaveProblem` | What came of that |
| `Screen` | `CameraScreen` | The screen and its two layouts |
| | `CameraScreenState` | What the screen shows, and the path from shutter to folder |
| | `ScreenNotice`, `NoticeLine` | What the status line says, and the line |
| | `ShutterButton`, `DistanceReadout`, `FolderMenu`, `CameraMessage` | Its other pieces |
| | `CameraDeniedScreen` | No camera access |

**Tests** cover names and collisions, folders remembered and renewed, a failed copy keeping
its photo, a retry going to the right folder, the pixels of a JPEG turned at all four
angles, the distance read from a depth map and matched to a photo, and the screen's path
from shutter to folder with a camera the test controls. `scripts/baseline.sh` runs them and
writes a summary that is committed, in place of CI.

## What only a device can show

- **The camera**, on an iPhone and an iPad: photo sizes, which way is up in every grip and
  straight down, the hardware buttons, and the iPad's rotation and windows.
- **Folders**: an iCloud Drive folder reaching the Mac, access revoked in Settings, and no
  network.

## Left out

Zoom, other lenses, tap to focus, flash, launching from the Lock Screen, and HEIC or RAW.
