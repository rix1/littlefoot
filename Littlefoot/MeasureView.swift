import SwiftUI

extension Color {
    static let guide = Color(red: 1, green: 0.82, blue: 0.1)
}

struct MeasureView: View {
    @State private var model = MeasureModel()
    @State private var buttons = VolumeButtons()
    @State private var showsSettings = false
    @Environment(\.scenePhase) private var scenePhase

    var body: some View {
        GeometryReader { geo in
            ZStack {
                Color.black

                GridLayer(ruler: model.ruler, yOrigin: model.guide?.origin ?? .top)
                    .equatable()

                if let guide = model.guide {
                    GuideLayer(guide: guide, ruler: model.ruler)
                } else {
                    Hint()
                        .transition(.opacity)
                }

                VolumeButtonHost(buttons: buttons)
                    .frame(width: 1, height: 1)
                    .position(x: 1, y: geo.size.height / 2)
            }
            .contentShape(Rectangle())
            .gesture(
                DragGesture(minimumDistance: 4)
                    .onChanged { model.dragChanged(start: $0.startLocation, location: $0.location) }
                    .onEnded { _ in model.dragEnded() }
            )
            .onTapGesture(count: 2) { model.clearGuide() }
            .onLongPressGesture(minimumDuration: 0.6) { showsSettings = true }
            .onAppear { model.screenSize = geo.size }
            .onChange(of: geo.size) { _, size in model.screenSize = size }
        }
        .ignoresSafeArea()
        .animation(.easeOut(duration: 0.2), value: model.guide == nil)
        .statusBarHidden()
        .persistentSystemOverlays(.hidden)
        .defersSystemGestures(on: .vertical)
        .sheet(isPresented: $showsSettings) {
            SettingsSheet(model: model)
                .presentationDetents([.medium, .large])
        }
        .onAppear {
            buttons.onPress = { [model] press in model.volumePressed(press) }
            UIApplication.shared.isIdleTimerDisabled = true
            buttons.start()
        }
        .onChange(of: scenePhase) { _, phase in
            if phase == .active { buttons.start() } else { buttons.stop() }
        }
    }
}

/// The guide line, a tint over what it measures, and its reading.
private struct GuideLayer: View {
    let guide: Guide
    let ruler: Ruler

    var body: some View {
        let size = ruler.screenSize
        let y = ruler.y(forMM: guide.reading, from: guide.origin)
        let measured = guide.origin == .top
            ? CGRect(x: 0, y: 0, width: size.width, height: y)
            : CGRect(x: 0, y: y, width: size.width, height: size.height - y)

        // The reading sits on the far side of the line, unless that runs off the screen.
        let gap: CGFloat = 30
        let outward: CGFloat = guide.origin == .top ? 1 : -1
        let roomOutside = guide.origin == .top ? size.height - y : y
        let pillY = y + (roomOutside > gap + 30 ? outward : -outward) * gap

        ZStack {
            Canvas { context, _ in
                context.fill(Path(measured), with: .color(.guide.opacity(0.06)))
                context.fill(Path(CGRect(x: 0, y: y - 2, width: size.width, height: 4)), with: .color(.guide.opacity(0.18)))
                context.fill(Path(CGRect(x: 0, y: y - 0.5, width: size.width, height: 1)), with: .color(.guide))
            }

            Readout(reading: guide.reading)
                .position(x: size.width / 2, y: pillY)
        }
        .allowsHitTesting(false)
    }
}

private struct Readout: View {
    let reading: Double

    var body: some View {
        HStack(alignment: .firstTextBaseline, spacing: 3) {
            Text(reading, format: .number.precision(.fractionLength(1)))
                .font(.system(size: 22, weight: .semibold, design: .rounded))
                .monospacedDigit()
                .contentTransition(.numericText(value: reading))
            Text("mm")
                .font(.system(size: 13, weight: .medium, design: .rounded))
                .opacity(0.7)
        }
        .foregroundStyle(.black)
        .padding(.horizontal, 14)
        .padding(.vertical, 6)
        .background(Capsule().fill(Color.guide))
        .animation(.snappy(duration: 0.15), value: reading)
    }
}

private struct Hint: View {
    var body: some View {
        VStack(spacing: 14) {
            row("minus", "Volume down: guide from the top")
            row("plus", "Volume up: guide from the bottom")
            row("hand.draw", "Drag to move it, double-tap to clear")
            row("slider.horizontal.3", "Touch and hold for calibration")
        }
        .font(.system(size: 13, weight: .regular, design: .rounded))
        .foregroundStyle(.white.opacity(0.45))
        .padding(20)
        .background(RoundedRectangle(cornerRadius: 18).fill(.black.opacity(0.75)))
        .allowsHitTesting(false)
    }

    private func row(_ symbol: String, _ text: String) -> some View {
        HStack(spacing: 12) {
            Image(systemName: symbol)
                .frame(width: 18)
            Text(text)
            Spacer(minLength: 0)
        }
        .frame(width: 270)
    }
}
