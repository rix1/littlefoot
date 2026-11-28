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

    var shortName: String { self == .springAutumn ? "Spring/autumn" : name }

    var symbol: String {
        switch self {
        case .summer: "sun.max"
        case .springAutumn: "leaf"
        case .winter: "snowflake"
        }
    }

    /// What to look for, for the agent prompt.
    var description: String {
        switch self {
        case .summer: "summer shoes or sandals"
        case .springAutumn: "spring and autumn shoes for wet weather (water-resistant)"
        case .winter: "insulated, waterproof winter boots"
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

/// Shoe size from foot length. Kids' shoes want room in front of the toes to grow into;
/// Vivobarefoot asks for 6–14 mm, and 12 mm is a common rule for children. Winter boots want a
/// few millimetres more for thick socks: fitting guides mostly say about 15 mm, and warn that much
/// more lets the foot get cold.
///
/// EU sizes count Paris points (2/3 cm) of the shoe's last, which runs about 10 mm longer than the
/// insole: Hugo Boss's kids' chart has 13.0, 13.6 and 14.3 cm insoles for EU 21, 22 and 23. So
/// an EU size's insole is size / 1.5 cm less 10 mm. (Taking the insole as size / 1.5, as an
/// earlier version did, suggests shoes about a size and a half too small.) Brands differ by up to
/// a size, so the insole length is the number to check against each brand's chart.
struct ShoeSize {
    let footMM: Double
    var season: Season = .springAutumn

    var isWinter: Bool { season == .winter }

    /// Room to aim for in front of the toes.
    var growingRoom: Double { isWinter ? 15 : 12 }

    /// Room that still fits well: Vivobarefoot's range, or a winter boot's.
    var goodRoom: ClosedRange<Double> { isWinter ? 12...21 : 6...14 }

    /// What to look for inside the shoe.
    var innerLengthMM: Double { footMM + growingRoom }

    /// The smallest size that leaves the growing room (within half a millimetre).
    var eu: Int {
        Int((((innerLengthMM - 0.5) + 10) / 10 * 1.5).rounded(.up))
    }

    /// Roughly how long the insole of an EU size is, in mm.
    static func insole(eu: Int) -> Double {
        Double(eu) / 1.5 * 10 - 10
    }

    /// Room in front of the toes in an EU size.
    func room(eu: Int) -> Double {
        Self.insole(eu: eu) - footMM
    }

    /// How a size with this much toe room fits.
    func fit(room: Double) -> Fit {
        if isWinter {
            switch room {
            case ..<9: .tooSmall("Too small with thick socks")
            case ..<12: .ok("Snug: tight with wool socks")
            case ..<22: .ok("Good fit, with room for socks and growing")
            case ..<25: .ok("Roomy: may feel cold and loose at first")
            default: .tooBig("Too big")
            }
        } else {
            switch room {
            case ..<6: .tooSmall("Too small")
            case ..<10: .ok("Snug: fits now, outgrown soon")
            case ..<19: .ok("Good fit, with room to grow")
            case ..<23: .ok("Roomy: lots to grow into")
            default: .tooBig("Too big")
            }
        }
    }

    enum Fit {
        case tooSmall(String), ok(String), tooBig(String)

        var text: String {
            switch self { case .tooSmall(let t), .ok(let t), .tooBig(let t): t }
        }

        var fits: Bool { if case .ok = self { true } else { false } }
    }

    /// New: Google's Shopping tab. Second hand: Finn.no and Tise, the Norwegian marketplaces.
    func searchURL(brands: [String], season: Season, secondHand: Bool) -> URL {
        let brandPart = brands.count == 1 ? brands[0] : "(" + brands.joined(separator: " OR ") + ")"
        var components = URLComponents(string: "https://www.google.com/search")!
        if secondHand {
            let query = "\(brandPart) str \(eu) \(season.searchTerms) (site:finn.no OR site:tise.com)"
            components.queryItems = [URLQueryItem(name: "q", value: query)]
        } else {
            let query = "\(brandPart) barnesko str \(eu) \(season.searchTerms)"
            // udm=28 is Google's Shopping tab.
            components.queryItems = [URLQueryItem(name: "udm", value: "28"), URLQueryItem(name: "q", value: query)]
        }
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
    var secondHand: Bool {
        didSet { UserDefaults.standard.set(secondHand, forKey: "shoeSecondHand") }
    }
    var mode: Mode {
        didSet { UserDefaults.standard.set(mode.rawValue, forKey: "shoeMode") }
    }

    enum Mode: String, CaseIterable {
        case search, agent

        var name: String { self == .search ? "Search shops" : "Ask an agent" }
    }

    /// The season picked last time.
    static var rememberedSeason: Season {
        UserDefaults.standard.string(forKey: "shoeSeason").flatMap(Season.init(rawValue:)) ?? .springAutumn
    }

    /// Starts with this foot and season when given; the season is only remembered once it's changed.
    init(footMM: Double? = nil, footName: String = "", season: Season? = nil) {
        let defaults = UserDefaults.standard
        self.footMM = footMM
        self.footName = footName
        self.season = season ?? Self.rememberedSeason
        brands = Set(defaults.stringArray(forKey: "shoeBrands") ?? ["Vivobarefoot"])
        secondHand = defaults.bool(forKey: "shoeSecondHand")
        mode = defaults.string(forKey: "shoeMode").flatMap(Mode.init(rawValue:)) ?? .search
    }

    /// Picked brands, in list order.
    var orderedBrands: [String] {
        ShoeBrand.all.map(\.name).filter(brands.contains)
    }

    /// A prompt for an AI agent with web access to find shoes that fit and can be bought now.
    var agentPrompt: String {
        let size = ShoeSize(footMM: footMM ?? 0, season: season)
        let low = size.footMM + size.goodRoom.lowerBound
        let high = size.footMM + size.goodRoom.upperBound
        let brandList = orderedBrands.joined(separator: ", ")
        let condition = secondHand
            ? "Second hand: look on Finn.no and Tise first, then other second-hand sites that deliver to Norway."
            : "New shoes, from shops that sell to Norway."
        let stock = secondHand
            ? "Only listings that are still active, with the size stated in the listing. Open each listing to check it hasn't been sold or taken down."
            : "Only pairs that are in stock in the right size right now. Open each product page and check that the size can actually be picked and isn't sold out. Don't go by search snippets, price comparison pages or what you remember."
        return """
        Help me find shoes for my child that fit and that I can buy right now.

        Foot
        - Foot length: \(promptMM(size.footMM)), measured heel to longest toe (the longer foot).
        - Look for an inner length of about \(promptMM(size.innerLengthMM)): the foot plus \(Int(size.growingRoom)) mm to grow into\(size.isWinter ? " and for thick socks" : ""). Anything from \(promptMM(low)) to \(promptMM(high)) is fine.
        - That's roughly EU \(size.eu), but sizes differ between brands. Use each brand's own size chart and its inner length, not the EU number.

        What I want
        - Season: \(season.description).
        - Brands: \(brandList). Stick to these, and only suggest something else if none of them has a pair that fits and is available.
        - \(condition)
        - I live in Norway, so prices in NOK, and shops or sellers that deliver here.

        Availability matters most
        - \(stock)
        - If nothing fits and is available, say so rather than filling the list.

        Answer with up to 5 options, best first. For each: brand and model, the size to order and its inner length from the brand's chart, price, shop or seller, a direct link, and that you checked it's available today.
        """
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

/// The wizard from one saved foot and a season already picked: starts at the brands.
struct ShoeFinderForFoot: View {
    @State private var search: ShoeSearch

    init(item: SavedMeasurement, season: Season) {
        _search = State(initialValue: ShoeSearch(footMM: item.reading, footName: item.name, season: season))
    }

    var body: some View {
        BrandStep(search: search)
            .onAppear { search.season = search.season } // remember it, as picking it in the wizard does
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

// MARK: - Step 4: size and searches, or a prompt for an agent

private struct ShoeResults: View {
    @Bindable var search: ShoeSearch
    @Environment(\.openURL) private var openURL
    @State private var copied = false

    var body: some View {
        let size = ShoeSize(footMM: search.footMM ?? 0, season: search.season)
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
                Text("That's the foot plus \(Int(size.growingRoom)) mm to grow into\(size.isWinter ? " and for thick socks" : ""). EU \(size.eu - 1) would leave \(mm(size.room(eu: size.eu - 1))). Sizes differ between brands, so check the insole length on each brand's size chart. Vivobarefoot asks for 6–14 mm of room in front of the toes.")
            }

            Section {
                Picker("Mode", selection: $search.mode) {
                    ForEach(ShoeSearch.Mode.allCases, id: \.self) { Text($0.name) }
                }
                .pickerStyle(.segmented)
                .listRowBackground(Color.clear)
                .listRowInsets(EdgeInsets())

                Toggle("Second hand", isOn: $search.secondHand)
            }

            switch search.mode {
            case .search:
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
                    Text(search.secondHand
                         ? "Searches Finn.no and Tise in Safari."
                         : "Opens a shopping search in Safari.")
                }

            case .agent:
                Section {
                    Button {
                        UIPasteboard.general.string = search.agentPrompt
                        copied = true
                        DispatchQueue.main.asyncAfter(deadline: .now() + 1.5) { copied = false }
                    } label: {
                        Label(copied ? "Copied" : "Copy prompt", systemImage: copied ? "checkmark" : "doc.on.doc")
                    }
                    ShareLink(item: search.agentPrompt) {
                        Label("Share prompt", systemImage: "square.and.arrow.up")
                    }
                } footer: {
                    Text("Paste it into an AI agent that can browse the web. It asks for pairs that fit and are in stock now, with links.")
                }

                Section("Prompt") {
                    Text(search.agentPrompt)
                        .font(.footnote)
                        .foregroundStyle(.secondary)
                        .textSelection(.enabled)
                }
            }
        }
        .navigationTitle("Shoes")
        .sensoryFeedback(.success, trigger: copied) { _, now in now }
    }

    private func searchRow(title: String, brands: [String], size: ShoeSize) -> some View {
        Button {
            openURL(size.searchURL(brands: brands, season: search.season, secondHand: search.secondHand))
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

/// With a decimal point whatever the phone's locale: the prompt is in English.
private func promptMM(_ value: Double) -> String {
    String(format: "%.1f mm", locale: Locale(identifier: "en_US_POSIX"), value)
}
