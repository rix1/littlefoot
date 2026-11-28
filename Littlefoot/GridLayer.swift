import SwiftUI

/// Millimetre grid in the logical frame, measured from the phone's outer edges. Lines every 5 mm,
/// ticks every mm along the left and bottom, labels every 10 mm. The side scale counts up from
/// the zero edge at the bottom, which is marked in yellow.
struct GridLayer: View, Equatable {
    let ruler: Ruler

    var body: some View {
        Canvas { context, size in
            let yRange = ruler.readingRange
            let xRange = ruler.bezel.left...(ruler.bezel.left + ruler.widthMM)

            for mm in stride(from: Int(yRange.lowerBound.rounded(.up)), through: Int(yRange.upperBound.rounded(.down)), by: 1) {
                let y = ruler.y(forMM: Double(mm))
                let kind = Mark(mm)
                if kind != .mm {
                    context.fill(Path(CGRect(x: 0, y: y - 0.25, width: size.width, height: 0.5)),
                                 with: .color(.white.opacity(kind == .cm ? 0.16 : 0.07)))
                }
                context.fill(Path(CGRect(x: 0, y: y - 0.5, width: kind.tickLength, height: 1)),
                             with: .color(.white.opacity(kind.tickOpacity)))
                if kind == .cm, mm > 0 {
                    context.draw(label(mm), at: CGPoint(x: Mark.cm.tickLength + 4, y: y), anchor: .leading)
                }
            }

            for mm in stride(from: Int(xRange.lowerBound.rounded(.up)), through: Int(xRange.upperBound.rounded(.down)), by: 1) {
                let x = ruler.x(forMMFromLeft: Double(mm))
                let kind = Mark(mm)
                if kind != .mm {
                    context.fill(Path(CGRect(x: x - 0.25, y: 0, width: 0.5, height: size.height)),
                                 with: .color(.white.opacity(kind == .cm ? 0.16 : 0.07)))
                }
                context.fill(Path(CGRect(x: x - 0.5, y: size.height - kind.tickLength, width: 1, height: kind.tickLength)),
                             with: .color(.white.opacity(kind.tickOpacity)))
                if kind == .cm, mm > 0 {
                    context.draw(label(mm), at: CGPoint(x: x, y: size.height - Mark.cm.tickLength - 3), anchor: .bottom)
                }
            }

            // Zero is at this edge.
            context.fill(Path(CGRect(x: 0, y: size.height - 3, width: size.width, height: 3)),
                         with: .color(.guide.opacity(0.7)))
        }
        .allowsHitTesting(false)
    }

    private func label(_ mm: Int) -> Text {
        Text("\(mm)")
            .font(.system(size: 9, weight: .medium, design: .monospaced))
            .foregroundStyle(.white.opacity(0.5))
    }

    private enum Mark {
        case mm, halfCM, cm

        init(_ mm: Int) {
            self = mm % 10 == 0 ? .cm : mm % 5 == 0 ? .halfCM : .mm
        }

        var tickLength: CGFloat {
            switch self {
            case .mm: 6
            case .halfCM: 10
            case .cm: 16
            }
        }

        var tickOpacity: Double {
            switch self {
            case .mm: 0.3
            case .halfCM: 0.45
            case .cm: 0.6
            }
        }
    }
}
