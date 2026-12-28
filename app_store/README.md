# App Store material

What App Store Connect asks for, one file for each field, to be pasted in as it is.

| File | Field | Limit |
|---|---|---|
| `subtitle.txt` | Subtitle | 30 characters |
| `promotional_text.txt` | Promotional Text, the one text that can change without a new version | 170 characters |
| `description.txt` | Description | 4,000 characters |
| `keywords.txt` | Keywords | 100 bytes |
| `whats_new.txt` | What's New. Not asked for with the first version; rewritten for each one after it | 4,000 characters |
| `review_notes.txt` | App Review Information, Notes | 4,000 bytes |
| `screenshots/` | Screenshots, in the order of their numbers | 10 for each size |

## The other answers

| Field | Answer |
|---|---|
| Name | Shutterdrop |
| Category | Photo & Video |
| Privacy Policy URL | `https://sidekickr.com/shutterdrop/privacy.html` |
| Support URL | `https://sidekickr.com/shutterdrop/support.html` |
| Marketing URL | `https://sidekickr.com/shutterdrop/` |
| App Privacy | Data Not Collected |
| Age rating | None or No to every question |
| Sign-in required for review | No |
| Copyright | The year and the owner's name, as at the foot of the site's pages |
| App Review contact | The owner's name, email and phone, entered there and kept out of this repository |
| Mac and Apple Vision Pro | Off: the app needs a back camera |
| Encryption | Answered in the build: `ITSAppUsesNonExemptEncryption` is NO |

The pages behind the URLs are in the site's own repository, and have to be live before the app
is submitted. The app links to the privacy policy too, from the folder menu. `PrivacyInfo.xcprivacy`, in the
app, declares the one API it uses that needs a reason: its own `UserDefaults`, for the list of
folders. Code that starts to collect anything, or to use another such API, changes that file,
the App Privacy answer and the privacy policy together.

## Screenshots

| Folder | Size | Taken on |
|---|---|---|
| `iphone_6.9` | 1320 × 2868 | iPhone 18 Pro Max simulator |
| `iphone_6.3` | 1206 × 2622 | The 6.9-inch ones, scaled |
| `ipad_13` | 2064 × 2752 | iPad Pro 13-inch simulator |

The camera's picture in them is `scene.jpg`, drawn by
`swift app_store/screenshots/scene.swift app_store/screenshots/scene.jpg 1512`. To take them
again:

1. Run the app on the simulator with `-simulatedPicture <full path of scene.jpg>`.
2. Set the status bar with `xcrun simctl status_bar booted override --time 9:41
   --batteryState discharging --batteryLevel 100 --cellularBars 4 --wifiBars 3`.
3. Add the folders in the app, take a photo, and save the screen with
   `xcrun simctl io booted screenshot`.
4. Convert the PNGs to JPEG: App Store Connect refuses an image with an alpha channel, which
   the simulator's have.
5. Scale the 6.9-inch ones to 1206 × 2622 for the 6.3-inch set.
