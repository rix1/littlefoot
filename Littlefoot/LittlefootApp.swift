import SwiftUI

@main
struct LittlefootApp: App {
    init() {
        // Log lines reach `devicectl --console` straight away instead of in buffered chunks.
        setvbuf(stdout, nil, _IONBF, 0)
    }

    var body: some Scene {
        WindowGroup {
            MeasureView()
        }
    }
}
