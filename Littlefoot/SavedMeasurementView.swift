import SwiftUI

/// One saved measurement: its name, the shoe sizes around it and how each would fit, and tips for
/// measuring again.
struct SavedMeasurementView: View {
    @Binding var item: SavedMeasurement
    let model: MeasureModel
    @State private var season = ShoeSearch.rememberedSeason

    var body: some View {
        let size = ShoeSize(footMM: item.reading, season: season)
        Form {
            Section {
                TextField("Name", text: $item.name)
                LabeledContent("Foot", value: mm(item.reading))
                LabeledContent("Measured",
                               value: "\(item.date.formatted(.dateTime.day().month().year())) · from the \(item.edge.name.lowercased()) edge")
            }

            Section {
                Picker("Season", selection: $season) {
                    ForEach(Season.allCases) { Text($0.shortName) }
                }
                .pickerStyle(.segmented)
                .listRowBackground(Color.clear)
                .listRowInsets(EdgeInsets())

                ForEach(max(15, size.eu - 2)...(size.eu + 1), id: \.self) { eu in
                    let room = size.room(eu: eu)
                    let fit = size.fit(room: room)
                    HStack(spacing: 14) {
                        Text("EU \(eu)")
                            .font(.body.weight(.semibold))
                            .monospacedDigit()
                            .frame(width: 58, alignment: .leading)
                        VStack(alignment: .leading, spacing: 2) {
                            Text(fit.text)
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
                    .opacity(fit.fits ? 1 : 0.5)
                }
            } header: {
                Text("Shoe sizes")
            } footer: {
                Text("Insole lengths are typical for each size; brands differ by up to a size, so check the insole length on the brand's own chart. \(size.isWinter ? "Winter boots want about 12–21 mm of room for wool socks; much more lets the foot get cold." : "Aim for 10–18 mm of room.")")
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
                    ShoeFinderForFoot(item: item, season: season)
                } label: {
                    Label("Find \(season.name.lowercased()) shoes for this foot", systemImage: "shoe.2")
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
