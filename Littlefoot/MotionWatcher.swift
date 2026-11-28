import CoreMotion
import Foundation

/// Watches which edge of the phone faces the ground, and spots a double knock on an edge.
///
/// Facing down: lying flat, nothing does, so the last edge is kept. Tip the phone towards the
/// edge you want before putting it down.
///
/// Knocks: turned so an edge points down and knocked on a table, gravity says which edge it is. Lying
/// flat, the knock's own jolt does: Core Motion reports acceleration with the opposite sign to the
/// movement (like gravity, which reads -1 towards the floor), so a tap on the bottom edge pushes
/// the phone towards its top and reads as negative y, the same sign gravity has when the bottom
/// edge is down.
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

    private struct Spike {
        let start: TimeInterval
        /// Direction of the first sample over the threshold: the knock itself, before it rings.
        let x: Double
        let y: Double
        var peak: Double
        /// Which edge gravity says is down, if one clearly is.
        let gravityEdge: PhoneEdge?

        var joltEdge: PhoneEdge {
            abs(y) >= abs(x) ? (y < 0 ? .bottom : .top) : (x < 0 ? .left : .right)
        }
    }

    // Tuning. Samples come at 100 Hz.
    private let threshold = 0.45      // g, for a sample to start a spike
    private let stillness = 0.12      // g, average of the samples before it
    private let spikeLength = 0.07    // s, ringing after a knock that belongs to it
    private let knockGap = 0.1...0.6  // s, between the two knocks
    private let settle = 0.3          // s, of no more spikes after the second knock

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
        let g = data.gravity
        let a = data.userAcceleration
        trackEdgeDown(Self.edgeFacingDown(x: g.x, y: g.y, steepness: 0.26), at: t)
        // For naming a knocked edge, the phone has to be held clearly on that edge.
        let gravityEdge = Self.edgeFacingDown(x: g.x, y: g.y, steepness: 0.5)

        let jolt = (a.x * a.x + a.y * a.y + a.z * a.z).squareRoot()
        defer {
            recent.append(jolt)
            if recent.count > 8 { recent.removeFirst() }
        }

        if var current = spike {
            current.peak = max(current.peak, jolt)
            if t - current.start > spikeLength {
                spike = nil
                knock(current)
            } else {
                spike = current
            }
        } else if jolt > threshold, t > quietUntil {
            let before = recent.isEmpty ? 0 : recent.reduce(0, +) / Double(recent.count)
            if before < stillness {
                spike = Spike(start: t, x: a.x, y: a.y, peak: jolt, gravityEdge: gravityEdge)
            } else if firstKnock != nil {
                // Shaking, not knocking.
                log(String(format: "jolt %.2f g after movement, starting over", jolt))
                firstKnock = nil
                secondKnock = nil
            }
        }

        if let second = secondKnock, t - second.start > settle {
            secondKnock = nil
            if let first = firstKnock {
                firstKnock = nil
                let edge = first.gravityEdge ?? first.joltEdge
                log("double knock → \(edge) (gravity \(first.gravityEdge.map { "\($0)" } ?? "flat"), jolt \(first.joltEdge)/\(second.joltEdge))")
                quietUntil = t + 0.8
                onKnock?(edge)
            }
        }
    }

    private func knock(_ spike: Spike) {
        log(String(format: "knock %.2f g, x %.2f y %.2f → jolt says %@, gravity says %@",
                   spike.peak, spike.x, spike.y, "\(spike.joltEdge)",
                   spike.gravityEdge.map { "\($0)" } ?? "flat"))
        if secondKnock != nil {
            // A third knock: not a double knock.
            log("third knock, starting over")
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

    private func log(_ message: String) {
        print("[knock] \(message)")
    }
}
