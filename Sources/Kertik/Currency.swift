import SwiftUI

/// The day's rates of the Central Bank of Uzbekistan, for some 75 currencies. Asked only when the Currency tab is opened.
@MainActor final class CurrencyStore: ObservableObject {
    struct Row: Decodable { let Ccy, Nominal, Rate, Date: String }
    static let usual = ["USD", "UZS", "EUR", "RUB", "GBP", "KZT", "CNY"], most = 7

    /// What one of each is worth in so'm.
    @Published private(set) var som: [String: Double]
    @Published private(set) var date: String
    /// The first is the one the amount is in, the others are the cards.
    @Published private(set) var shown: [String] { didSet { defaults.set(shown, forKey: "currencies") } }
    @Published var amount = "1"
    private let defaults: UserDefaults
    private var checked = Date.distantPast, isLoading = false

    init(defaults: UserDefaults = .standard) {
        self.defaults = defaults
        som = defaults.dictionary(forKey: "rates") as? [String: Double] ?? [:]
        date = defaults.string(forKey: "ratesDate") ?? ""
        let kept = defaults.stringArray(forKey: "currencies") ?? []
        shown = Set(kept).count == kept.count && 2...Self.most ~= kept.count ? kept : Self.usual
    }

    func refresh() async {
        guard Date().timeIntervalSince(checked) > 3 * 3600, !isLoading else { return }
        isLoading = true
        defer { isLoading = false }
        guard let rows = await fetch([Row].self, "https://cbu.uz/en/arkhiv-kursov-valyut/json/") else { return }
        take(rows)
    }

    func take(_ rows: [Row]) {
        var new = ["UZS": 1.0]
        for row in rows {
            if let rate = Double(row.Rate), let nominal = Double(row.Nominal), rate > 0, nominal > 0 { new[row.Ccy] = rate / nominal }
        }
        guard new.count > 1 else { return }
        (som, date, checked) = (new, rows[0].Date, Date())
        defaults.set(som, forKey: "rates")
        defaults.set(date, forKey: "ratesDate")
    }

    /// Counts from this one now. It changes places with the one before.
    func pick(_ code: String) {
        if let place = shown.firstIndex(of: code) { shown.swapAt(0, place) } else { shown = [code] + shown[1..<shown.count - 1] + [shown[0]] }
    }

    func add(_ code: String) { if !shown.contains(code), shown.count < Self.most { shown.append(code) } }
    /// One card always stays.
    func remove(_ code: String) { if shown.count > 2 { shown.removeAll { $0 == code } } }

    func convert(_ value: Double, _ from: String, _ to: String) -> Double? {
        guard let from = som[from], let to = som[to] else { return nil }
        return value * from / to
    }

    /// Takes "1 500", "1,500.50" and "1500,5" alike.
    nonisolated static func number(_ text: String) -> Double? {
        let text = text.filter { !$0.isWhitespace && $0 != "'" }
        guard text.allSatisfy({ "0123456789.,".contains($0) }) else { return nil }
        guard let mark = text.lastIndex(where: { ".,".contains($0) }) else { return Double(text) }
        let whole = text[..<mark], part = text[text.index(after: mark)...]
        // The same mark twice, or a comma before three digits, only parts the thousands.
        let isThousands = whole.contains(text[mark]) || (text[mark] == "," && part.count == 3 && !whole.contains(".") && !["", "0"].contains(whole))
        return Double(whole.filter(\.isNumber) + (isThousands ? "" : ".") + part)
    }

    nonisolated static func format(_ value: Double) -> String {
        value >= 1000 ? value.formatted(.number.precision(.fractionLength(0))) : value >= 1 ? value.formatted(.number.precision(.fractionLength(0...2))) : value.formatted(.number.precision(.significantDigits(1...3)))
    }

    nonisolated static func name(_ code: String) -> String { Locale(identifier: "en_US").localizedString(forCurrencyCode: code) ?? code }
    /// A currency's code begins with its country's.
    nonisolated static func flag(_ code: String) -> String { String(String.UnicodeScalarView(code.unicodeScalars.prefix(2).compactMap { UnicodeScalar(0x1F1E6 - 65 + $0.value) })) }
}

struct CurrencyView: View {
    @ObservedObject var currency: CurrencyStore
    @FocusState private var typing: Bool

    var body: some View {
        let from = currency.shown[0]
        if currency.som.isEmpty {
            EmptyHint(text: "The rates of the day show up here once there is internet")
        } else {
            VStack(spacing: 8) {
                HStack(spacing: 12) {
                    codes(currency.pick) {
                        HStack(spacing: 9) {
                            Text(CurrencyStore.flag(from)).font(.system(size: 22))
                            Text(from).font(.system(size: 15, weight: .bold))
                            Image(systemName: "chevron.down").font(.system(size: 10, weight: .bold)).foregroundStyle(.white.opacity(0.6))
                        }
                        .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain).help("Choose any other currency")
                    TextField("Amount", text: $currency.amount).textFieldStyle(.plain).font(.system(size: 22, weight: .bold).monospacedDigit()).focused($typing)
                    if currency.amount != "1" { IconButton("Back to 1", icon: "xmark.circle.fill") { currency.amount = "1" } }
                }
                .padding(.leading, 14).padding(.trailing, 8).frame(height: 42).card(0.14)
                .overlay { if typing { RoundedRectangle(cornerRadius: 14, style: .continuous).strokeBorder(Color.ice, lineWidth: 1.5) } }
                LazyVGrid(columns: [GridItem(spacing: 6), GridItem(spacing: 6)], spacing: 6) {
                    ForEach(currency.shown.dropFirst(), id: \.self) { code in
                        card(code, from: from).modifier(Removable(name: code) { currency.remove(code) })
                    }
                }
                .frame(maxHeight: .infinity, alignment: .top)
                ToolFooter { Text("Central Bank of Uzbekistan, \(currency.date)") } actions: {
                    codes(currency.add) { Label("Currency", systemImage: "plus") }.buttonStyle(PillButton())
                        .disabled(currency.shown.count >= CurrencyStore.most).help("Up to seven at a time")
                }
            }
        }
    }

    private func codes(_ choose: @escaping (String) -> Void, label: () -> some View) -> some View {
        Menu {
            ForEach(currency.som.keys.sorted(), id: \.self) { code in
                Button("\(code), \(CurrencyStore.name(code))") { choose(code) }
            }
        } label: { label() }
        .menuStyle(.button).menuIndicator(.hidden).fixedSize()
    }

    private func card(_ code: String, from: String) -> some View {
        let value = CurrencyStore.number(currency.amount).flatMap { currency.convert($0, from, code) }
        return Button { currency.pick(code) } label: {
            HStack(spacing: 10) {
                Text(CurrencyStore.flag(code)).font(.system(size: 20))
                VStack(alignment: .leading, spacing: 0) {
                    Text(code).font(.system(size: 12.5, weight: .semibold))
                    Text(CurrencyStore.name(code)).font(.system(size: 10.5)).foregroundStyle(.white.opacity(0.7)).minimumScaleFactor(0.8)
                }
                Spacer(minLength: 0)
                VStack(alignment: .trailing, spacing: 0) {
                    Text(value.map(CurrencyStore.format) ?? "–").font(.system(size: 16, weight: .bold).monospacedDigit()).minimumScaleFactor(0.5)
                    Text(rate(code, from)).font(.system(size: 10.5).monospacedDigit()).foregroundStyle(.white.opacity(0.7))
                }
                .layoutPriority(1)
            }
            .lineLimit(1)
            .padding(.leading, 12).padding(.trailing, 14).frame(height: 36)
            .card(radius: 11)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .help("Click to count from it")
    }

    /// Whichever way round gives the larger number: "1 EUR = 13,038 UZS" says more than "1 UZS = 0.0000767 EUR".
    private func rate(_ a: String, _ b: String) -> String {
        guard let forward = currency.convert(1, a, b), let back = currency.convert(1, b, a) else { return "" }
        return forward >= 1 ? "1 \(a) = \(CurrencyStore.format(forward)) \(b)" : "1 \(b) = \(CurrencyStore.format(back)) \(a)"
    }
}
