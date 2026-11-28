import SwiftUI

extension Color {
    static let guide = Color(red: 1, green: 0.82, blue: 0.1)
}

struct MeasureView: View {
    @State private var model = MeasureModel.shared
    @State private var buttons = VolumeButtons()
    @State private var gravity = GravityWatcher()
    @State private var showsSettings = false
    @State private var showsUnlockHint = false
    @Environment(\.scenePhase) private var scenePhase

    var body: some View {
        GeometryReader { geo in
            let orientation = model.orientation
            let logical = orientation.logicalSize(geo.size)
            // While locked, only the lock badge (a subview) takes touches. Calibrating keeps
            // dragging but not clearing or settings.
            let drag: GestureMask = model.touchLocked ? .subviews : .all
            let others: GestureMask = model.touchLocked || model.calibrationStep != nil ? .subviews : .all

            ZStack {
                Color.black

                LogicalScreen(
                    model: model,
                    screen: geo.size,
                    showsUnlockHint: showsUnlockHint
                )
                .frame(width: logical.width, height: logical.height)
                .rotationEffect(.degrees(orientation.degrees))
                .frame(width: geo.size.width, height: geo.size.height)
                .id(orientation.down)
                .transition(.opacity)

                VolumeButtonHost(buttons: buttons)
                    .frame(width: 100, height: 30)
                    .position(x: 50, y: geo.size.height / 2)
                    .allowsHitTesting(false)
            }
            .contentShape(Rectangle())
            .gesture(
                DragGesture(minimumDistance: 4)
                    .onChanged { model.dragChanged(start: $0.startLocation, location: $0.location) }
                    .onEnded { _ in model.dragEnded() },
                including: drag
            )
            .simultaneousGesture(TapGesture(count: 2).onEnded { model.clearGuide() }, including: others)
            .simultaneousGesture(LongPressGesture(minimumDuration: 0.6).onEnded { _ in showsSettings = true }, including: others)
            // Touching a locked screen points at the lock.
            .simultaneousGesture(
                SpatialTapGesture().onEnded { _ in flashUnlockHint() },
                including: model.touchLocked ? .gesture : .none
            )
            .onAppear { model.screenSize = geo.size }
            .onChange(of: geo.size) { _, size in model.screenSize = size }
        }
        .ignoresSafeArea()
        .animation(.easeOut(duration: 0.2), value: model.guide == nil)
        .animation(.easeOut(duration: 0.2), value: model.touchLocked)
        .animation(.easeInOut(duration: 0.25), value: model.orientation)
        .statusBarHidden()
        .persistentSystemOverlays(.hidden)
        .defersSystemGestures(on: .all)
        .sheet(isPresented: $showsSettings) {
            SettingsSheet(model: model) {
                showsSettings = false
                model.startCalibration()
            }
            .presentationDetents([.large])
        }
        .onAppear {
            buttons.onPress = { [model] press in model.volumePressed(press) }
            gravity.onChange = { [model] edge in model.gravityChanged(edge) }
            UIApplication.shared.isIdleTimerDisabled = true
            buttons.start()
            gravity.start()
        }
        .onChange(of: scenePhase) { _, phase in
            if phase == .active {
                buttons.start()
                gravity.start()
            } else {
                buttons.stop()
                gravity.stop()
            }
        }
        .onChange(of: model.touchLocked) { _, locked in
            if !locked { showsUnlockHint = false }
        }
    }

    private func flashUnlockHint() {
        showsUnlockHint = true
        DispatchQueue.main.asyncAfter(deadline: .now() + 1.5) { showsUnlockHint = false }
    }
}

/// Everything drawn upright in the logical frame, where zero is the bottom edge.
private struct LogicalScreen: View {
    let model: MeasureModel
    /// Physical screen size, for keeping things clear of the Dynamic Island.
    let screen: CGSize
    let showsUnlockHint: Bool

    var body: some View {
        let ruler = model.ruler
        let orientation = model.orientation
        // Points of logical top that sit under the Island when the phone is upright.
        let topInset: CGFloat = orientation.physical(.top) == .top ? 60 : 12

        ZStack {
            GridLayer(ruler: ruler)
                .equatable()

            if let guide = model.guide {
                GuideLayer(guide: guide, ruler: ruler, orientation: orientation, screen: screen)
            } else {
                Hint()
                    .transition(.opacity)
            }

            if let step = model.calibrationStep, let index = model.calibrationIndex {
                CalibrationPanel(step: step, index: index, wide: orientation.isSideways) {
                    model.finishCalibrationStep(save: true)
                } skip: {
                    model.finishCalibrationStep(save: false)
                } cancel: {
                    model.cancelCalibration()
                }
                .padding(.horizontal, 12)
                .padding(.top, topInset)
                .frame(maxHeight: .infinity, alignment: .top)
                .transition(.opacity)
            } else {
                LockBadge(locked: model.touchLocked, showsHint: showsUnlockHint) {
                    model.setTouchLocked(true)
                } unlock: {
                    model.setTouchLocked(false)
                }
                .position(x: ruler.size.width - 124, y: 72)
            }
        }
    }
}

/// Tap to lock touches. Unlocking takes a one-second hold, so whatever rests on the screen
/// can't do it by accident. A ring fills while holding.
private struct LockBadge: View {
    let locked: Bool
    let showsHint: Bool
    let lock: () -> Void
    let unlock: () -> Void
    @State private var holding = false

    var body: some View {
        HStack(spacing: 10) {
            if locked && showsHint {
                Text("Hold to unlock")
                    .font(.system(size: 13, weight: .medium, design: .rounded))
                    .foregroundStyle(.white.opacity(0.8))
                    .transition(.opacity.combined(with: .move(edge: .trailing)))
            }
            Image(systemName: locked ? "lock.fill" : "lock.open")
                .font(.system(size: 15, weight: .semibold))
                .foregroundStyle(locked ? .black : .white.opacity(0.55))
                .frame(width: 40, height: 40)
                .background(Circle().fill(locked ? Color.guide : .white.opacity(0.1)))
                .overlay(
                    Circle()
                        .inset(by: 2)
                        .trim(from: 0, to: holding ? 1 : 0)
                        .stroke(.black.opacity(0.6), style: StrokeStyle(lineWidth: 3, lineCap: .round))
                        .rotationEffect(.degrees(-90))
                        .animation(holding ? .linear(duration: 1) : .easeOut(duration: 0.15), value: holding)
                )
                .scaleEffect(locked && showsHint ? 1.12 : 1)
                .contentShape(Circle().inset(by: -8))
                .onTapGesture { if !locked { lock() } }
                .onLongPressGesture(minimumDuration: 1, perform: { if locked { unlock() } },
                                    onPressingChanged: { pressing in holding = locked && pressing })
        }
        .animation(.snappy(duration: 0.2), value: showsHint)
        .frame(width: 200, alignment: .trailing)
    }
}

/// The guide line, a tint over what it measures (down to the zero edge), and its reading.
private struct GuideLayer: View {
    let guide: Guide
    let ruler: Ruler
    let orientation: Orientation
    let screen: CGSize

    var body: some View {
        let size = ruler.size
        let y = ruler.y(forMM: guide.reading)
        let measured = CGRect(x: 0, y: y, width: size.width, height: size.height - y)

        // The reading sits above the line, or below it near the top of the screen.
        let gap: CGFloat = 30
        let pillY = y > gap + 30 ? y - gap : y + gap
        let pillX = readoutX(y: pillY)

        ZStack {
            Canvas { context, _ in
                context.fill(Path(measured), with: .color(.guide.opacity(0.06)))
                context.fill(Path(CGRect(x: 0, y: y - 2, width: size.width, height: 4)), with: .color(.guide.opacity(0.18)))
                context.fill(Path(CGRect(x: 0, y: y - 0.5, width: size.width, height: 1)), with: .color(.guide))
            }

            Readout(reading: guide.reading)
                .position(x: pillX, y: pillY)
        }
        .allowsHitTesting(false)
    }

    /// Centred, unless that puts the reading under the Dynamic Island (or notch) at the top
    /// middle of the physical screen; then slid along the line to clear it.
    private func readoutX(y: CGFloat) -> CGFloat {
        let island = CGRect(x: screen.width / 2 - 70, y: 0, width: 140, height: 56)
        let half = orientation.isSideways ? CGSize(width: 20, height: 62) : CGSize(width: 62, height: 20)
        let candidates = [ruler.size.width / 2, 80, ruler.size.width - 80]
        return candidates.first { x in
            let p = orientation.screenPoint(CGPoint(x: x, y: y), screen: screen)
            let box = CGRect(x: p.x - half.width, y: p.y - half.height, width: half.width * 2, height: half.height * 2)
            return !box.intersects(island)
        } ?? candidates[0]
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

/// One step of calibration, kept to the top of the logical screen so the card can cover the rest.
private struct CalibrationPanel: View {
    let step: CalibrationStep
    let index: Int
    /// Sideways there's only a strip above the card, so lay it out in one row.
    let wide: Bool
    let save: () -> Void
    let skip: () -> Void
    let cancel: () -> Void

    var body: some View {
        let layout = wide ? AnyLayout(HStackLayout(spacing: 16)) : AnyLayout(VStackLayout(alignment: .leading, spacing: 12))
        layout {
            VStack(alignment: .leading, spacing: 3) {
                Text("\(step.edge.name) edge · \(index + 1) of \(CalibrationStep.all.count)")
                    .font(.system(size: 13, weight: .semibold, design: .rounded))
                    .foregroundStyle(Color.guide)
                Text(instruction)
                    .font(.system(size: 13, design: .rounded))
                    .foregroundStyle(.white.opacity(0.8))
                    .fixedSize(horizontal: false, vertical: true)
            }
            if wide { Spacer(minLength: 0) }
            HStack(spacing: 8) {
                Button("Cancel", action: cancel)
                    .buttonStyle(.bordered)
                if !wide { Spacer(minLength: 0) }
                Button("Skip", action: skip)
                    .buttonStyle(.bordered)
                Button(index + 1 == CalibrationStep.all.count ? "Save" : "Save edge", action: save)
                    .buttonStyle(.borderedProminent)
                    .tint(.guide)
                    .foregroundStyle(.black)
            }
            .tint(.white)
            .controlSize(.small)
        }
        .padding(12)
        .background(RoundedRectangle(cornerRadius: 16).fill(Color(white: 0.12)))
    }

    private var instruction: String {
        let card = step.length > 60 ? "a card's short end" : "a card's long side"
        let length = step.length.formatted(.number.precision(.fractionLength(2)))
        return "Lay \(card) flush with the yellow edge, then move the line to the card's far end (\(length) mm)."
    }
}

private struct Hint: View {
    var body: some View {
        VStack(spacing: 14) {
            row("arrow.down.to.line", "Measures up from the yellow edge")
            row("iphone.gen3", "Tip the phone to change which edge")
            row("plus.forwardslash.minus", "Volume buttons move the guide")
            row("hand.draw", "Drag to move it, double-tap to clear")
            row("lock", "Lock before putting things on it")
            row("slider.horizontal.3", "Touch and hold for settings")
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
