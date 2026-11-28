import AppIntents

/// Lets the Action button (Settings → Action Button → Shortcut → Littlefoot) lock and unlock touches.
struct ToggleTouchLockIntent: AppIntent {
    static var title: LocalizedStringResource = "Toggle Touch Lock"
    static var description = IntentDescription("Locks or unlocks the Littlefoot screen, so things can rest on it without moving the guide.")

    @MainActor
    func perform() async throws -> some IntentResult {
        let model = MeasureModel.shared
        model.setTouchLocked(!model.touchLocked)
        return .result()
    }
}

struct LittlefootShortcuts: AppShortcutsProvider {
    static var appShortcuts: [AppShortcut] {
        AppShortcut(
            intent: ToggleTouchLockIntent(),
            phrases: ["Toggle touch lock in \(.applicationName)", "Lock \(.applicationName)"],
            shortTitle: "Touch Lock",
            systemImageName: "lock"
        )
    }
}
