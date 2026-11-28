# Littlefoot

A one-screen iPhone ruler. A millimetre grid fills the screen, and a guide line gives exact readings.
Every reading is measured from the **outside edge of the phone**, not the edge of the screen. Put
the phone next to what you're measuring, line one end up with the phone's top or bottom edge, and
move the guide to the other end.

## Using it

- **Volume down** pulls a guide in from the top edge. **Volume up** pulls one in from the bottom.
  After that, down moves the line down the screen and up moves it up.
- A single press moves the line 0.5 mm, snapping to the next half millimetre. Hold a button and the
  steps grow to 1, 2 and then 5 mm.
- Push the guide back into its own edge and it goes away. The rest of that press is ignored, so you
  can let go and press again to pull a guide from the other edge.
- **Drag** anywhere to move the guide by as much as your finger moves. With no guide, dragging down
  pulls one from the top and dragging up pulls one from the bottom, with the line under your finger.
- **Double-tap** clears the guide. **Touch and hold** opens calibration.
- The side labels count from whichever edge the guide comes from. The bottom labels count from the
  phone's left edge.

## How the numbers are worked out

`DeviceGeometry.swift` holds Apple's published pixel density and body size for each iPhone from the
12 onwards (not the SE models). The screen's size in mm is its native pixels divided by the ppi.
Half of what's left of the body on each axis is the gap between the phone's edge and the screen,
assuming the screen is centred. On an iPhone 17 that's 6.04 pt per mm, and 2.41 mm at the top and
bottom.

Those figures come from spec sheets, so each edge may be off by a few tenths of a mm. To calibrate
an edge, hold something of known length against it (a bank card is 85.60 × 53.98 mm), line the guide
up with its other end, touch and hold, and tap *Adjust … edge to match*. Offsets are saved per
phone model. Models not in the table get estimates (460 ppi, 2.4 mm edges) and need calibrating.

## Volume buttons

iOS only lets camera apps read the volume buttons directly. Littlefoot uses the old workaround
instead (`VolumeButtons.swift`): it watches the audio session's output volume, and after each press
sets the volume back to 50% through a hidden `MPVolumeView`, which also keeps the volume HUD away.
Your volume is put back when you leave the app. The session is ambient and mixes with other audio,
so music keeps playing. While Littlefoot is open, the buttons don't change the volume.

## Build

Open `Littlefoot.xcodeproj` in Xcode, pick your iPhone and press Run. The project signs with team
`YC978DF8JG`.

For simulator screenshots, debug builds accept a starting guide:

```sh
xcrun simctl launch booted com.rix1.littlefoot -previewGuide top:123.4
```
