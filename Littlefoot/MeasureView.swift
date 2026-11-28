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
    /// The reading being named, while the save prompt is up.
    @State private var savingReading: Double?
    @State private var savingName = ""
    @AppStorage("hasSeenOnboarding") private var hasSeenOnboarding = false
    @State private var showsOnboarding = false
    @Environment(\.scenePhase) private var scenePhase

    var body: some View {
        GeometryReader { geo in
            let orientation = model.orientation
            let logical = orientation.logicalSize(geo.size)
            // While locked, only the lock badge (a subview) takes touches. While calibrating, only
            // the panel's buttons do: a card lies on the screen and the volume buttons move the line.
            let gestures: GestureMask = model.touchLocked || model.calibrationStep != nil ? .subviews : .all

            ZStack {
                Color.black

                LogicalScreen(
                    model: model,
                    screen: geo.size,
                    showsUnlockHint: showsUnlockHint
                ) { reading in
                    savingName = ""
                    savingReading = reading
                }
                .frame(width: logical.width, height: logical.height)
                .rotationEffect(.degrees(orientation.degrees))
                .frame(width: geo.size.width, height: geo.size.height)
                .id(orientation.down)
                .transition(.opacity)

                // Off the left edge: it only has to be in the window, and even at 1% opacity
                // its knob shows faintly against black.
                VolumeButtonHost(buttons: buttons)
                    .frame(width: 100, height: 30)
                    .position(x: -200, y: geo.size.height / 2)
                    .allowsHitTesting(false)
            }
            .contentShape(Rectangle())
            .gesture(
                DragGesture(minimumDistance: 4)
                    .onChanged { model.dragChanged(start: $0.startLocation, location: $0.location) }
                    .onEnded { _ in model.dragEnded() },
                including: gestures
            )
            .simultaneousGesture(TapGesture(count: 2).onEnded { model.clearGuide() }, including: gestures)
            .simultaneousGesture(LongPressGesture(minimumDuration: 0.6).onEnded { _ in showsSettings = true }, including: gestures)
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
        .alert("Save measurement", isPresented: Binding(
            get: { savingReading != nil },
            set: { if !$0 { savingReading = nil } }
        )) {
            TextField("Name, like Left foot", text: $savingName)
            Button("Save") {
                if let savingReading { model.saveMeasurement(name: savingName, reading: savingReading) }
            }
            Button("Cancel", role: .cancel) {}
        } message: {
            if let savingReading {
                Text("\(savingReading.formatted(.number.precision(.fractionLength(1)))) mm stays on the ruler as a dimmed line. Change or delete it in settings.")
            }
        }
        .sheet(isPresented: $showsSettings) {
            SettingsSheet(model: model) {
                showsSettings = false
                model.startCalibration()
            } showOnboarding: {
                showsSettings = false
                showsOnboarding = true
            }
            .presentationDetents([.large])
        }
        .fullScreenCover(isPresented: $showsOnboarding) {
            OnboardingView(pointsPerMM: model.device.pointsPerMM, bezel: model.bezel) {
                hasSeenOnboarding = true
                showsOnboarding = false
            }
        }
        .onAppear {
            if !hasSeenOnboarding { showsOnboarding = true }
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
    let onSave: (Double) -> Void

    var body: some View {
        let ruler = model.ruler
        let orientation = model.orientation
        // Points of logical top that sit under the Island when the phone is upright.
        let topInset: CGFloat = orientation.physical(.top) == .top ? 60 : 12

        ZStack {
            GridLayer(ruler: ruler)
                .equatable()

            if model.calibrationStep == nil {
                SavedLayer(saved: model.saved, bezel: model.bezel, pointsPerMM: ruler.pointsPerMM,
                           orientation: orientation, screen: screen)
            }

            if let guide = model.guide {
                let canSave = !model.touchLocked && model.calibrationStep == nil
                GuideLayer(guide: guide, ruler: ruler, orientation: orientation, screen: screen,
                           onSave: canSave ? { onSave(guide.reading) } : nil)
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
                LockBadge(locked: model.touchLocked, showsHint: showsUnlockHint, orientation: orientation) {
                    model.setTouchLocked(true)
                } unlock: {
                    model.setTouchLocked(false)
                }
                // Lock at (width - 44, 72), with its track hanging below.
                .position(x: ruler.size.width - 124, y: 52 + LockBadge.height / 2)
            }
        }
    }
}

/// Tap to lock touches. To unlock, slide the lock down its track: something resting on the
/// screen can't do that by accident, and the track stays visible beside your finger.
private struct LockBadge: View {
    let locked: Bool
    let showsHint: Bool
    let orientation: Orientation
    let lock: () -> Void
    let unlock: () -> Void
    /// How far the lock has been pulled down its track.
    @State private var pull: CGFloat = 0

    static let travel: CGFloat = 90
    static let height: CGFloat = travel + 40

    var body: some View {
        let travel = Self.travel
        let atEnd = pull >= travel
        HStack(alignment: .top, spacing: 10) {
            if locked && showsHint {
                Text("Slide down to unlock")
                    .font(.system(size: 13, weight: .medium, design: .rounded))
                    .foregroundStyle(.white.opacity(0.8))
                    .frame(height: 40)
                    .transition(.opacity.combined(with: .move(edge: .trailing)))
            }
            ZStack(alignment: .top) {
                if locked {
                    Capsule()
                        .fill(.white.opacity(0.08))
                        .overlay(alignment: .top) {
                            Capsule()
                                .fill(Color.guide.opacity(0.25))
                                .frame(height: 40 + pull)
                        }
                        .overlay(alignment: .bottom) {
                            Image(systemName: "lock.open")
                                .font(.system(size: 13, weight: .semibold))
                                .foregroundStyle(atEnd ? Color.guide : .white.opacity(0.4))
                                .frame(width: 40, height: 40)
                        }
                        .transition(.opacity)
                }
                Image(systemName: locked ? "lock.fill" : "lock.open")
                    .font(.system(size: 15, weight: .semibold))
                    .foregroundStyle(locked ? .black : .white.opacity(0.55))
                    .frame(width: 40, height: 40)
                    .background(Circle().fill(locked ? Color.guide : .white.opacity(0.1)))
                    .scaleEffect(locked && showsHint ? 1.12 : 1)
                    .contentShape(Circle().inset(by: -10))
                    .offset(y: pull)
                    .onTapGesture { if !locked { lock() } }
                    .gesture(
                        // Measured on the screen and turned into the logical frame, so "down"
                        // follows the zero edge.
                        DragGesture(minimumDistance: 0, coordinateSpace: .global)
                            .onChanged { value in
                                pull = min(max(0, orientation.logicalVector(value.translation).height), travel)
                            }
                            .onEnded { _ in
                                if pull >= travel { unlock() }
                                withAnimation(.snappy(duration: 0.25)) { pull = 0 }
                            },
                        including: locked ? .all : .none
                    )
            }
            .frame(width: 40, height: Self.height, alignment: .top)
            .sensoryFeedback(.impact(weight: .light), trigger: atEnd) { _, reached in reached }
        }
        .animation(.snappy(duration: 0.2), value: showsHint)
        .animation(.easeOut(duration: 0.2), value: locked)
        .frame(width: 200, height: Self.height, alignment: .topTrailing)
    }
}

/// The guide line, a tint over what it measures (down to the zero edge), and its reading.
private struct GuideLayer: View {
    let guide: Guide
    let ruler: Ruler
    let orientation: Orientation
    let screen: CGSize
    /// Shows a save button beside the reading.
    let onSave: (() -> Void)?

    var body: some View {
        let size = ruler.size
        let y = ruler.y(forMM: guide.reading)
        let measured = CGRect(x: 0, y: y, width: size.width, height: size.height - y)
        let readout = readoutPosition(lineY: y)

        ZStack {
            Canvas { context, _ in
                context.fill(Path(measured), with: .color(.guide.opacity(0.06)))
                context.fill(Path(CGRect(x: 0, y: y - 2, width: size.width, height: 4)), with: .color(.guide.opacity(0.18)))
                context.fill(Path(CGRect(x: 0, y: y - 0.5, width: size.width, height: 1)), with: .color(.guide))
            }
            .allowsHitTesting(false)

            HStack(spacing: 8) {
                Readout(reading: guide.reading)
                    .allowsHitTesting(false)
                if let onSave {
                    Button(action: onSave) {
                        Image(systemName: "bookmark")
                            .font(.system(size: 14, weight: .semibold))
                            .foregroundStyle(Color.guide)
                            .frame(width: 34, height: 34)
                            .background(Circle().fill(.black.opacity(0.7)))
                            .overlay(Circle().stroke(Color.guide.opacity(0.6), lineWidth: 1))
                            .contentShape(Circle().inset(by: -6))
                    }
                    .buttonStyle(.plain)
                    .transition(.opacity)
                }
            }
            .position(readout)
        }
    }

    /// Above the line and centred if that's clear of the Dynamic Island (or notch) at the top
    /// middle of the physical screen. Otherwise below the line, then off to either side.
    private func readoutPosition(lineY y: CGFloat) -> CGPoint {
        let gap: CGFloat = 30
        let w = ruler.size.width
        let island = CGRect(x: screen.width / 2 - 70, y: 0, width: 140, height: 56)
        let halfWidth: CGFloat = onSave == nil ? 62 : 85
        let half = orientation.isSideways ? CGSize(width: 20, height: halfWidth) : CGSize(width: halfWidth, height: 20)
        let above = y - gap, below = y + gap
        // Further off the line is a last resort, for when the Island leaves no room beside it.
        let ys = [above, below, y + gap + 50, y - gap - 50].filter { $0 > 24 && $0 < ruler.size.height - 24 }
        let candidates = ys.map { CGPoint(x: w / 2, y: $0) }
            + ys.flatMap { [CGPoint(x: halfWidth + 12, y: $0), CGPoint(x: w - halfWidth - 12, y: $0)] }
        return candidates.first { c in
            let p = orientation.screenPoint(c, screen: screen)
            return !CGRect(x: p.x - half.width, y: p.y - half.height, width: half.width * 2, height: half.height * 2)
                .intersects(island)
        } ?? CGPoint(x: w / 2, y: ys.first ?? below)
    }
}

/// Saved measurements, as dimmed dashed lines where they were measured: from the edge each was
/// saved from, whichever edge is zero now. One from a different side runs across the screen the
/// other way. Labels alternate ends so lines close together don't print over each other.
private struct SavedLayer: View {
    let saved: [SavedMeasurement]
    let bezel: Bezel
    let pointsPerMM: Double
    let orientation: Orientation
    let screen: CGSize

    var body: some View {
        Canvas { context, size in
            for (index, item) in saved.enumerated() {
                // The line in the frame it was measured in, then onto this one.
                let own = Orientation(down: item.edge)
                let ruler = Ruler(pointsPerMM: pointsPerMM, size: own.logicalSize(screen), bezel: own.logicalBezel(bezel))
                guard ruler.readingRange.contains(item.reading) else { continue }
                let y = ruler.y(forMM: item.reading)
                let a = orientation.logicalPoint(own.screenPoint(CGPoint(x: 0, y: y), screen: screen), screen: screen)
                let b = orientation.logicalPoint(own.screenPoint(CGPoint(x: ruler.size.width, y: y), screen: screen), screen: screen)

                var line = Path()
                line.move(to: a)
                line.addLine(to: b)
                context.stroke(line, with: .color(.white.opacity(0.4)), style: StrokeStyle(lineWidth: 1, dash: [6, 4]))

                let value = item.reading.formatted(.number.precision(.fractionLength(1)))
                let label = Text("\(item.name)  \(value) mm")
                    .font(.system(size: 11, weight: .medium, design: .rounded))
                    .foregroundStyle(.white.opacity(0.6))
                let even = index.isMultiple(of: 2)

                if abs(a.y - b.y) < 1 {
                    // Across the screen.
                    let ly = a.y
                    if even {
                        // Keep clear of the lock in the top corner.
                        let right = ly < 72 + LockBadge.height ? size.width - 76 : size.width - 12
                        context.draw(label, at: CGPoint(x: right, y: ly - 3), anchor: .bottomTrailing)
                    } else {
                        context.draw(label, at: CGPoint(x: 48, y: ly - 3), anchor: .bottomLeading)
                    }
                } else {
                    // Up the screen: label along the line, reading bottom to top.
                    var layer = context
                    layer.translateBy(x: a.x - 3, y: even ? size.height - 40 : size.height / 2)
                    layer.rotate(by: .degrees(-90))
                    layer.draw(label, at: .zero, anchor: .bottomLeading)
                }
            }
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
            row("iphone.gen3", "No guide out? Tip to change it")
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
