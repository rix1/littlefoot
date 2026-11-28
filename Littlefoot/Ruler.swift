import CoreGraphics
import Foundation

/// The physical edge of the phone a guide is measured from.
enum PhoneEdge: String, Codable {
    case top, bottom
}

/// Gaps, in millimetres, between the outside of the phone and the first row or column of pixels.
/// Readings include these, so a reading is the distance from the phone's outer edge.
struct Bezel: Codable, Equatable {
    var top: Double
    var bottom: Double
    var left: Double

    subscript(edge: PhoneEdge) -> Double {
        get { edge == .top ? top : bottom }
        set { if edge == .top { top = newValue } else { bottom = newValue } }
    }
}

/// A horizontal guide line. `reading` is its distance from the outer edge `origin`, in mm.
struct Guide: Equatable {
    var origin: PhoneEdge
    var reading: Double
}

/// Converts between screen points and millimetres measured from the phone's outer edges.
struct Ruler: Equatable {
    var pointsPerMM: Double
    var screenSize: CGSize
    var bezel: Bezel

    var screenHeightMM: Double { Double(screenSize.height) / pointsPerMM }
    var screenWidthMM: Double { Double(screenSize.width) / pointsPerMM }

    /// The smallest and largest reading a guide from `edge` can show: at the near and far screen edge.
    func readingRange(from edge: PhoneEdge) -> ClosedRange<Double> {
        bezel[edge]...(bezel[edge] + screenHeightMM)
    }

    /// Screen y (points from the top of the screen) of the line `mm` millimetres from `edge`.
    func y(forMM mm: Double, from edge: PhoneEdge) -> CGFloat {
        let fromEdge = (mm - bezel[edge]) * pointsPerMM
        return edge == .top ? CGFloat(fromEdge) : screenSize.height - CGFloat(fromEdge)
    }

    /// Distance in mm from `edge` to the screen y coordinate.
    func mm(atY y: CGFloat, from edge: PhoneEdge) -> Double {
        let points = edge == .top ? Double(y) : Double(screenSize.height - y)
        return bezel[edge] + points / pointsPerMM
    }

    /// Screen x of the line `mm` millimetres from the phone's left edge.
    func x(forMMFromLeft mm: Double) -> CGFloat {
        CGFloat((mm - bezel.left) * pointsPerMM)
    }

    func clamp(_ reading: Double, from edge: PhoneEdge) -> Double {
        let range = readingRange(from: edge)
        return min(max(reading, range.lowerBound), range.upperBound)
    }

    /// Moves `value` to the next multiple of `step` in `direction` (+1 or -1). A value that is
    /// already on a multiple moves one whole step; one between multiples snaps to the next one.
    static func step(_ value: Double, by step: Double, direction: Int) -> Double {
        let q = value / step
        let epsilon = 1e-6
        let next = direction > 0 ? (q + epsilon).rounded(.down) + 1 : (q - epsilon).rounded(.up) - 1
        return next * step
    }
}
