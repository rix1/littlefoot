import SwiftUI

/// A short animated walkthrough on the real grid: a foot is drawn, the guide rises to the longest
/// toe, the reading is saved as "Right foot", and touch-and-hold opens settings. Nothing here is
/// interactive except Skip, Start measuring and Watch again.
struct OnboardingView: View {
    let pointsPerMM: Double
    let bezel: Bezel
    let done: () -> Void

    var body: some View {
        GeometryReader { geo in
            // Upright, so the demo runs at real size.
            OnboardingDemo(ruler: Ruler(pointsPerMM: pointsPerMM, size: geo.size, bezel: bezel), done: done)
        }
        .ignoresSafeArea()
        .background(.black)
        .statusBarHidden()
        .persistentSystemOverlays(.hidden)
    }
}

private struct OnboardingDemo: View {
    let ruler: Ruler
    let done: () -> Void

    /// Short enough that the tip and its reading stay clear of the caption.
    private let tip = 105.0
    private let footName = "Right foot"

    @State private var run = 0
    @State private var step = 0
    @State private var footDrawn: CGFloat = 0
    @State private var toes = 0
    @State private var reading = 0.0
    @State private var guideVisible = false
    @State private var volumeHint = false
    @State private var bookmarkVisible = false
    @State private var tapBookmark = false
    @State private var dialogVisible = false
    @State private var typed = ""
    @State private var tapSave = false
    @State private var saved = false
    @State private var holdVisible = false
    @State private var holding = false
    @State private var sheetUp = false
    @State private var finished = false

    private static let captions = [
        "Put the heel against the yellow edge.",
        "Press volume up to move the line to the tip of the longest toe.",
        "Tap the bookmark to save it, and give it a name.",
        "Touch and hold for settings, calibration and shoe shopping.",
    ]

    var body: some View {
        let size = ruler.size
        ZStack {
            Color.black
            GridLayer(ruler: ruler)

            FootOutline(drawn: footDrawn, toes: toes)
                .stroke(.white.opacity(0.75), style: StrokeStyle(lineWidth: 2, lineCap: .round, lineJoin: .round))
                .frame(width: footSize.width, height: footSize.height)
                .position(x: size.width / 2, y: size.height - footSize.height / 2)

            if saved {
                SavedDemoLine(ruler: ruler, reading: tip, name: footName)
                    .transition(.opacity)
            }

            if guideVisible {
                DemoGuide(reading: reading, ruler: ruler, bookmark: bookmarkVisible, tapBookmark: tapBookmark)
                    .transition(.opacity)
            }

            if volumeHint {
                VolumeHint()
                    .position(x: 70, y: 290)
                    .transition(.opacity)
            }

            if holdVisible {
                HoldRing(holding: holding)
                    .position(x: size.width / 2, y: size.height * 0.52)
                    .transition(.opacity)
            }

            if dialogVisible {
                SaveDialog(reading: tip, typed: typed, tapSave: tapSave)
                    .transition(.scale(scale: 0.9).combined(with: .opacity))
            }

            SettingsMock(name: footName, reading: tip)
                .frame(height: size.height * 0.5)
                .frame(maxHeight: .infinity, alignment: .bottom)
                .offset(y: sheetUp ? 0 : size.height * 0.55)

            VStack(spacing: 0) {
                caption
                    .padding(.top, 64)
                    .padding(.horizontal, 20)
                Spacer()
                controls
                    .padding(.bottom, sheetUp ? size.height * 0.5 + 16 : 60)
            }
        }
        .ignoresSafeArea()
        .task(id: run) { await play() }
    }

    private var footSize: CGSize {
        let length = CGFloat((tip - ruler.bezel.bottom) * ruler.pointsPerMM)
        return CGSize(width: length * 0.42, height: length)
    }

    private var caption: some View {
        VStack(alignment: .leading, spacing: 6) {
            Text("\(min(step, 3) + 1) of 4")
                .font(.system(size: 12, weight: .semibold, design: .rounded))
                .foregroundStyle(Color.guide)
            Text(Self.captions[min(step, 3)])
                .font(.system(size: 17, weight: .medium, design: .rounded))
                .foregroundStyle(.white)
                .fixedSize(horizontal: false, vertical: true)
                .id(step)
                .transition(.opacity)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(16)
        .background(RoundedRectangle(cornerRadius: 18).fill(Color(white: 0.1).opacity(0.92)))
        .animation(.easeInOut(duration: 0.3), value: step)
    }

    @ViewBuilder private var controls: some View {
        if finished {
            VStack(spacing: 12) {
                Button(action: done) {
                    Text("Start measuring")
                        .font(.system(size: 17, weight: .semibold, design: .rounded))
                        .frame(maxWidth: 260)
                        .padding(.vertical, 6)
                }
                .buttonStyle(.borderedProminent)
                .tint(.guide)
                .foregroundStyle(.black)
                Button("Watch again") { run += 1 }
                    .tint(.white)
            }
            .transition(.opacity)
        } else {
            Button("Skip", action: done)
                .tint(.white.opacity(0.7))
        }
    }

    // MARK: The script

    private func play() async {
        reset()
        guard await pause(0.5) else { return }

        // 1: the foot.
        withAnimation(.easeInOut(duration: 1.6)) { footDrawn = 1 }
        guard await pause(1.3) else { return }
        for toe in 1...5 {
            withAnimation(.spring(duration: 0.3)) { toes = toe }
            guard await pause(0.1) else { return }
        }
        guard await pause(0.9) else { return }

        // 2: the guide rises.
        step = 1
        reading = ruler.readingRange.lowerBound
        withAnimation(.easeOut(duration: 0.25)) {
            guideVisible = true
            volumeHint = true
        }
        guard await pause(0.5) else { return }
        withAnimation(.easeInOut(duration: 2.4)) { reading = tip }
        guard await pause(2.7) else { return }
        withAnimation { volumeHint = false }

        // 3: save it.
        step = 2
        withAnimation(.easeOut(duration: 0.25)) { bookmarkVisible = true }
        guard await pause(1.0) else { return }
        guard await tap($tapBookmark) else { return }
        withAnimation(.spring(duration: 0.35)) { dialogVisible = true }
        guard await pause(0.6) else { return }
        for letter in footName {
            typed.append(letter)
            guard await pause(0.09) else { return }
        }
        guard await pause(0.5) else { return }
        guard await tap($tapSave) else { return }
        withAnimation(.easeOut(duration: 0.25)) { dialogVisible = false }
        withAnimation(.easeInOut(duration: 0.5)) {
            saved = true
            guideVisible = false
        }
        guard await pause(1.2) else { return }

        // 4: touch and hold for settings.
        step = 3
        withAnimation(.easeOut(duration: 0.2)) { holdVisible = true }
        guard await pause(0.4) else { return }
        withAnimation(.linear(duration: 0.8)) { holding = true }
        guard await pause(0.9) else { return }
        withAnimation(.easeOut(duration: 0.2)) { holdVisible = false }
        withAnimation(.spring(duration: 0.5)) { sheetUp = true }
        guard await pause(1.6) else { return }

        withAnimation(.easeOut(duration: 0.3)) { finished = true }
    }

    private func reset() {
        var transaction = Transaction()
        transaction.disablesAnimations = true
        withTransaction(transaction) {
            step = 0
            footDrawn = 0
            toes = 0
            reading = ruler.readingRange.lowerBound
            guideVisible = false
            volumeHint = false
            bookmarkVisible = false
            tapBookmark = false
            dialogVisible = false
            typed = ""
            tapSave = false
            saved = false
            holdVisible = false
            holding = false
            sheetUp = false
            finished = false
        }
    }

    /// Sleeps; false once the walkthrough has gone away or restarted.
    private func pause(_ seconds: Double) async -> Bool {
        try? await Task.sleep(for: .seconds(seconds))
        return !Task.isCancelled
    }

    /// A finger tap: the dot lands, then lifts.
    private func tap(_ dot: Binding<Bool>) async -> Bool {
        withAnimation(.spring(duration: 0.25)) { dot.wrappedValue = true }
        guard await pause(0.35) else { return false }
        withAnimation(.easeOut(duration: 0.2)) { dot.wrappedValue = false }
        return await pause(0.15)
    }
}

// MARK: - Pieces

/// A right footprint seen from above, heel at the bottom. `drawn` traces the sole; `toes` is how
/// many toes (big toe first) have appeared.
private struct FootOutline: Shape {
    var drawn: CGFloat
    var toes: Int

    var animatableData: CGFloat {
        get { drawn }
        set { drawn = newValue }
    }

    func path(in rect: CGRect) -> Path {
        func p(_ x: CGFloat, _ y: CGFloat) -> CGPoint {
            CGPoint(x: rect.minX + x * rect.width, y: rect.minY + y * rect.height)
        }
        var sole = Path()
        sole.move(to: p(0.52, 1.0))
        sole.addCurve(to: p(0.2, 0.86), control1: p(0.36, 1.0), control2: p(0.2, 0.96))
        sole.addCurve(to: p(0.3, 0.58), control1: p(0.2, 0.76), control2: p(0.3, 0.68))
        sole.addCurve(to: p(0.06, 0.3), control1: p(0.3, 0.46), control2: p(0.06, 0.42))
        sole.addCurve(to: p(0.4, 0.17), control1: p(0.06, 0.2), control2: p(0.22, 0.16))
        sole.addCurve(to: p(0.94, 0.3), control1: p(0.64, 0.18), control2: p(0.92, 0.2))
        sole.addCurve(to: p(0.8, 0.74), control1: p(0.97, 0.44), control2: p(0.84, 0.6))
        sole.addCurve(to: p(0.52, 1.0), control1: p(0.78, 0.92), control2: p(0.66, 1.0))

        var path = sole.trimmedPath(from: 0, to: drawn)
        // Big toe to little toe: centre and size, as fractions of the box.
        let toeShapes: [(x: CGFloat, y: CGFloat, w: CGFloat, h: CGFloat)] = [
            (0.22, 0.075, 0.24, 0.15),
            (0.45, 0.07, 0.15, 0.12),
            (0.61, 0.095, 0.13, 0.1),
            (0.75, 0.13, 0.11, 0.085),
            (0.87, 0.185, 0.1, 0.075),
        ]
        for toe in toeShapes.prefix(toes) {
            path.addEllipse(in: CGRect(
                x: rect.minX + (toe.x - toe.w / 2) * rect.width,
                y: rect.minY + (toe.y - toe.h / 2) * rect.height,
                width: toe.w * rect.width,
                height: toe.h * rect.height
            ))
        }
        return path
    }
}

/// The guide, its tint and its reading, animatable so the reading counts as the line moves.
private struct DemoGuide: View, Animatable {
    var reading: Double
    let ruler: Ruler
    let bookmark: Bool
    let tapBookmark: Bool

    var animatableData: Double {
        get { reading }
        set { reading = newValue }
    }

    var body: some View {
        let size = ruler.size
        let y = ruler.y(forMM: reading)
        ZStack {
            Canvas { context, _ in
                context.fill(Path(CGRect(x: 0, y: y, width: size.width, height: size.height - y)), with: .color(.guide.opacity(0.06)))
                context.fill(Path(CGRect(x: 0, y: y - 2, width: size.width, height: 4)), with: .color(.guide.opacity(0.18)))
                context.fill(Path(CGRect(x: 0, y: y - 0.5, width: size.width, height: 1)), with: .color(.guide))
            }
            HStack(spacing: 8) {
                HStack(alignment: .firstTextBaseline, spacing: 3) {
                    Text(reading.formatted(.number.precision(.fractionLength(1))))
                        .font(.system(size: 22, weight: .semibold, design: .rounded))
                        .monospacedDigit()
                    Text("mm")
                        .font(.system(size: 13, weight: .medium, design: .rounded))
                        .opacity(0.7)
                }
                .foregroundStyle(.black)
                .padding(.horizontal, 14)
                .padding(.vertical, 6)
                .background(Capsule().fill(Color.guide))
                if bookmark {
                    Image(systemName: "bookmark")
                        .font(.system(size: 14, weight: .semibold))
                        .foregroundStyle(Color.guide)
                        .frame(width: 34, height: 34)
                        .background(Circle().fill(.black.opacity(0.7)))
                        .overlay(Circle().stroke(Color.guide.opacity(0.6), lineWidth: 1))
                        .overlay(TapDot(active: tapBookmark))
                        .transition(.opacity)
                }
            }
            .position(x: size.width / 2, y: y - 30)
        }
    }
}

private struct SavedDemoLine: View {
    let ruler: Ruler
    let reading: Double
    let name: String

    var body: some View {
        Canvas { context, size in
            let y = ruler.y(forMM: reading)
            var line = Path()
            line.move(to: CGPoint(x: 0, y: y))
            line.addLine(to: CGPoint(x: size.width, y: y))
            context.stroke(line, with: .color(.white.opacity(0.4)), style: StrokeStyle(lineWidth: 1, dash: [6, 4]))
            let value = reading.formatted(.number.precision(.fractionLength(1)))
            context.draw(Text("\(name)  \(value) mm")
                            .font(.system(size: 11, weight: .medium, design: .rounded))
                            .foregroundStyle(.white.opacity(0.6)),
                         at: CGPoint(x: size.width - 12, y: y - 3), anchor: .bottomTrailing)
        }
    }
}

/// Points at the volume-up button on the left side of the phone.
private struct VolumeHint: View {
    @State private var pulse = false

    var body: some View {
        HStack(spacing: 8) {
            Image(systemName: "arrow.left")
            Text("Volume up")
        }
        .font(.system(size: 14, weight: .semibold, design: .rounded))
        .foregroundStyle(.black)
        .padding(.horizontal, 12)
        .padding(.vertical, 7)
        .background(Capsule().fill(Color.guide))
        .offset(x: pulse ? -6 : 0)
        .animation(.easeInOut(duration: 0.5).repeatForever(autoreverses: true), value: pulse)
        .onAppear { pulse = true }
    }
}

/// Where a finger touches.
private struct TapDot: View {
    let active: Bool

    var body: some View {
        Circle()
            .fill(.white.opacity(0.45))
            .frame(width: 46, height: 46)
            .scaleEffect(active ? 0.85 : 1.4)
            .opacity(active ? 1 : 0)
            .allowsHitTesting(false)
    }
}

/// A finger held down, with a ring filling while it holds.
private struct HoldRing: View {
    let holding: Bool

    var body: some View {
        ZStack {
            Circle().fill(.white.opacity(0.35)).frame(width: 46, height: 46)
            Circle()
                .trim(from: 0, to: holding ? 1 : 0)
                .stroke(Color.guide, style: StrokeStyle(lineWidth: 3, lineCap: .round))
                .rotationEffect(.degrees(-90))
                .frame(width: 66, height: 66)
        }
    }
}

private struct SaveDialog: View {
    let reading: Double
    let typed: String
    let tapSave: Bool

    var body: some View {
        VStack(spacing: 0) {
            VStack(spacing: 10) {
                Text("Save measurement")
                    .font(.system(size: 17, weight: .semibold))
                Text("\(reading.formatted(.number.precision(.fractionLength(1)))) mm stays on the ruler as a dimmed line.")
                    .font(.system(size: 13))
                    .foregroundStyle(.secondary)
                    .multilineTextAlignment(.center)
                HStack(spacing: 1) {
                    Text(typed)
                    Rectangle().fill(Color.guide).frame(width: 2, height: 18)
                    Spacer()
                }
                .font(.system(size: 15))
                .padding(.horizontal, 10)
                .padding(.vertical, 8)
                .background(RoundedRectangle(cornerRadius: 10).fill(Color(white: 0.08)))
            }
            .padding(18)
            Divider()
            HStack(spacing: 0) {
                Text("Cancel")
                    .frame(maxWidth: .infinity)
                Divider().frame(height: 44)
                Text("Save")
                    .fontWeight(.semibold)
                    .frame(maxWidth: .infinity)
                    .overlay(TapDot(active: tapSave))
            }
            .foregroundStyle(Color.guide)
            .frame(height: 44)
        }
        .frame(width: 290)
        .background(RoundedRectangle(cornerRadius: 22).fill(Color(white: 0.17)))
    }
}

/// The top of the settings sheet, as it opens.
private struct SettingsMock: View {
    let name: String
    let reading: Double

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            Capsule().fill(.white.opacity(0.3)).frame(width: 36, height: 5)
                .frame(maxWidth: .infinity)
            Text("Littlefoot")
                .font(.system(size: 17, weight: .semibold))
                .frame(maxWidth: .infinity)
            row { Label("Find shoes", systemImage: "shoe.2").foregroundStyle(Color.guide) }
            Text("Saved measurements")
                .font(.system(size: 15, weight: .semibold))
                .foregroundStyle(.secondary)
                .padding(.leading, 4)
            row {
                Text(name)
                Spacer()
                Text("\(reading.formatted(.number.precision(.fractionLength(1)))) mm").foregroundStyle(.secondary)
            }
            row { Text("Calibrate with a bank card").foregroundStyle(Color.guide) }
            Spacer(minLength: 0)
        }
        .padding(.top, 8)
        .padding(.horizontal, 16)
        .frame(maxWidth: .infinity)
        .background(UnevenRoundedRectangle(topLeadingRadius: 32, topTrailingRadius: 32).fill(Color(white: 0.13)))
    }

    private func row(@ViewBuilder _ content: () -> some View) -> some View {
        HStack { content() }
            .frame(maxWidth: .infinity, alignment: .leading)
            .font(.system(size: 16))
            .padding(.horizontal, 16)
            .frame(height: 48)
            .background(RoundedRectangle(cornerRadius: 24).fill(Color(white: 0.2)))
    }
}
