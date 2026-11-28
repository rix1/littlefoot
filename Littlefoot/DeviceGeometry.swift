import UIKit

/// What the app knows about this phone's screen and body.
struct DeviceGeometry {
    let modelIdentifier: String
    let name: String
    let ppi: Double
    /// False when the model isn't in the table and the numbers are estimates.
    let isKnown: Bool
    let pointsPerMM: Double
    let defaultBezel: Bezel

    /// Apple's published pixel density and body size (portrait height × width, mm).
    private struct Spec {
        let name: String
        let ppi: Double
        let height: Double
        let width: Double
    }

    /// iPhones whose screen sits centred in the body. The SE models are left out: their home
    /// button pushes the screen off centre, so they fall back to estimates and calibration.
    private static let specs: [String: Spec] = [
        "iPhone13,1": Spec(name: "iPhone 12 mini", ppi: 476, height: 131.5, width: 64.2),
        "iPhone13,2": Spec(name: "iPhone 12", ppi: 460, height: 146.7, width: 71.5),
        "iPhone13,3": Spec(name: "iPhone 12 Pro", ppi: 460, height: 146.7, width: 71.5),
        "iPhone13,4": Spec(name: "iPhone 12 Pro Max", ppi: 458, height: 160.8, width: 78.1),
        "iPhone14,4": Spec(name: "iPhone 13 mini", ppi: 476, height: 131.5, width: 64.2),
        "iPhone14,5": Spec(name: "iPhone 13", ppi: 460, height: 146.7, width: 71.5),
        "iPhone14,2": Spec(name: "iPhone 13 Pro", ppi: 460, height: 146.7, width: 71.5),
        "iPhone14,3": Spec(name: "iPhone 13 Pro Max", ppi: 458, height: 160.8, width: 78.1),
        "iPhone14,7": Spec(name: "iPhone 14", ppi: 460, height: 146.7, width: 71.5),
        "iPhone14,8": Spec(name: "iPhone 14 Plus", ppi: 458, height: 160.8, width: 78.1),
        "iPhone15,2": Spec(name: "iPhone 14 Pro", ppi: 460, height: 147.5, width: 71.5),
        "iPhone15,3": Spec(name: "iPhone 14 Pro Max", ppi: 460, height: 160.7, width: 77.6),
        "iPhone15,4": Spec(name: "iPhone 15", ppi: 460, height: 147.6, width: 71.6),
        "iPhone15,5": Spec(name: "iPhone 15 Plus", ppi: 460, height: 160.9, width: 77.8),
        "iPhone16,1": Spec(name: "iPhone 15 Pro", ppi: 460, height: 146.6, width: 70.6),
        "iPhone16,2": Spec(name: "iPhone 15 Pro Max", ppi: 460, height: 159.9, width: 76.7),
        "iPhone17,1": Spec(name: "iPhone 16 Pro", ppi: 460, height: 149.6, width: 71.5),
        "iPhone17,2": Spec(name: "iPhone 16 Pro Max", ppi: 460, height: 163.0, width: 77.6),
        "iPhone17,3": Spec(name: "iPhone 16", ppi: 460, height: 147.6, width: 71.6),
        "iPhone17,4": Spec(name: "iPhone 16 Plus", ppi: 460, height: 160.9, width: 77.8),
        "iPhone17,5": Spec(name: "iPhone 16e", ppi: 460, height: 146.7, width: 71.5),
        "iPhone18,1": Spec(name: "iPhone 17 Pro", ppi: 460, height: 150.0, width: 71.9),
        "iPhone18,2": Spec(name: "iPhone 17 Pro Max", ppi: 460, height: 163.4, width: 78.0),
        "iPhone18,3": Spec(name: "iPhone 17", ppi: 460, height: 149.6, width: 71.5),
        "iPhone18,4": Spec(name: "iPhone Air", ppi: 460, height: 156.2, width: 74.7),
    ]

    static func current() -> DeviceGeometry {
        let screen = (UIApplication.shared.connectedScenes.first as? UIWindowScene)?.screen ?? UIScreen.main
        return DeviceGeometry(
            modelIdentifier: modelIdentifier(),
            nativePixels: screen.nativeBounds.size,
            nativeScale: Double(screen.nativeScale)
        )
    }

    init(modelIdentifier: String, nativePixels: CGSize, nativeScale: Double) {
        self.modelIdentifier = modelIdentifier
        let spec = Self.specs[modelIdentifier]
        isKnown = spec != nil
        name = spec?.name ?? "Unknown iPhone (\(modelIdentifier))"
        // Recent iPhones are 460 ppi at 3×; older 2× ones are 326.
        ppi = spec?.ppi ?? (nativeScale >= 3 ? 460 : 326)
        // A point covers `nativeScale` physical pixels.
        pointsPerMM = ppi / 25.4 / nativeScale

        // nativeBounds is in portrait pixels: width is the short side.
        let screenHeightMM = Double(max(nativePixels.width, nativePixels.height)) / ppi * 25.4
        let screenWidthMM = Double(min(nativePixels.width, nativePixels.height)) / ppi * 25.4
        if let spec {
            let vertical = (spec.height - screenHeightMM) / 2
            let horizontal = (spec.width - screenWidthMM) / 2
            defaultBezel = Bezel(top: vertical, bottom: vertical, left: horizontal, right: horizontal)
        } else {
            defaultBezel = Bezel(top: 2.4, bottom: 2.4, left: 2.4, right: 2.4)
        }
    }

    private static func modelIdentifier() -> String {
        #if targetEnvironment(simulator)
        return ProcessInfo.processInfo.environment["SIMULATOR_MODEL_IDENTIFIER"] ?? "Simulator"
        #else
        var info = utsname()
        uname(&info)
        return withUnsafeBytes(of: &info.machine) { bytes in
            String(decoding: bytes.prefix(while: { $0 != 0 }), as: UTF8.self)
        }
        #endif
    }
}
