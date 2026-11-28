import SwiftUI

// MARK: - Sizing and search

enum Season: String, CaseIterable, Identifiable {
    case summer, springAutumn, winter

    var id: Self { self }

    var name: String {
        switch self {
        case .summer: "Summer"
        case .springAutumn: "Spring and autumn"
        case .winter: "Winter"
        }
    }

    var symbol: String {
        switch self {
        case .summer: "sun.max"
        case .springAutumn: "leaf"
        case .winter: "snowflake"
        }
    }

    /// Norwegian, since the shops are.
    var searchTerms: String {
        switch self {
        case .summer: "sommersko"
        case .springAutumn: "vår høst sko"
        case .winter: "vintersko"
        }
    }
}

struct ShoeBrand: Identifiable, Hashable {
    let name: String
    let note: String
    var id: String { name }

    static let all = [
        ShoeBrand(name: "Vivobarefoot", note: "Barefoot · UK"),
        ShoeBrand(name: "Be Lenka", note: "Barefoot · Slovakia"),
        ShoeBrand(name: "Froddo", note: "Barefoot range · Croatia"),
        ShoeBrand(name: "Bundgaard", note: "Denmark"),
        ShoeBrand(name: "Kavat", note: "Sweden"),
        ShoeBrand(name: "Viking", note: "Norway"),
        ShoeBrand(name: "Reima", note: "Finland"),
    ]
}

/// Shoe size from foot length. Kids' shoes want growing room in front of the toes; Vivobarefoot
/// asks for 6–14 mm, and 12 mm is a common rule for children. EU sizes count Paris points
/// (2/3 cm) of the shoe's length, so EU ≈ inner length in cm × 1.5. Brands differ, so the inner
/// length is the number to check against each size chart.
struct ShoeSize {
    static let growingRoom = 12.0

    let footMM: Double

    var innerLengthMM: Double { footMM + Self.growingRoom }
    var eu: Int { Int((innerLengthMM / 10 * 1.5).rounded()) }

    func searchURL(brands: [String], season: Season) -> URL {
        let brandPart = brands.count == 1 ? brands[0] : "(" + brands.joined(separator: " OR ") + ")"
        let query = "\(brandPart) barnesko str \(eu) \(season.searchTerms)"
        var components = URLComponents(string: "https://www.google.com/search")!
        // udm=28 is Google's Shopping tab.
        components.queryItems = [URLQueryItem(name: "udm", value: "28"), URLQueryItem(name: "q", value: query)]
        return components.url!
    }
}

/// The wizard's answers. Season and brands are remembered between searches.
@Observable
final class ShoeSearch {
    var footMM: Double?
    var footName = ""
    var season: Season {
        didSet { UserDefaults.standard.set(season.rawValue, forKey: "shoeSeason") }
    }
    var brands: Set<String> {
        didSet { UserDefaults.standard.set(Array(brands), forKey: "shoeBrands") }
    }

    init() {
        let defaults = UserDefaults.standard
        season = defaults.string(forKey: "shoeSeason").flatMap(Season.init(rawValue:)) ?? .springAutumn
        brands = Set(defaults.stringArray(forKey: "shoeBrands") ?? ["Vivobarefoot"])
    }

    /// Picked brands, in list order.
    var orderedBrands: [String] {
        ShoeBrand.all.map(\.name).filter(brands.contains)
    }
}

// MARK: - Step 1: which foot

/// Shop for shoes from a measured foot: pick the foot, the season and brands, then search.
struct ShoeFinderView: View {
    let model: MeasureModel
    @State private var search = ShoeSearch()

    private struct Foot: Identifiable {
        let id: String
        let name: String
        let mm: Double
        let detail: String
    }

    private var feet: [Foot] {
        var feet = model.saved.sorted { $0.date > $1.date }.map { item in
            Foot(id: item.id.uuidString, name: item.name, mm: item.reading,
                 detail: item.date.formatted(.dateTime.day().month().year()))
        }
        if let guide = model.guide, model.calibrationStep == nil {
            feet.insert(Foot(id: "guide", name: "The guide that's out now", mm: guide.reading, detail: "Not saved"), at: 0)
        }
        return feet
    }

    var body: some View {
        let feet = feet
        List {
            if feet.isEmpty {
                Section {
                    Text("Measure a foot first: put the heel against the zero edge, move the guide to the tip of the longest toe, and save it with the bookmark.")
                        .foregroundStyle(.secondary)
                }
            } else {
                Section {
                    ForEach(feet) { foot in
                        Button {
                            search.footMM = foot.mm
                            search.footName = foot.name
                        } label: {
                            HStack {
                                VStack(alignment: .leading, spacing: 2) {
                                    Text(foot.name).foregroundStyle(.primary)
                                    Text(foot.detail).font(.caption).foregroundStyle(.secondary)
                                }
                                Spacer()
                                Text(mm(foot.mm)).monospacedDigit().foregroundStyle(.secondary)
                                Image(systemName: "checkmark")
                                    .foregroundStyle(Color.accentColor)
                                    .opacity(search.footMM == foot.mm && search.footName == foot.name ? 1 : 0)
                            }
                        }
                    }
                } header: {
                    Text("Which foot?")
                } footer: {
                    Text("Feet are rarely the same length. Go by the longer one.")
                }
            }
        }
        .navigationTitle("Find shoes")
        .toolbar {
            ToolbarItem(placement: .confirmationAction) {
                NavigationLink("Next") { SeasonStep(search: search) }
                    .disabled(search.footMM == nil)
            }
        }
        .onAppear {
            // Start from the longest foot.
            if search.footMM == nil, let longest = feet.max(by: { $0.mm < $1.mm }) {
                search.footMM = longest.mm
                search.footName = longest.name
            }
        }
    }
}

// MARK: - Step 2: season

private struct SeasonStep: View {
    let search: ShoeSearch
    @State private var next = false

    var body: some View {
        List {
            Section("Which season?") {
                ForEach(Season.allCases) { season in
                    Button {
                        search.season = season
                        next = true
                    } label: {
                        HStack {
                            Label(season.name, systemImage: season.symbol)
                                .foregroundStyle(.primary)
                            Spacer()
                            Image(systemName: "checkmark")
                                .foregroundStyle(Color.accentColor)
                                .opacity(search.season == season ? 1 : 0)
                        }
                    }
                }
            }
        }
        .navigationTitle("Season")
        .navigationDestination(isPresented: $next) { BrandStep(search: search) }
    }
}

// MARK: - Step 3: brands

private struct BrandStep: View {
    let search: ShoeSearch

    var body: some View {
        List {
            Section {
                ForEach(ShoeBrand.all) { brand in
                    Button {
                        if search.brands.contains(brand.name) {
                            search.brands.remove(brand.name)
                        } else {
                            search.brands.insert(brand.name)
                        }
                    } label: {
                        HStack {
                            VStack(alignment: .leading, spacing: 2) {
                                Text(brand.name).foregroundStyle(.primary)
                                Text(brand.note).font(.caption).foregroundStyle(.secondary)
                            }
                            Spacer()
                            Image(systemName: search.brands.contains(brand.name) ? "checkmark.circle.fill" : "circle")
                                .foregroundStyle(search.brands.contains(brand.name) ? Color.accentColor : .secondary)
                                .font(.title3)
                        }
                    }
                }
            } header: {
                Text("Which brands?")
            }
        }
        .navigationTitle("Brands")
        .toolbar {
            ToolbarItem(placement: .confirmationAction) {
                NavigationLink("Show") { ShoeResults(search: search) }
                    .disabled(search.brands.isEmpty)
            }
        }
    }
}

// MARK: - Step 4: size and searches

private struct ShoeResults: View {
    let search: ShoeSearch
    @Environment(\.openURL) private var openURL

    var body: some View {
        let size = ShoeSize(footMM: search.footMM ?? 0)
        let brands = search.orderedBrands
        List {
            Section {
                LabeledContent(search.footName, value: mm(size.footMM))
                LabeledContent("Inner length to look for", value: "about \(mm(size.innerLengthMM))")
                LabeledContent("EU size") {
                    Text("\(size.eu)")
                        .font(.title2.weight(.semibold))
                        .monospacedDigit()
                        .foregroundStyle(.primary)
                }
            } footer: {
                Text("That's the foot plus \(Int(ShoeSize.growingRoom)) mm to grow into. Sizes differ between brands, so check the inner length on each brand's size chart. Vivobarefoot asks for 6–14 mm of room in front of the toes.")
            }

            Section {
                if brands.count > 1 {
                    searchRow(title: "All \(brands.count) brands", brands: brands, size: size)
                }
                ForEach(brands, id: \.self) { brand in
                    searchRow(title: brand, brands: [brand], size: size)
                }
            } header: {
                Text("\(search.season.name) shoes, size \(size.eu)")
            } footer: {
                Text("Opens a shopping search in Safari.")
            }
        }
        .navigationTitle("Shoes")
    }

    private func searchRow(title: String, brands: [String], size: ShoeSize) -> some View {
        Button {
            openURL(size.searchURL(brands: brands, season: search.season))
        } label: {
            HStack {
                Text(title).foregroundStyle(.primary)
                Spacer()
                Image(systemName: "arrow.up.right.square")
                    .foregroundStyle(Color.accentColor)
            }
        }
    }
}

private func mm(_ value: Double) -> String {
    value.formatted(.number.precision(.fractionLength(1))) + " mm"
}
