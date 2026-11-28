import AVFoundation
import MediaPlayer
import SwiftUI

/// Turns the hardware volume buttons into up/down presses.
///
/// iOS has no API for this outside camera apps, so it uses the long-standing workaround: watch the
/// audio session's output volume, and after each change put the volume back in the middle so both
/// buttons keep working. A hidden `MPVolumeView` in the window keeps the system volume HUD away
/// and provides the slider used to set the volume. The volume the user had is put back when the
/// app leaves the foreground.
@MainActor
final class VolumeButtons {
    enum Press { case up, down }

    var onPress: ((Press) -> Void)?

    private let session = AVAudioSession.sharedInstance()
    private var observation: NSKeyValueObservation?
    private weak var slider: UISlider?
    private var isRunning = false
    private var originalVolume: Float?
    /// Set when a press is taken, until the volume is back at neutral. One press arrives as
    /// several volume changes (0.5 → 0.45 → 0.4), and only the first counts.
    private var pressSettling: Date?
    /// If the reset to neutral never shows up, stop waiting for it after this long.
    private let settleTimeout: TimeInterval = 0.4
    private let neutral: Float = 0.5
    private let clock = Date()

    func attach(_ slider: UISlider) {
        log("found the volume slider")
        self.slider = slider
        if isRunning { recenter() }
    }

    func start() {
        guard !isRunning else { return }
        do {
            // Ambient + mix: doesn't interrupt music or podcasts, and plays no sound itself.
            try session.setCategory(.ambient, options: [.mixWithOthers])
            try session.setActive(true)
        } catch {
            print("VolumeButtons: audio session failed: \(error)")
        }
        isRunning = true
        originalVolume = session.outputVolume
        observation = session.observe(\.outputVolume, options: [.old, .new]) { [weak self] _, change in
            guard let old = change.oldValue, let new = change.newValue else { return }
            Task { @MainActor in self?.volumeChanged(from: old, to: new) }
        }
        // The slider can take a moment to start driving the volume after the view appears.
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.3) { [weak self] in self?.recenter() }
    }

    func stop() {
        guard isRunning else { return }
        isRunning = false
        observation = nil
        pressSettling = nil
        if let originalVolume { slider?.value = originalVolume }
        originalVolume = nil
    }

    private func volumeChanged(from old: Float, to new: Float) {
        guard isRunning else { return }
        let now = Date()
        if let since = pressSettling, now.timeIntervalSince(since) < settleTimeout {
            if abs(new - neutral) < 0.01 {
                pressSettling = nil
                log("reset landed")
            } else {
                // The rest of the same press, still animating away from neutral.
                log("same press \(old) → \(new)")
                recenter()
            }
            return
        }
        guard new != old else { return }
        let press: Press = new > old ? .up : .down
        log("\(press) \(old) → \(new)")
        onPress?(press)
        pressSettling = now
        recenter()
    }

    private func recenter() {
        guard abs(session.outputVolume - neutral) > 0.01 else { return }
        guard let slider else {
            log("no volume slider yet, can't reset")
            return
        }
        // The change this causes must not count as a press either.
        if pressSettling == nil { pressSettling = Date() }
        slider.value = neutral
    }

    private func log(_ message: String) {
        print(String(format: "[volume] %7.3f ", Date().timeIntervalSince(clock)) + message)
    }
}

/// A practically invisible system volume view. Being in the window hides the volume HUD.
struct VolumeButtonHost: UIViewRepresentable {
    let buttons: VolumeButtons

    func makeUIView(context: Context) -> HiddenVolumeView {
        let view = HiddenVolumeView(frame: CGRect(x: 0, y: 0, width: 100, height: 30))
        view.alpha = 0.01
        view.isUserInteractionEnabled = false
        view.onSlider = { [buttons] slider in buttons.attach(slider) }
        return view
    }

    func updateUIView(_ uiView: HiddenVolumeView, context: Context) {}
}

/// MPVolumeView builds its slider lazily, somewhere inside its own subviews, so look for it
/// whenever it lays out until it turns up.
final class HiddenVolumeView: MPVolumeView {
    var onSlider: ((UISlider) -> Void)?
    private weak var slider: UISlider?

    override func didMoveToWindow() {
        super.didMoveToWindow()
        setNeedsLayout()
    }

    override func layoutSubviews() {
        super.layoutSubviews()
        guard slider == nil, let found = Self.findSlider(in: self) else { return }
        slider = found
        onSlider?(found)
    }

    private static func findSlider(in view: UIView) -> UISlider? {
        for subview in view.subviews {
            if let slider = subview as? UISlider ?? findSlider(in: subview) { return slider }
        }
        return nil
    }
}
