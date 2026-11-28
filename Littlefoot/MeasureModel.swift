import Observation
import UIKit

@MainActor
@Observable
final class MeasureModel {
    let device: DeviceGeometry
    var bezel: Bezel {
        didSet { saveBezel() }
    }
    var guide: Guide?
    var screenSize: CGSize = .zero

    var ruler: Ruler {
        Ruler(pointsPerMM: device.pointsPerMM, screenSize: screenSize, bezel: bezel)
    }

    // Volume-button acceleration: quick repeats in one direction (holding the button) take bigger steps.
    @ObservationIgnored private var lastPress: (direction: VolumeButtons.Press, time: Date)?
    @ObservationIgnored private var streak = 0
    /// After a guide is pushed off its edge, ignore the rest of that run of presses so holding the
    /// button doesn't go on to pull a new guide from the other edge.
    @ObservationIgnored private var swallowStreak = false
    @ObservationIgnored private var dragStartReading: Double?
    @ObservationIgnored private var lastTickMM: Int?

    @ObservationIgnored private let selection = UISelectionFeedbackGenerator()
    @ObservationIgnored private let bump = UIImpactFeedbackGenerator(style: .rigid)

    private var bezelKey: String { "bezel.\(device.modelIdentifier)" }

    init(device: DeviceGeometry = .current()) {
        self.device = device
        if let data = UserDefaults.standard.data(forKey: "bezel.\(device.modelIdentifier)"),
           let saved = try? JSONDecoder().decode(Bezel.self, from: data) {
            bezel = saved
        } else {
            bezel = device.defaultBezel
        }
        #if DEBUG
        // For screenshots: launch with `-previewGuide top:120` or `-previewGuide bottom:85.6`.
        if let spec = UserDefaults.standard.string(forKey: "previewGuide")?.split(separator: ":"),
           spec.count == 2, let origin = PhoneEdge(rawValue: String(spec[0])), let reading = Double(spec[1]) {
            guide = Guide(origin: origin, reading: reading)
        }
        #endif
    }

    // MARK: Volume buttons

    func volumePressed(_ press: VolumeButtons.Press) {
        let now = Date()
        let isRepeat = lastPress.map { $0.direction == press && now.timeIntervalSince($0.time) < 0.25 } ?? false
        streak = isRepeat ? streak + 1 : 0
        lastPress = (press, now)
        if !isRepeat { swallowStreak = false }
        guard !swallowStreak else { return }

        let ruler = ruler
        // Volume down pulls a guide from the top, volume up from the bottom.
        var guide = self.guide ?? Guide(
            origin: press == .down ? .top : .bottom,
            reading: ruler.readingRange(from: press == .down ? .top : .bottom).lowerBound
        )
        // Down moves the line down the screen: away from the top edge, towards the bottom one.
        let direction = (press == .down) == (guide.origin == .top) ? 1 : -1
        let range = ruler.readingRange(from: guide.origin)

        if direction < 0 && guide.reading <= range.lowerBound + 0.001 {
            self.guide = nil
            swallowStreak = true
            bump.impactOccurred(intensity: 0.6)
            return
        }

        let step: Double = switch streak {
        case ..<4: 0.5
        case ..<10: 1
        case ..<18: 2
        default: 5
        }
        let next = ruler.clamp(Ruler.step(guide.reading, by: step, direction: direction), from: guide.origin)
        if next == guide.reading {
            bump.impactOccurred(intensity: 0.4)
        } else {
            selection.selectionChanged()
        }
        guide.reading = next
        self.guide = guide
    }

    // MARK: Dragging

    /// Dragging moves the guide by as much as the finger moves, from wherever the finger is.
    /// With no guide, the first drag makes one: dragging down pulls it from the top, up from the
    /// bottom, and the line starts under the finger.
    func dragChanged(start: CGPoint, location: CGPoint) {
        let ruler = ruler
        let dy = location.y - start.y
        if guide == nil {
            guard abs(dy) > 2 else { return }
            let origin: PhoneEdge = dy > 0 ? .top : .bottom
            guide = Guide(origin: origin, reading: ruler.clamp(ruler.mm(atY: location.y, from: origin), from: origin))
            dragStartReading = nil
            tick()
            return
        }
        guard var guide else { return }
        if dragStartReading == nil {
            dragStartReading = guide.reading - Double(guide.origin == .top ? dy : -dy) / ruler.pointsPerMM
        }
        let delta = Double(guide.origin == .top ? dy : -dy) / ruler.pointsPerMM
        guide.reading = ruler.clamp(dragStartReading! + delta, from: guide.origin)
        self.guide = guide
        tick()
    }

    func dragEnded() {
        dragStartReading = nil
        lastTickMM = nil
        // Dragged all the way back to its edge: put it away.
        if let guide, guide.reading <= ruler.readingRange(from: guide.origin).lowerBound + 0.05 {
            self.guide = nil
        }
    }

    /// A haptic tick for every whole millimetre the line crosses.
    private func tick() {
        guard let guide else { return }
        let mm = Int(guide.reading.rounded(.down))
        if let lastTickMM, lastTickMM != mm { selection.selectionChanged() }
        lastTickMM = mm
    }

    func clearGuide() {
        guard guide != nil else { return }
        guide = nil
        bump.impactOccurred(intensity: 0.6)
    }

    // MARK: Calibration

    /// Treats the current guide as showing `knownLength`, and moves its edge's bezel to match.
    /// The line stays where it is on screen.
    func calibrate(knownLength: Double) {
        guard var guide else { return }
        bezel[guide.origin] += knownLength - guide.reading
        guide.reading = knownLength
        self.guide = guide
    }

    func resetBezel() {
        if let guide {
            // Keep the line where it is on screen.
            let y = ruler.y(forMM: guide.reading, from: guide.origin)
            bezel = device.defaultBezel
            self.guide?.reading = ruler.mm(atY: y, from: guide.origin)
        } else {
            bezel = device.defaultBezel
        }
    }

    private func saveBezel() {
        if let data = try? JSONEncoder().encode(bezel) {
            UserDefaults.standard.set(data, forKey: bezelKey)
        }
    }
}
