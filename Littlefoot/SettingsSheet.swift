import SwiftUI

struct SettingsSheet: View {
    @Bindable var model: MeasureModel
    @State private var knownLength = 85.60
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    LabeledContent("Phone", value: model.device.name)
                    LabeledContent("Pixel density", value: "\(Int(model.device.ppi)) ppi")
                } footer: {
                    if !model.device.isKnown {
                        Text("This model isn't in Littlefoot's table, so the scale and edges are estimates. Calibrate below.")
                    }
                }

                Section {
                    edge("Top", value: $model.bezel.top)
                    edge("Bottom", value: $model.bezel.bottom)
                    edge("Left", value: $model.bezel.left)
                    if model.bezel != model.device.defaultBezel {
                        Button("Reset to \(model.device.isKnown ? model.device.name : "estimated") values") {
                            model.resetBezel()
                        }
                    }
                } header: {
                    Text("Phone edge to screen")
                } footer: {
                    Text("Readings start at the outside of the phone, so these gaps are added to every measurement.")
                }

                Section {
                    if let guide = model.guide {
                        LabeledContent("Guide reads", value: format(guide.reading))
                        HStack {
                            Text("It should read")
                            Spacer()
                            TextField("mm", value: $knownLength, format: .number.precision(.fractionLength(0...2)))
                                .keyboardType(.decimalPad)
                                .multilineTextAlignment(.trailing)
                                .frame(width: 90)
                            Text("mm").foregroundStyle(.secondary)
                        }
                        Button("Adjust \(guide.origin == .top ? "top" : "bottom") edge to match") {
                            model.calibrate(knownLength: knownLength)
                        }
                        .disabled(abs(knownLength - guide.reading) < 0.005)
                    } else {
                        Text("Put something of known length against the top or bottom edge of the phone, pull a guide to its other end, and come back here.")
                            .foregroundStyle(.secondary)
                    }
                } header: {
                    Text("Calibrate")
                } footer: {
                    Text("A bank card is 85.60 × 53.98 mm.")
                }
            }
            .navigationTitle("Littlefoot")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button("Done") { dismiss() }
                }
            }
        }
    }

    private func edge(_ title: String, value: Binding<Double>) -> some View {
        Stepper(value: value, in: 0...10, step: 0.05) {
            LabeledContent(title, value: format(value.wrappedValue, digits: 2))
        }
    }

    private func format(_ mm: Double, digits: Int = 1) -> String {
        mm.formatted(.number.precision(.fractionLength(digits))) + " mm"
    }
}
