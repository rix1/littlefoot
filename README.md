# <img src="docs/icon.png" width="44" align="center" alt=""> Littlefoot

A one-screen iPhone ruler. A millimetre grid fills the screen, and a guide line gives exact readings.
Every reading is measured from the **outside edge of the phone**, not the edge of the screen. Put
the phone next to what you're measuring, line one end up with the phone's lowest edge, and move the
guide to the other end.

<p align="center">
  <img src="docs/measure.png" width="300" alt="A guide reading 86.0 mm, with a saved Left foot line above it">
  &nbsp;&nbsp;
  <img src="docs/settings.png" width="300" alt="Settings: saved measurements, calibration and the phone edge offsets">
</p>

The onboarding, which plays on first launch:

https://github.com/user-attachments/assets/79232c23-bfe1-4f30-aaf7-9e33f4f314f0

## Using it

The first launch plays a short walkthrough (draw a foot, raise the line to the toe, save it, open
settings). Settings → *Show onboarding* plays it again.

- **Zero is the edge facing down.** It's marked in yellow, and the screen turns so labels and the
  reading are always upright, including upside down and sideways. Lying flat, the phone keeps the
  last edge, so tip it towards the edge you want before you put it down. While a guide is out,
  zero stays put, so you can pick the phone up to read it. Clear the guide to let zero follow
  gravity again.
- **Volume up** pulls a guide out from the zero edge and moves it away. **Volume down** brings it
  back. A press moves 0.5 mm, snapping to the next half millimetre, and holding the button speeds
  up to 1, 2 and then 5 mm steps. Push the guide back into the zero edge and it goes away.
- **Drag** anywhere to move the guide by as much as your finger moves. With no guide, a drag
  makes one under your finger.
- **Double-tap** clears the guide. **Touch and hold** opens settings.
- **Save** (the bookmark beside the reading) names the measurement and keeps it on the ruler as a
  dimmed dashed line where it was measured, from the edge it was measured from, so it stays put
  when zero moves. Saved lines can only be renamed or deleted in settings.
- **Find shoes** (in settings) is what this is all for: pick a measured foot, the season and a few
  brands (Vivobarefoot and other barefoot and Nordic brands), and it works out the size and opens a
  shopping search for it, or copies a prompt for an AI agent to find pairs that fit and are in stock
  now. A second-hand switch searches Finn.no and Tise instead. The size is the foot plus 12 mm of
  growing room as inner length. A shoe's EU size counts the length of its last, which runs about
  10 mm longer than the insole, so EU ≈ (insole + 10 mm) in cm × 1.5, rounded up. Tap a saved
  measurement in settings to see how the sizes around it fit.
- **Lock** (top corner): tap it before putting things on the screen. Touches then do nothing, but
  the volume buttons still work. Slide the lock down its track to unlock. The Action button can
  toggle it too: Settings → Action Button → Shortcut → Littlefoot → Touch Lock.

## How the numbers are worked out

`DeviceGeometry.swift` holds Apple's published pixel density and body size for each iPhone from the
12 onwards (not the SE models). The screen's size in mm is its native pixels divided by the ppi.
Half of what's left of the body on each axis is the gap between the phone's edge and the screen,
assuming the screen is centred. On an iPhone 17 that's 6.04 pt per mm, and 2.41 mm at the top and
bottom.

Those figures come from spec sheets, so each edge may be off by a few tenths of a mm. **Calibrate**
(touch and hold → *Calibrate with a bank card*) walks through the four edges. For each one, push
that edge of the phone against a book, lay a bank card on the screen with its end against the book
too, and move the line to the card's far end. Top and bottom use the card's length (85.60 mm), the
sides its width (53.98 mm). The edges can also be adjusted by hand in settings. Offsets are saved
per phone model. Models not in the table get estimates (460 ppi, 2.4 mm edges) and need
calibrating.

## Orientation

`GravityWatcher.swift` reads gravity from Core Motion, which needs no permission and isn't
affected by rotation lock. The edge pointing down has to stay down for about a third of a second
before zero moves to it. Everything is drawn in one "logical" frame, with zero at the bottom and
readings growing upwards, then rotated onto the screen (`Orientation` in `Ruler.swift`).

## Volume buttons

iOS only lets camera apps read the volume buttons directly. Littlefoot uses the old workaround
instead (`VolumeButtons.swift`): it watches the audio session's output volume, and after each press
sets the volume back to 50% through a hidden `MPVolumeView`, which also keeps the volume HUD away.
One press arrives as several volume changes, so only the first change until the volume is back at
50% counts.
Your volume is put back when you leave the app. The session is ambient and mixes with other audio,
so music keeps playing. While Littlefoot is open, the buttons don't change the volume.

## Build

Open `Littlefoot.xcodeproj` in Xcode, pick your iPhone and press Run. The project signs with team
`YC978DF8JG`.

For simulator screenshots, debug builds accept a starting guide:

```sh
xcrun simctl launch booted com.rix1.littlefoot -previewDown left -previewGuide 40
xcrun simctl launch booted com.rix1.littlefoot -previewCalibration 2
xcrun simctl launch booted com.rix1.littlefoot -previewSaved "Left foot:128.5,Right foot:131"
```

The screenshots above come from a phone, framed with `scripts/frame.sh`. The onboarding video is a
simulator recording framed with `scripts/frame-video.sh` (kept in `docs/onboarding.mp4`). GitHub only
plays videos uploaded to it, so the README links the uploaded copy.

```sh
xcrun devicectl device capture screenshot --device <udid> --destination shot.png
scripts/frame.sh shot.png docs/measure.png

xcrun simctl io booted recordVideo --codec h264 recording.mov   # Ctrl-C to stop
scripts/frame-video.sh recording.mov docs/onboarding.mp4 4.6    # skip the first 4.6 s
```

## License

MIT
