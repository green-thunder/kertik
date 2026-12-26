import SwiftUI

@MainActor final class WorldStore: ObservableObject {
    static let most = 7
    @Published var zones: [String] { didSet { defaults.set(zones, forKey: "zones") } }
    private let defaults: UserDefaults

    init(defaults: UserDefaults = .standard) {
        self.defaults = defaults
        zones = (defaults.stringArray(forKey: "zones") ?? ["Europe/London", "America/New_York", "Asia/Dubai", "Asia/Seoul", "Europe/Istanbul"])
            .filter { TimeZone(identifier: $0) != nil }
    }

    /// "+3h", and the weekday where that is another one.
    nonisolated static func distance(from here: TimeZone, to zone: TimeZone, at date: Date) -> String {
        let minutes = (zone.secondsFromGMT(for: date) - here.secondsFromGMT(for: date)) / 60, size = abs(minutes)
        let hours = minutes == 0 ? "Same time" : (minutes < 0 ? "−" : "+") + "\(size / 60)h" + (size % 60 == 0 ? "" : " \(size % 60)m")
        let day = { Date.FormatStyle(locale: Locale(identifier: "en_US"), timeZone: $0).weekday(.abbreviated).format(date) }
        return hours + (day(zone) == day(here) ? "" : ", \(day(zone))")
    }

    /// The quarter of an hour since midnight there, from 0 to 95.
    nonisolated static func quarter(_ zone: TimeZone, at date: Date) -> Int {
        let quarter = Int((date.timeIntervalSince1970 + Double(zone.secondsFromGMT(for: date))) / 900) % 96
        return quarter < 0 ? quarter + 96 : quarter
    }
    /// From eight in the morning to ten at night: a call wakes nobody.
    nonisolated static func isAwake(_ quarter: Int) -> Bool { 32..<88 ~= quarter }
}

struct WorldView: View {
    @ObservedObject var world: WorldStore
    /// In seconds from now.
    @State private var shift = 0.0

    var body: some View {
        TimelineView(.everyMinute) { context in
            // Full quarters are easier to agree on.
            let date = shift == 0 ? context.date : Date(timeIntervalSince1970: (context.date.addingTimeInterval(shift).timeIntervalSince1970 / 900).rounded() * 900)
            let zones = [TimeZone.current] + world.zones.compactMap { TimeZone(identifier: $0) }, awake = zones.filter { WorldStore.isAwake(WorldStore.quarter($0, at: date)) }.count
            VStack(spacing: 8) {
                LazyVGrid(columns: Array(repeating: GridItem(spacing: 8), count: zones.count > 6 ? 4 : zones.count > 4 ? 3 : 2), spacing: 8) {
                    ZoneCard(zone: .current, date: date, isHere: true)
                    ForEach(world.zones, id: \.self) { id in
                        ZoneCard(zone: TimeZone(identifier: id) ?? .current, date: date, isHere: false)
                            .modifier(Removable(name: WeatherStore.cityOfTimeZone(id)) { world.zones.removeAll { $0 == id } })
                    }
                }
                .frame(height: 116, alignment: .top)
                DayRuler(date: context.date.addingTimeInterval(shift), zones: zones, shift: $shift)
                ToolFooter {
                    HStack(spacing: 0) {
                        IconButton("An hour earlier", icon: "chevron.left") { shift -= 3600 }.padding(.leading, -10)
                        Text(date.formatted(.dateTime.weekday().day().month().hour().minute())).font(.system(size: 12, weight: .semibold).monospacedDigit()).foregroundStyle(.white)
                        IconButton("An hour later", icon: "chevron.right") { shift += 3600 }
                        Text(awake == zones.count ? "Everyone is awake" : "\(awake) of \(zones.count) awake").foregroundStyle(awake == zones.count ? Color.ice : .white.opacity(0.7)).padding(.leading, 8)
                    }
                } actions: {
                    if shift != 0 { Button("Now") { shift = 0 }.buttonStyle(PillButton(prominent: true)) }
                    CityMenu(world: world)
                }
            }
        }
    }
}

/// On its own, because its four hundred cities would be gone through at every step of the ruler.
private struct CityMenu: View {
    @ObservedObject var world: WorldStore
    private static let regions = Dictionary(grouping: TimeZone.knownTimeZoneIdentifiers.filter { $0.contains("/") }) { String($0.prefix { $0 != "/" }) }.sorted { $0.key < $1.key }

    var body: some View {
        Menu {
            ForEach(Self.regions, id: \.key) { region, zones in
                Menu(region) {
                    ForEach(zones, id: \.self) { id in
                        Button(WeatherStore.cityOfTimeZone(id)) { if !world.zones.contains(id) { world.zones.append(id) } }
                    }
                }
            }
        } label: { Label("City", systemImage: "plus") }
        .menuStyle(.button).buttonStyle(PillButton()).menuIndicator(.hidden).fixedSize()
        .disabled(world.zones.count >= WorldStore.most).help("Up to seven at a time")
    }
}

/// A city under its own sky.
private struct ZoneCard: View {
    let zone: TimeZone, date: Date, isHere: Bool

    var body: some View {
        let shape = RoundedRectangle(cornerRadius: 12, style: .continuous)
        VStack(alignment: .leading, spacing: 0) {
            Text(WeatherStore.cityOfTimeZone(zone.identifier)).font(.system(size: 12, weight: .semibold)).minimumScaleFactor(0.8)
            HStack(alignment: .firstTextBaseline, spacing: 6) {
                Text(date.formatted(Date.FormatStyle(date: .omitted, time: .shortened, timeZone: zone))).font(.system(size: 18, weight: .bold).monospacedDigit()).fixedSize()
                Text(isHere ? "Here" : WorldStore.distance(from: .current, to: zone, at: date)).font(.system(size: 10.5, weight: .medium)).foregroundStyle(.white.opacity(0.8)).minimumScaleFactor(0.8)
            }
        }
        .lineLimit(1)
        .padding(.horizontal, 11).padding(.bottom, 3).frame(maxWidth: .infinity, alignment: .leading).frame(height: 54)
        .background { SkyPicture(quarter: WorldStore.quarter(zone, at: date)) }
        .clipShape(shape)
        .overlay(shape.strokeBorder(.white.opacity(isHere ? 0.45 : 0.14)))
    }
}

/// The sky at one quarter of an hour, with the sun or the moon where they stand then. Drawn once and kept:
/// pulling the ruler changes the sky of every city some sixty times a second.
private struct SkyPicture: View {
    let quarter: Int
    private struct Key: Hashable { let quarter, columns, rows: Int }
    @MainActor private static var drawn: [Key: CGImage] = [:]

    var body: some View {
        GeometryReader { area in
            Image(decorative: Self.picture(Key(quarter: quarter, columns: Int(area.size.width / 2) + 1, rows: Int(area.size.height / 2))), scale: 1).resizable().interpolation(.none)
        }
    }

    @MainActor private static func picture(_ key: Key) -> CGImage {
        if let picture = drawn[key] { return picture }
        let sky = SkyColors.quarters[key.quarter], hour = Double(key.quarter) / 4, columns = key.columns, rows = key.rows
        let picture = LandscapeView.draw(columns, rows) { context in
            let colors = [CGColor.rgb(sky.low), .rgb(sky.high)] as CFArray
            context.drawLinearGradient(CGGradient(colorsSpace: CGColorSpace(name: CGColorSpace.sRGB), colors: colors, locations: nil)!, start: .zero, end: CGPoint(x: 0, y: rows), options: [])
            // Scattered, but the same every time.
            for n in 0..<9 { context.fill((n * 23 + 7) % (columns * 3 / 5) + columns * 2 / 5, rows - 2 - (n * 11 + 3) % 15, 1, 1, 0xFFFFFF, alpha: CGFloat(sky.stars) * 0.7) }
            // At the right, away from the words.
            let isDay = 6..<18 ~= hour, way = (hour + (isDay ? -6 : 6)).truncatingRemainder(dividingBy: 24) / 12
            let x = Int(Double(columns) * (0.72 + 0.2 * way)), y = Int(Double(rows) * (0.08 + 0.6 * sin(.pi * way)))
            func disc(_ radius: Int, _ color: UInt32, alpha: CGFloat = 1, keep: (Int, Int) -> Bool = { _, _ in true }) {
                for up in -radius...radius {
                    for across in -radius...radius where across * across + up * up <= radius * radius + 1 && keep(across, up) { context.fill(x + across, y + up, 1, 1, color, alpha: alpha) }
                }
            }
            if isDay {
                disc(5, 0xFFD76A, alpha: 0.18)
                disc(3, 0xFFD76A)
            } else {
                disc(3, 0xE4ECFF) { ($0 - 2) * ($0 - 2) + ($1 - 1) * ($1 - 1) > 7 }
            }
            for column in 0..<columns {
                let height = 4 + Int((1.6 * sin(Double(column) / 7) + 1.1 * sin(Double(column) / 3.1 + 1)).rounded())
                context.fill(column, 0, 1, height, sky.hill)
                context.fill(column, height - 1, 1, 1, sky.snow, alpha: 0.7)
            }
        }
        drawn[key] = picture
        return picture
    }
}

/// A day and night to pull along under the cub, which walks through the hours.
private struct DayRuler: View {
    let date: Date, zones: [TimeZone]
    @Binding var shift: Double
    @State private var start: Double?
    @State private var goesBack = false
    private static let hour: CGFloat = 24

    var body: some View {
        let quarter = WorldStore.quarter(.current, at: date)
        GeometryReader { area in
            Canvas { context, size in draw(in: &context, size) }
                .mask { LinearGradient(stops: [.init(color: .clear, location: 0), .init(color: .white, location: 0.06), .init(color: .white, location: 0.94), .init(color: .clear, location: 1)], startPoint: .leading, endPoint: .trailing) }
                .overlay(alignment: .top) {
                    PetView(mood: start != nil ? .run : WorldStore.isAwake(quarter) ? .calm : .sleep, facesLeft: goesBack)
                }
                .contentShape(Rectangle())
                .gesture(DragGesture(minimumDistance: 0)
                    .onChanged { drag in
                        guard abs(drag.translation.width) > 2 || start != nil else { return }
                        let before = start ?? shift, new = before - Double(drag.translation.width / Self.hour) * 3600
                        if new != shift { goesBack = new < shift }
                        (start, shift) = (before, new)
                    }
                    .onEnded { drag in
                        // A click goes to the hour that was clicked.
                        if start == nil { shift += Double((drag.location.x - area.size.width / 2) / Self.hour) * 3600 }
                        (start, goesBack) = (nil, false)
                    })
        }
        .frame(height: 46)
        .help("Pull the day along, or click an hour")
        .accessibilityRepresentation { Slider(value: Binding(get: { shift / 3600 }, set: { shift = $0 * 3600 }), in: -48...48, step: 0.25) { Text("Hours from now") } }
    }

    // shortcut: this moment's distances for the whole ruler, an hour off beyond a change of the clocks; ask for each hour if that matters
    private func draw(in context: inout GraphicsContext, _ size: CGSize) {
        let here = Double(TimeZone.current.secondsFromGMT(for: date)), local = date.timeIntervalSince1970 + here, away = zones.map { Int(Double($0.secondsFromGMT(for: date)) - here) / 900 }
        let middle = size.width / 2, width = Self.hour / 4, reach = Int(middle / width) + 1, center = Int((local / 900).rounded(.down))
        func x(_ quarter: Int) -> CGFloat { middle + CGFloat((Double(quarter) * 900 - local) / 3600) * Self.hour }
        var good = Path(), minor = Path(), major = Path()
        for quarter in center - reach...center + reach {
            let place = (quarter % 96 + 96) % 96, left = x(quarter)
            context.fill(Path(CGRect(x: left, y: 18, width: width + 0.5, height: 13)), with: .color(Color(cgColor: .rgb(SkyColors.quarters[place].low))))
            if away.allSatisfy({ WorldStore.isAwake(((place + $0) % 96 + 96) % 96) }) { good.addRect(CGRect(x: left, y: 31, width: width + 0.5, height: 2)) }
            guard place % 4 == 0 else { continue }
            guard place % 12 == 0 else {
                minor.addRect(CGRect(x: left - 0.5, y: 27, width: 1, height: 4))
                continue
            }
            major.addRect(CGRect(x: left - 0.5, y: 23, width: 1, height: 8))
            let name = place == 0 ? Date(timeIntervalSince1970: Double(quarter) * 900 - here).formatted(.dateTime.weekday().day()) : "\(place / 4)"
            context.draw(Text(name).font(.system(size: 10, weight: place == 0 ? .bold : .medium, design: .rounded)).foregroundStyle(.white.opacity(place == 0 ? 1 : 0.7)), at: CGPoint(x: left, y: 40))
        }
        context.fill(good, with: .color(.ice))
        context.fill(minor, with: .color(.white.opacity(0.35)))
        context.fill(major, with: .color(.white.opacity(0.7)))
        context.fill(Path(CGRect(x: middle - 1, y: 18, width: 2, height: 15)), with: .color(.white))
    }
}
