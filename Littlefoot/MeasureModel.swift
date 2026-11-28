import Observation
import UIKit

/// One step of calibration: a bank card side laid flush with `edge`.
struct CalibrationStep: Equatable {
    let edge: PhoneEdge
    let length: Double
    let cardSide: String

    static let all = [
        CalibrationStep(edge: .bottom, length: 85.60, cardSide: "lengthwise"),
        CalibrationStep(edge: .top, length: 85.60, cardSide: "lengthwise"),
        CalibrationStep(edge: .left, length: 53.98, cardSide: "crosswise"),
        CalibrationStep(edge: .right, length: 53.98, cardSide: "crosswise"),
    ]
}

/// A reading kept on the ruler as a dimmed line. Changed or removed only in settings.
struct SavedMeasurement: Codable, Identifiable, Equatable {
    var id = UUID()
    var name: String
    var reading: Double
    var date: Date
    /// The edge it was measured from.
    var edge: PhoneEdge
}

@MainActor
@Observable
final class MeasureModel {
    /// One per app, so the Touch Lock shortcut can reach the screen.
    static let shared = MeasureModel()

    let device: DeviceGeometry
    var bezel: Bezel {
        didSet { saveBezel() }
    }
    var guide: Guide?
    var saved: [SavedMeasurement] {
        didSet { save(saved, key: "savedMeasurements") }
    }
    /// While locked, touches do nothing, so things can rest on the screen. Volume buttons still work.
    private(set) var touchLocked = false
    /// Physical screen size in points.
    var screenSize: CGSize = .zero

    /// The edge measured from: the one facing down, kept while a guide is out so tilting the phone
    /// to read it doesn't move zero.
    private(set) var down: PhoneEdge = .bottom
    @ObservationIgnored private var gravityDown: PhoneEdge = .bottom

    private(set) var calibrationIndex: Int?
    @ObservationIgnored private var bezelBeforeCalibration: Bezel?

    var calibrationStep: CalibrationStep? {
        calibrationIndex.map { CalibrationStep.all[$0] }
    }

    var orientation: Orientation {
        Orientation(down: calibrationStep?.edge ?? down)
    }

    var ruler: Ruler {
        Ruler(pointsPerMM: device.pointsPerMM,
              size: orientation.logicalSize(screenSize),
              bezel: orientation.logicalBezel(bezel))
    }

    // Volume-button acceleration: quick repeats in one direction (holding the button) take bigger steps.
    @ObservationIgnored private var lastPress: (direction: VolumeButtons.Press, time: Date)?
    @ObservationIgnored private var streak = 0
    /// After the guide is pushed back into the zero edge, ignore the rest of that run of presses.
    @ObservationIgnored private var swallowStreak = false
    @ObservationIgnored private var dragStartReading: Double?
    @ObservationIgnored private var lastTickMM: Int?

    @ObservationIgnored private let selection = UISelectionFeedbackGenerator()
    @ObservationIgnored private let bump = UIImpactFeedbackGenerator(style: .rigid)
    @ObservationIgnored private let notify = UINotificationFeedbackGenerator()

    private var bezelKey: String { "bezel.\(device.modelIdentifier)" }

    init(device: DeviceGeometry = .current()) {
        self.device = device
        if let data = UserDefaults.standard.data(forKey: "bezel.\(device.modelIdentifier)"),
           let savedBezel = try? JSONDecoder().decode(Bezel.self, from: data) {
            bezel = savedBezel
        } else {
            bezel = device.defaultBezel
        }
        saved = UserDefaults.standard.data(forKey: "savedMeasurements")
            .flatMap { try? JSONDecoder().decode([SavedMeasurement].self, from: $0) } ?? []
        #if DEBUG
        // For screenshots: launch with `-previewDown left -previewGuide 40` or `-previewCalibration 2`.
        let defaults = UserDefaults.standard
        if let edge = defaults.string(forKey: "previewDown").flatMap(PhoneEdge.init(rawValue:)) {
            down = edge
            gravityDown = edge
        }
        if defaults.object(forKey: "previewGuide") != nil {
            guide = Guide(reading: defaults.double(forKey: "previewGuide"))
        }
        if let names = defaults.string(forKey: "previewSaved") {
            // `-previewSaved "Left foot:128.5,Width:55:left"`, edge defaulting to the zero edge.
            saved = names.split(separator: ",").compactMap { item in
                let parts = item.split(separator: ":")
                guard parts.count >= 2, let reading = Double(parts[1]) else { return nil }
                let edge = parts.count > 2 ? PhoneEdge(rawValue: String(parts[2])) ?? down : down
                return SavedMeasurement(name: String(parts[0]), reading: reading, date: .now, edge: edge)
            }
        }
        if defaults.bool(forKey: "previewLocked") {
            touchLocked = true
        }
        if defaults.object(forKey: "previewCalibration") != nil {
            startCalibration()
            calibrationIndex = defaults.integer(forKey: "previewCalibration")
        }
        #endif
    }

    // MARK: Orientation

    func gravityChanged(_ edge: PhoneEdge) {
        gravityDown = edge
        if guide == nil { down = edge }
    }

    /// Knocking an edge twice makes it zero, even with a guide out (which then goes away, since
    /// it was measured from the old edge).
    func edgeKnocked(_ edge: PhoneEdge) {
        guard calibrationStep == nil else { return }
        // Lying flat, this is the newest word on which edge is down.
        gravityDown = edge
        guard edge != down else {
            bump.impactOccurred(intensity: 0.5)
            return
        }
        down = edge
        guide = nil
        notify.notificationOccurred(.success)
    }

    // MARK: Volume buttons

    /// Volume up moves the guide away from the zero edge, volume down back towards it.
    func volumePressed(_ press: VolumeButtons.Press) {
        let now = Date()
        let isRepeat = lastPress.map { $0.direction == press && now.timeIntervalSince($0.time) < 0.25 } ?? false
        streak = isRepeat ? streak + 1 : 0
        lastPress = (press, now)
        if !isRepeat { swallowStreak = false }
        guard !swallowStreak else { return }

        let ruler = ruler
        let direction = press == .up ? 1 : -1
        guard var guide = self.guide ?? (direction > 0 ? Guide(reading: ruler.readingRange.lowerBound) : nil) else {
            bump.impactOccurred(intensity: 0.4)
            return
        }

        if direction < 0, guide.reading <= ruler.readingRange.lowerBound + 0.001, calibrationStep == nil {
            clearGuide()
            swallowStreak = true
            return
        }

        // Calibrating needs to land on 85.60 or 53.98, so it steps finely and speeds up less.
        let step: Double = if calibrationStep != nil {
            switch streak {
            case ..<10: 0.1
            case ..<25: 0.5
            default: 1
            }
        } else {
            switch streak {
            case ..<4: 0.5
            case ..<10: 1
            case ..<18: 2
            default: 5
            }
        }
        let next = ruler.clamp(Ruler.step(guide.reading, by: step, direction: direction))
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
    /// With no guide, the first drag makes one under the finger. Points are in screen coordinates.
    func dragChanged(start: CGPoint, location: CGPoint) {
        let ruler = ruler
        let orientation = orientation
        let startY = orientation.logicalY(start, screen: screenSize)
        let y = orientation.logicalY(location, screen: screenSize)
        guard var guide else {
            guard abs(y - startY) > 2 else { return }
            guide = Guide(reading: ruler.clamp(ruler.mm(atY: y)))
            dragStartReading = nil
            tick()
            return
        }
        // Upwards (smaller logical y) is away from zero.
        let delta = Double(startY - y) / ruler.pointsPerMM
        if dragStartReading == nil {
            dragStartReading = guide.reading - delta
        }
        guide.reading = ruler.clamp(dragStartReading! + delta)
        self.guide = guide
        tick()
    }

    func dragEnded() {
        dragStartReading = nil
        lastTickMM = nil
        // Dragged all the way back to the zero edge: put it away.
        if let guide, calibrationStep == nil, guide.reading <= ruler.readingRange.lowerBound + 0.05 {
            clearGuide()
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
        guard guide != nil, calibrationStep == nil else { return }
        guide = nil
        down = gravityDown
        bump.impactOccurred(intensity: 0.6)
    }

    // MARK: Saved measurements

    func saveMeasurement(name: String, reading: Double) {
        let trimmed = name.trimmingCharacters(in: .whitespacesAndNewlines)
        saved.append(SavedMeasurement(
            name: trimmed.isEmpty ? "Measurement \(saved.count + 1)" : trimmed,
            reading: reading,
            date: .now,
            edge: down
        ))
        bump.impactOccurred(intensity: 0.7)
    }

    // MARK: Touch lock

    func setTouchLocked(_ locked: Bool) {
        guard locked != touchLocked else { return }
        touchLocked = locked
        dragStartReading = nil
        bump.impactOccurred(intensity: locked ? 1 : 0.7)
    }

    // MARK: Calibration

    /// Walks through the four edges. Each step turns the screen so that edge is at the bottom and
    /// puts the guide where a card's far end should be; the user nudges it onto the real end.
    func startCalibration() {
        bezelBeforeCalibration = bezel
        touchLocked = false
        calibrationIndex = 0
        guide = Guide(reading: CalibrationStep.all[0].length)
    }

    /// Saves this edge from where the guide is (unless skipping) and moves to the next one.
    func finishCalibrationStep(save: Bool) {
        guard let index = calibrationIndex, let guide else { return }
        let step = CalibrationStep.all[index]
        if save {
            bezel[step.edge] += step.length - guide.reading
        }
        bump.impactOccurred(intensity: 0.7)
        let next = index + 1
        if next < CalibrationStep.all.count {
            calibrationIndex = next
            self.guide = Guide(reading: CalibrationStep.all[next].length)
        } else {
            endCalibration()
        }
    }

    func cancelCalibration() {
        if let bezelBeforeCalibration { bezel = bezelBeforeCalibration }
        endCalibration()
    }

    private func endCalibration() {
        calibrationIndex = nil
        bezelBeforeCalibration = nil
        guide = nil
        down = gravityDown
    }

    func resetBezel() {
        bezel = device.defaultBezel
    }

    private func saveBezel() {
        save(bezel, key: bezelKey)
    }

    private func save(_ value: some Encodable, key: String) {
        if let data = try? JSONEncoder().encode(value) {
            UserDefaults.standard.set(data, forKey: key)
        }
    }
}
