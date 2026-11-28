import SwiftUI

struct SettingsSheet: View {
    @Bindable var model: MeasureModel
    let startCalibration: () -> Void
    let showOnboarding: () -> Void
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    NavigationLink {
                        ShoeFinderView(model: model)
                    } label: {
                        Label("Find shoes", systemImage: "shoe.2")
                    }
                } footer: {
                    Text("Turns a measured foot into a shoe size and searches shops for it.")
                }

                if !model.saved.isEmpty {
                    Section {
                        ForEach($model.saved) { $item in
                            NavigationLink {
                                SavedMeasurementView(item: $item, model: model)
                            } label: {
                                HStack {
                                    VStack(alignment: .leading, spacing: 2) {
                                        Text(item.name)
                                        Text(item.date.formatted(.dateTime.day().month().year()))
                                            .font(.caption)
                                            .foregroundStyle(.secondary)
                                    }
                                    Spacer()
                                    VStack(alignment: .trailing, spacing: 2) {
                                        Text(format(item.reading, digits: 1))
                                            .monospacedDigit()
                                        Text("EU \(ShoeSize(footMM: item.reading).eu)")
                                            .font(.caption)
                                            .foregroundStyle(.secondary)
                                    }
                                }
                            }
                        }
                        .onDelete { model.saved.remove(atOffsets: $0) }
                    } header: {
                        Text("Saved measurements")
                    } footer: {
                        Text("Shown as dimmed lines on the ruler. Tap one for shoe sizes and to rename it, swipe to delete.")
                    }
                }

                Section {
                    Button("Calibrate with a bank card", action: startCalibration)
                } header: {
                    Text("Calibrate")
                } footer: {
                    Text("""
                        You need a bank card and something with a straight side, like a book or a wall. \
                        For each edge of the phone, push that edge against the book and lay the card on the \
                        screen with its end against the book too. Then move the line to the card's far end \
                        with the volume buttons, and save.
                        """)
                }

                Section {
                    ForEach(PhoneEdge.allCases, id: \.self) { edge in
                        Stepper(value: $model.bezel[edge], in: 0...10, step: 0.05) {
                            LabeledContent(edge.name, value: format(model.bezel[edge]))
                        }
                    }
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
                    Button("Show onboarding", action: showOnboarding)
                }

                Section {
                    LabeledContent("Phone", value: model.device.name)
                    LabeledContent("Pixel density", value: "\(Int(model.device.ppi)) ppi")
                } footer: {
                    if !model.device.isKnown {
                        Text("This model isn't in Littlefoot's table, so the scale and edges are estimates. Calibrate to fix the edges.")
                    }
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

    private func format(_ mm: Double, digits: Int = 2) -> String {
        mm.formatted(.number.precision(.fractionLength(digits))) + " mm"
    }
}
