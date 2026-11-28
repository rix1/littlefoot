import CoreMotion
import Foundation

/// Watches which edge of the phone faces the ground, and spots a double knock on an edge.
///
/// Facing down: lying flat, nothing does, so the last edge is kept. Tip the phone towards the
/// edge you want before putting it down.
///
/// Knocks: held with an edge down and knocked twice on a table, gravity says which edge it is.
/// Lying flat, knocks don't count: a finger tap goes into the table, and at 100 samples a second
/// its sideways direction is lost in the noise (tested on an iPhone 17).
@MainActor
final class MotionWatcher {
    /// The edge facing down changed (after settling for a moment).
    var onEdgeDown: ((PhoneEdge) -> Void)?
    var onKnock: ((PhoneEdge) -> Void)?

    private let motion = CMMotionManager()
    private var edgeDown: PhoneEdge?
    private var candidate: (edge: PhoneEdge, since: TimeInterval)?

    /// Jolt sizes (g) of the last few samples, to tell a knock out of stillness from shaking.
    private var recent: [Double] = []
    private var spike: Spike?
    private var firstKnock: Spike?
    private var secondKnock: Spike?
    private var quietUntil: TimeInterval = 0
    /// A knock rings on for a while after the spike; don't start a new one in that tail.
    private var ringingUntil: TimeInterval = 0
    private var clock: TimeInterval?

    private struct Spike {
        let start: TimeInterval
        /// Average jolt just before it: low for a knock out of stillness.
        let before: Double
        var peak: Double
        /// The edge held down when it started.
        let edge: PhoneEdge
    }

    // Tuning. Samples come at 100 Hz.
    // In a test, knocks peaked at 0.4–1 g, with some second knocks nearer 0.3 g.
    private let firstThreshold = 0.35   // g
    private let secondThreshold = 0.25  // g, softer: the first knock already showed intent
    private let stillness = 0.2         // g, average before the first knock
    private let spikeLength = 0.07      // s, a knock's own samples
    private let ringing = 0.06          // s, after the spike, where nothing new starts
    private let knockGap = 0.1...0.8    // s, between the starts of the two knocks
    private let settle = 0.3          // s, of no more knocks after the second

    func start() {
        guard motion.isDeviceMotionAvailable, !motion.isDeviceMotionActive else { return }
        motion.deviceMotionUpdateInterval = 1.0 / 100
        motion.startDeviceMotionUpdates(to: .main) { [weak self] data, _ in
            guard let data else { return }
            MainActor.assumeIsolated { self?.sample(data) }
        }
    }

    func stop() {
        motion.stopDeviceMotionUpdates()
        recent = []
        candidate = nil
        spike = nil
        firstKnock = nil
        secondKnock = nil
    }

    private func sample(_ data: CMDeviceMotion) {
        let t = data.timestamp
        if clock == nil { clock = t }
        let g = data.gravity
        let a = data.userAcceleration
        trackEdgeDown(Self.edgeFacingDown(x: g.x, y: g.y, steepness: 0.26), at: t)
        // For naming a knocked edge, the phone has to be held clearly on that edge.
        let gravityEdge = Self.edgeFacingDown(x: g.x, y: g.y, steepness: 0.5)

        let jolt = (a.x * a.x + a.y * a.y + a.z * a.z).squareRoot()
        let before = recent.isEmpty ? 0 : recent.reduce(0, +) / Double(recent.count)
        recent.append(jolt)
        if recent.count > 8 { recent.removeFirst() }

        if var current = spike {
            current.peak = max(current.peak, jolt)
            if t - current.start > spikeLength {
                spike = nil
                ringingUntil = t + ringing
                knock(current, at: t)
            } else {
                spike = current
            }
        } else if t > quietUntil, t > ringingUntil, let gravityEdge {
            // The first knock has to come out of stillness (not shaking or handling); the second
            // can land while the phone still rings from the first, on the same edge.
            if let first = firstKnock {
                if jolt > secondThreshold, gravityEdge == first.edge {
                    spike = Spike(start: t, before: before, peak: jolt, edge: gravityEdge)
                }
            } else if jolt > firstThreshold, before < stillness {
                spike = Spike(start: t, before: before, peak: jolt, edge: gravityEdge)
            }
        }

        if let second = secondKnock, t - second.start > settle {
            secondKnock = nil
            if let first = firstKnock {
                firstKnock = nil
                log("double knock → \(first.edge)", at: t)
                quietUntil = t + 0.8
                onKnock?(first.edge)
            }
        }
        // A lone knock that never got a partner.
        if let first = firstKnock, secondKnock == nil, t - first.start > knockGap.upperBound {
            firstKnock = nil
        }
    }

    private func knock(_ spike: Spike, at t: TimeInterval) {
        let gap = firstKnock.map { spike.start - $0.start }
        log(String(format: "knock %.2f g (before %.2f) on %@%@",
                   spike.peak, spike.before, "\(spike.edge)",
                   gap.map { String(format: ", %.2f s after the last", $0) } ?? ""), at: t)
        if secondKnock != nil {
            log("third knock, starting over", at: t)
            firstKnock = nil
            secondKnock = nil
            return
        }
        if let first = firstKnock, knockGap.contains(spike.start - first.start) {
            secondKnock = spike
        } else {
            firstKnock = spike
        }
    }

    /// Waits for an edge to stay down a moment, so picking the phone up doesn't flip the screen.
    private func trackEdgeDown(_ edge: PhoneEdge?, at t: TimeInterval) {
        guard let edge, edge != edgeDown else {
            candidate = nil
            return
        }
        if let candidate, candidate.edge == edge {
            if t - candidate.since > 0.35 {
                edgeDown = edge
                self.candidate = nil
                onEdgeDown?(edge)
            }
        } else {
            candidate = (edge, t)
        }
    }

    /// `x` and `y` are gravity in g along the screen: x to the right, y towards the top.
    /// `steepness` is how far from flat the phone must be tipped: 0.26 is about 15°, 0.5 is 30°.
    nonisolated static func edgeFacingDown(x: Double, y: Double, steepness: Double) -> PhoneEdge? {
        let ax = abs(x), ay = abs(y)
        guard max(ax, ay) > steepness else { return nil }
        if ay > ax + 0.15 { return y < 0 ? .bottom : .top }
        if ax > ay + 0.15 { return x < 0 ? .left : .right }
        return nil
    }

    private func log(_ message: String, at t: TimeInterval) {
        print(String(format: "[knock] %7.2f ", t - (clock ?? t)) + message)
    }
}
