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
    /// The value we last set ourselves, so the change it causes isn't taken for a press.
    private var pendingTarget: Float?
    private let neutral: Float = 0.5

    func attach(_ slider: UISlider) {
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
        pendingTarget = nil
        if let originalVolume { slider?.value = originalVolume }
        originalVolume = nil
    }

    private func volumeChanged(from old: Float, to new: Float) {
        guard isRunning else { return }
        if let target = pendingTarget, abs(new - target) < 0.01 {
            pendingTarget = nil
            return
        }
        if new > old {
            onPress?(.up)
        } else if new < old {
            onPress?(.down)
        }
        recenter()
    }

    private func recenter() {
        guard let slider, abs(session.outputVolume - neutral) > 0.01 else { return }
        pendingTarget = neutral
        slider.value = neutral
    }
}

/// A practically invisible system volume view. Being in the window hides the volume HUD.
struct VolumeButtonHost: UIViewRepresentable {
    let buttons: VolumeButtons

    func makeUIView(context: Context) -> MPVolumeView {
        let view = MPVolumeView(frame: CGRect(x: 0, y: 0, width: 1, height: 1))
        view.alpha = 0.01
        view.isUserInteractionEnabled = false
        DispatchQueue.main.async {
            if let slider = view.subviews.compactMap({ $0 as? UISlider }).first {
                buttons.attach(slider)
            }
        }
        return view
    }

    func updateUIView(_ uiView: MPVolumeView, context: Context) {}
}
