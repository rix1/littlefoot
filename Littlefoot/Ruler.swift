import CoreGraphics
import Foundation

/// An outer edge of the phone, named as you look at the screen held upright.
enum PhoneEdge: String, Codable, CaseIterable {
    case top, bottom, left, right

    var name: String {
        switch self {
        case .top: "Top"
        case .bottom: "Bottom"
        case .left: "Left"
        case .right: "Right"
        }
    }
}

/// Gaps, in millimetres, between each outer edge of the phone and the nearest row or column of
/// pixels. Readings include these, so a reading is the distance from the phone's outer edge.
struct Bezel: Codable, Equatable {
    var top: Double
    var bottom: Double
    var left: Double
    var right: Double

    subscript(edge: PhoneEdge) -> Double {
        get {
            switch edge {
            case .top: top
            case .bottom: bottom
            case .left: left
            case .right: right
            }
        }
        set {
            switch edge {
            case .top: top = newValue
            case .bottom: bottom = newValue
            case .left: left = newValue
            case .right: right = newValue
            }
        }
    }

    init(top: Double, bottom: Double, left: Double, right: Double) {
        self.top = top
        self.bottom = bottom
        self.left = left
        self.right = right
    }

    // The first version saved no right edge.
    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        top = try c.decode(Double.self, forKey: .top)
        bottom = try c.decode(Double.self, forKey: .bottom)
        left = try c.decode(Double.self, forKey: .left)
        right = try c.decodeIfPresent(Double.self, forKey: .right) ?? left
    }
}

/// How the screen is turned so that `down` (the phone edge facing the ground) is at the bottom.
///
/// Everything is drawn in a "logical" frame where zero is the bottom edge and readings grow
/// upwards, then rotated into place on the physical screen.
struct Orientation: Equatable {
    var down: PhoneEdge

    /// Clockwise rotation from the logical frame to the screen.
    var degrees: Double {
        switch down {
        case .bottom: 0
        case .top: 180
        case .left: 90
        case .right: -90
        }
    }

    var isSideways: Bool { down == .left || down == .right }

    func logicalSize(_ screen: CGSize) -> CGSize {
        isSideways ? CGSize(width: screen.height, height: screen.width) : screen
    }

    /// The physical edge that a logical edge lands on.
    func physical(_ logical: PhoneEdge) -> PhoneEdge {
        let clockwise: [PhoneEdge] = [.bottom, .left, .top, .right]
        let turns = switch down {
        case .bottom: 0
        case .left: 1
        case .top: 2
        case .right: 3
        }
        return clockwise[(clockwise.firstIndex(of: logical)! + turns) % 4]
    }

    /// The bezel as seen in the logical frame.
    func logicalBezel(_ bezel: Bezel) -> Bezel {
        Bezel(top: bezel[physical(.top)], bottom: bezel[physical(.bottom)],
              left: bezel[physical(.left)], right: bezel[physical(.right)])
    }

    /// Logical y of a point given in screen coordinates.
    func logicalY(_ point: CGPoint, screen: CGSize) -> CGFloat {
        switch down {
        case .bottom: point.y
        case .top: screen.height - point.y
        case .left: screen.width - point.x
        case .right: point.x
        }
    }

    /// Screen position of a point given in logical coordinates.
    func screenPoint(_ p: CGPoint, screen: CGSize) -> CGPoint {
        switch down {
        case .bottom: p
        case .top: CGPoint(x: screen.width - p.x, y: screen.height - p.y)
        case .left: CGPoint(x: screen.width - p.y, y: p.x)
        case .right: CGPoint(x: p.y, y: screen.height - p.x)
        }
    }
}

extension Orientation {
    /// Logical position of a point given in screen coordinates. The inverse of `screenPoint`.
    func logicalPoint(_ p: CGPoint, screen: CGSize) -> CGPoint {
        switch down {
        case .bottom: p
        case .top: CGPoint(x: screen.width - p.x, y: screen.height - p.y)
        case .left: CGPoint(x: p.y, y: screen.width - p.x)
        case .right: CGPoint(x: screen.height - p.y, y: p.x)
        }
    }

    /// A movement on screen, as seen in the logical frame.
    func logicalVector(_ v: CGSize) -> CGSize {
        switch down {
        case .bottom: v
        case .top: CGSize(width: -v.width, height: -v.height)
        case .left: CGSize(width: v.height, height: -v.width)
        case .right: CGSize(width: -v.height, height: v.width)
        }
    }
}

/// A guide line across the logical frame, `reading` mm from the zero (bottom) edge.
struct Guide: Equatable {
    var reading: Double
}

/// Converts between logical points and millimetres. Readings count up from the outside of the
/// logical bottom edge; the side scale counts from the outside of the logical left edge.
struct Ruler: Equatable {
    var pointsPerMM: Double
    /// Logical size of the screen, in points.
    var size: CGSize
    /// Logical bezel.
    var bezel: Bezel

    var heightMM: Double { Double(size.height) / pointsPerMM }
    var widthMM: Double { Double(size.width) / pointsPerMM }

    /// From the bottom of the screen to the top of it.
    var readingRange: ClosedRange<Double> { bezel.bottom...(bezel.bottom + heightMM) }

    func y(forMM mm: Double) -> CGFloat {
        size.height - CGFloat((mm - bezel.bottom) * pointsPerMM)
    }

    func mm(atY y: CGFloat) -> Double {
        bezel.bottom + Double(size.height - y) / pointsPerMM
    }

    func x(forMMFromLeft mm: Double) -> CGFloat {
        CGFloat((mm - bezel.left) * pointsPerMM)
    }

    func clamp(_ reading: Double) -> Double {
        min(max(reading, readingRange.lowerBound), readingRange.upperBound)
    }

    /// Moves `value` to the next multiple of `step` in `direction` (+1 or -1). A value that is
    /// already on a multiple moves one whole step; one between multiples snaps to the next one.
    static func step(_ value: Double, by step: Double, direction: Int) -> Double {
        let q = value / step
        let epsilon = 1e-6
        let next = direction > 0 ? (q + epsilon).rounded(.down) + 1 : (q - epsilon).rounded(.up) - 1
        // Round away float noise, so 0.1 steps read 85.6 rather than 85.600000000001.
        return (next * step * 1e6).rounded() / 1e6
    }
}
