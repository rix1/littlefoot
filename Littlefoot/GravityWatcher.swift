import CoreMotion
import Foundation

/// Works out which edge of the phone faces the ground. Lying flat, nothing faces down, so it keeps
/// the last edge: tip the phone towards the edge you want before putting it down.
@MainActor
final class GravityWatcher {
    var onChange: ((PhoneEdge) -> Void)?

    private let motion = CMMotionManager()
    private var current: PhoneEdge?
    private var candidate: (edge: PhoneEdge, since: Date)?

    func start() {
        guard motion.isDeviceMotionAvailable, !motion.isDeviceMotionActive else { return }
        motion.deviceMotionUpdateInterval = 1.0 / 15
        motion.startDeviceMotionUpdates(to: .main) { [weak self] data, _ in
            guard let gravity = data?.gravity else { return }
            MainActor.assumeIsolated { self?.update(x: gravity.x, y: gravity.y) }
        }
    }

    func stop() {
        motion.stopDeviceMotionUpdates()
        candidate = nil
    }

    private func update(x: Double, y: Double) {
        guard let edge = Self.edgeFacingDown(x: x, y: y), edge != current else {
            candidate = nil
            return
        }
        // Wait for it to settle, so picking the phone up doesn't flip the screen around.
        let now = Date()
        if let candidate, candidate.edge == edge {
            if now.timeIntervalSince(candidate.since) > 0.35 {
                current = edge
                self.candidate = nil
                onChange?(edge)
            }
        } else {
            candidate = (edge, now)
        }
    }

    /// `x` and `y` are gravity in g along the screen: x to the right, y towards the top.
    nonisolated static func edgeFacingDown(x: Double, y: Double) -> PhoneEdge? {
        let ax = abs(x), ay = abs(y)
        // Flatter than about 15°: no edge is clearly down.
        guard max(ax, ay) > 0.26 else { return nil }
        if ay > ax + 0.15 { return y < 0 ? .bottom : .top }
        if ax > ay + 0.15 { return x < 0 ? .left : .right }
        return nil  // Held on a diagonal.
    }
}
