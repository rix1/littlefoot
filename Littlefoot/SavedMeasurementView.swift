import SwiftUI

/// One saved measurement: its name, the shoe sizes around it and how each would fit, and tips for
/// measuring again.
struct SavedMeasurementView: View {
    @Binding var item: SavedMeasurement
    let model: MeasureModel

    var body: some View {
        let size = ShoeSize(footMM: item.reading)
        Form {
            Section {
                TextField("Name", text: $item.name)
                LabeledContent("Foot", value: mm(item.reading))
                LabeledContent("Measured",
                               value: "\(item.date.formatted(.dateTime.day().month().year())) · from the \(item.edge.name.lowercased()) edge")
            }

            Section {
                ForEach(max(15, size.eu - 2)...(size.eu + 1), id: \.self) { eu in
                    let room = size.room(eu: eu)
                    HStack(spacing: 14) {
                        Text("EU \(eu)")
                            .font(.body.weight(.semibold))
                            .monospacedDigit()
                            .frame(width: 58, alignment: .leading)
                        VStack(alignment: .leading, spacing: 2) {
                            Text(ShoeSize.fit(room: room))
                            Text(room < 0
                                 ? "About \(mm(-room)) shorter than the foot"
                                 : "About \(mm(ShoeSize.insole(eu: eu))) inside, \(mm(room)) of room")
                                .font(.caption)
                                .foregroundStyle(.secondary)
                        }
                        Spacer()
                        if eu == size.eu {
                            Image(systemName: "star.fill")
                                .foregroundStyle(Color.accentColor)
                        }
                    }
                    .opacity(room < 6 || room >= 22 ? 0.5 : 1)
                }
            } header: {
                Text("Shoe sizes")
            } footer: {
                Text("Insole lengths are typical for each size; brands differ by up to a size, so check the insole length on the brand's own chart. Aim for 10–17 mm of room, and a little more for winter boots worn with wool socks.")
            }

            Section {
                tip("figure.stand", "Measure standing, with full weight on the foot. Sitting can read a few millimetres short.")
                tip("sunset", "Measure later in the day, when feet are at their longest.")
                tip("hand.point.up", "Go to the longest toe, which isn't always the big toe.")
                tip("figure.walk", "Measure both feet and buy for the longer one.")
            } header: {
                Text("Measuring")
            }

            Section {
                NavigationLink {
                    ShoeFinderView(model: model, preselected: item)
                } label: {
                    Label("Find shoes for this foot", systemImage: "shoe.2")
                }
            }
        }
        .navigationTitle(item.name)
        .navigationBarTitleDisplayMode(.inline)
    }

    private func tip(_ symbol: String, _ text: String) -> some View {
        Label {
            Text(text).font(.subheadline)
        } icon: {
            Image(systemName: symbol).foregroundStyle(.secondary)
        }
    }

    private func mm(_ value: Double) -> String {
        value.formatted(.number.precision(.fractionLength(1))) + " mm"
    }
}
