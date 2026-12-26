import SwiftUI

extension Color {
    /// The sun's own, as in the skies.
    static let sun = Color(red: 1.0, green: 0.84, blue: 0.42)
}

struct PrayerView: View {
    let model: NotchModel
    @ObservedObject var prayers: PrayerStore

    var body: some View {
        VStack(spacing: 10) {
            TimelineView(.everyMinute) { context in
                if let city = prayers.city, let next = prayers.next(after: context.date) {
                    PrayerScene(model: model, prayers: prayers, city: city, next: next, now: context.date)
                } else {
                    EmptyHint(text: prayers.city == nil ? "Type your city below" : "The sun does not rise and set there these days")
                }
            }
            .frame(maxHeight: .infinity)
            HStack(spacing: 8) {
                Image(systemName: "mappin.and.ellipse").font(.system(size: 13, weight: .semibold)).foregroundStyle(Color.sun)
                CityField(weather: model.weather).font(.system(size: 13, weight: .semibold)).fixedSize().help("Type another city to change it, here and for the weather")
                if let country = prayers.city?.country_code.flatMap({ Locale.current.localizedString(forRegionCode: $0) }) {
                    Text(country).font(.system(size: 11)).foregroundStyle(.white.opacity(0.7))
                }
                Spacer(minLength: 0)
                settings
            }
            .padding(.leading, 14).padding(.trailing, 6).frame(height: 40).card(0.14)
        }
    }

    private var settings: some View {
        Menu {
            Picker("Worked out the way of", selection: $prayers.chosenMethod) {
                Text("The city's country, \(prayers.usualMethod.name)").tag(String?.none)
                ForEach(PrayerMethod.all, id: \.name) { Text($0.name).tag(String?.some($0.name)) }
            }
            .pickerStyle(.inline)
            Picker("Asr", selection: Binding { prayers.isHanafi } set: { prayers.chosenHanafi = $0 }) {
                Text("Hanafi, later").tag(true)
                Text("Other schools, earlier").tag(false)
            }
            .pickerStyle(.inline)
            Divider()
            Toggle("Show in the closed notch", isOn: $prayers.isInNotch)
        } label: { Label("\(prayers.method.name) method", systemImage: "slider.horizontal.3") }
        .menuStyle(.button).buttonStyle(PillButton()).menuIndicator(.hidden).fixedSize()
        .help("How the times are worked out, and whether the closed notch shows the next one")
    }
}

/// The sun's way over a mosque that day. Every prayer has its place on it, because that is what its time is.
private struct PrayerScene: View {
    let model: NotchModel, prayers: PrayerStore
    let city: WeatherStore.City, next: PrayerStore.Next, now: Date

    var body: some View {
        let shape = RoundedRectangle(cornerRadius: 14, style: .continuous)
        GeometryReader { area in
            let sky = PrayerSky(next: next, now: now, city: city, columns: Int(area.size.width / 2), rows: Int(area.size.height / 2), ground: 24)
            Image(decorative: sky.picture, scale: 1).resizable().interpolation(.none)
            let places = Self.spread(next.times.map { CGFloat(sky.column($0)) * 2 }, width: area.size.width)
            ForEach(Prayer.allCases, id: \.self) { prayer in
                label(prayer).position(x: places[prayer.rawValue], y: area.size.height - 19)
            }
        }
        .overlay(alignment: .topLeading) {
            VStack(alignment: .leading, spacing: 6) {
                Text("\(next.prayer.name(in: city.country_code)) in").font(.system(size: 14, weight: .semibold))
                WhileSeen(model: model, tools: model.tools, tool: .prayer) {
                    TimelineView(.periodic(from: now, by: 1)) { PixelTime(text: clockText(next.time.timeIntervalSince($0.date)), pixel: 4) }
                }
                .frame(height: 28)
            }
            .shadow(color: .black.opacity(0.35), radius: 3).padding(14)
        }
        .overlay(alignment: .topTrailing) {
            Text(next.isTomorrow ? "Tomorrow" : "Today").font(.system(size: 11, weight: .medium)).foregroundStyle(.white.opacity(0.8)).padding(14)
        }
        .clipShape(shape)
        .overlay(shape.strokeBorder(.white.opacity(0.14)))
    }

    private func label(_ prayer: Prayer) -> some View {
        let time = next.times[prayer.rawValue], isNext = prayer == next.prayer
        return VStack(spacing: 0) {
            Text(prayer.name(in: city.country_code)).font(.system(size: 10, weight: .semibold))
            // No AM or PM: it does not fit, and the sky tells.
            Text(time.formatted(Date.FormatStyle(timeZone: prayers.zone).hour(.defaultDigits(amPM: .omitted)).minute())).font(.system(size: 12.5, weight: .bold).monospacedDigit())
        }
        .lineLimit(1).minimumScaleFactor(0.8)
        .foregroundStyle(isNext ? .black : .white.opacity(prayer == .sunrise || time <= now ? 0.6 : 1))
        .frame(width: 50, height: 29)
        .background { if isNext { RoundedRectangle(cornerRadius: 8, style: .continuous).fill(Color.sun) } }
        .accessibilityElement(children: .combine).accessibilityAddTraits(isNext ? .isSelected : [])
    }

    /// Moves them apart where two are close, and off the edges.
    static func spread(_ places: [CGFloat], width: CGFloat) -> [CGFloat] {
        let gap: CGFloat = 53, edge: CGFloat = 32
        var places = places
        for n in places.indices { places[n] = max(places[n], n == 0 ? edge : places[n - 1] + gap) }
        for n in places.indices.reversed() { places[n] = min(places[n], n == places.count - 1 ? width - edge : places[n + 1] - gap) }
        return places
    }
}

/// The same, small, for the tool's tile.
struct PrayerVignette: View {
    @ObservedObject var prayers: PrayerStore

    var body: some View {
        TimelineView(.everyMinute) { context in
            if let city = prayers.city, let next = prayers.next(after: context.date) {
                Image(decorative: PrayerSky(next: next, now: context.date, city: city, columns: 92, rows: 57, ground: 7).picture, scale: 1).resizable().interpolation(.none)
                    .mask { LinearGradient(stops: [.init(color: .clear, location: 0), .init(color: .white, location: 0.35)], startPoint: .leading, endPoint: .trailing) }
                    .clipShape(UnevenRoundedRectangle(bottomTrailingRadius: 14, topTrailingRadius: 14, style: .continuous))
            }
        }
        .frame(width: 138, height: 86)
        .allowsHitTesting(false)
    }
}

/// Drawn anew every minute, in the pixels of the landscape.
struct PrayerSky {
    let next: PrayerStore.Next, now: Date, city: WeatherStore.City
    let columns: Int, rows: Int
    /// How many rows are under the horizon.
    let ground: Int

    /// From an hour before the first prayer to an hour after the last.
    private var start: Date { next.times[0] - 3600 }
    private var end: Date { next.times[5] + 3600 }
    func column(_ time: Date) -> Int { Int(Double(columns) * time.timeIntervalSince(start) / end.timeIntervalSince(start)) }

    private func height(_ time: Date) -> Double { Sun.height(time, latitude: city.latitude, longitude: city.longitude) }
    /// The sun goes up to where the words do not reach, whatever the season.
    private func row(_ time: Date) -> Int {
        let height = height(time), top = max(self.height(next.times[Prayer.dhuhr.rawValue]), 1)
        return ground + Int((height > 0 ? height / top * Double(rows - ground - 11) : max(height / 18, -1) * 7).rounded())
    }
    /// Those skies are of a day when the sun rises and sets at half past six, so go by how high it is.
    private var colors: SkyColors {
        let height = height(now), isMorning = height < self.height(now + 60)
        let hour = isMorning ? 6.5 + min(max(height / 12, -1.5), 2) : 18.5 - min(max(height / (height > 0 ? 6 : 9), -2), 2)
        return SkyColors.quarters[Int(hour * 4)]
    }

    var picture: CGImage {
        let sky = colors, isDark = sky.stars > 0.3
        return LandscapeView.draw(columns, rows) { context in
            let gradient = CGGradient(colorsSpace: CGColorSpace(name: CGColorSpace.sRGB), colors: [CGColor.rgb(sky.low), .rgb(sky.high)] as CFArray, locations: nil)!
            context.drawLinearGradient(gradient, start: CGPoint(x: 0, y: ground), end: CGPoint(x: 0, y: rows), options: .drawsBeforeStartLocation)
            // Scattered, but the same every time.
            for n in 0..<columns / 5 { context.fill((n * 47 + 13) % columns, ground + 8 + (n * 29 + 5) % (rows - ground - 9), 1, 1, 0xFFFFFF, alpha: CGFloat(sky.stars) * (n % 3 == 0 ? 0.9 : 0.45)) }
            way(context)
            light(context)
            mosque(context, sky, isDark: isDark)
            land(context, sky)
            for prayer in Prayer.allCases { mark(context, prayer) }
        }
    }

    private func disc(_ context: CGContext, _ x: Int, _ y: Int, _ radius: Int, _ color: UInt32, alpha: CGFloat = 1, keep: (Int, Int) -> Bool = { _, _ in true }) {
        for up in -radius...radius {
            for across in -radius...radius where across * across + up * up <= radius * radius + 1 && keep(across, up) { context.fill(x + across, y + up, 1, 1, color, alpha: alpha) }
        }
    }

    private func way(_ context: CGContext) {
        for x in stride(from: 2, to: columns, by: 3) {
            let time = start + end.timeIntervalSince(start) * Double(x) / Double(columns), row = row(time)
            if row > ground { context.fill(x, row, 1, 1, time < now ? 0xFFD76A : 0xFFFFFF, alpha: time < now ? 0.9 : 0.4) }
        }
    }

    private func light(_ context: CGContext) {
        if height(now) > -1, !next.isTomorrow {
            let (x, y) = (column(now), row(now))
            disc(context, x, y, 8, 0xFFD76A, alpha: 0.12)
            disc(context, x, y, 6, 0xFFD76A, alpha: 0.2)
            disc(context, x, y, 4, 0xFFD76A)
        } else {
            disc(context, columns * 3 / 4, rows - 17, 5, 0xE4ECFF) { ($0 - 3) * ($0 - 3) + ($1 - 2) * ($1 - 2) > 18 }
        }
    }

    /// Lines of the ground, a little uneven, with pines at the sides.
    private func land(_ context: CGContext, _ sky: SkyColors) {
        for x in 0..<columns {
            let height = ground + Int(((1.3 * sin(Double(x) / 11) + 0.8 * sin(Double(x) / 4.3 + 1)) * min(max(Double(abs(x - columns / 2) - 32) / 12, 0), 1)).rounded())
            context.fill(x, 0, 1, height, sky.hill)
            context.fill(x, height - 1, 1, 1, sky.snowEdge, alpha: 0.9)
            context.fill(x, height - 2, 1, 1, sky.snow, alpha: 0.7)
        }
        for (x, size) in [(0.03, 7), (0.075, 5), (0.2, 6), (0.235, 4), (0.7, 5), (0.79, 7), (0.95, 6), (0.985, 4)] {
            for row in 0..<size { context.fill(Int(Double(columns) * x) - (size - row) / 2, ground + row, (size - row) / 2 * 2 + 1, 1, row == size - 1 ? sky.snow : sky.pine) }
        }
    }

    /// Passed ones are dim, the next one is lit.
    private func mark(_ context: CGContext, _ prayer: Prayer) {
        let time = next.times[prayer.rawValue], isNext = prayer == next.prayer, (x, y) = (column(time), row(time))
        if isNext { disc(context, x, y, 4, 0xFFD76A, alpha: 0.3) }
        let color: UInt32 = isNext ? 0xFFD76A : 0xFFFFFF, alpha = isNext ? 1 : time <= now ? 0.55 : 0.95
        context.fill(x - 1, y, 3, 1, color, alpha: alpha)
        context.fill(x, y - 1, 1, 3, color, alpha: alpha)
    }

    /// Sand walls and domes of turquoise tiles, as in Samarkand.
    private func mosque(_ context: CGContext, _ sky: SkyColors, isDark: Bool) {
        let middle = columns / 2, dusk = CGFloat(sky.stars) * 0.62
        func block(_ x: Int, _ y: Int, _ width: Int, _ height: Int, _ color: UInt32) {
            context.fill(middle + x, ground + y, width, height, color)
            context.fill(middle + x, ground + y, width, height, sky.high, alpha: dusk)
        }
        let (wall, shade, tile, turquoise, bright, deep, gold): (UInt32, UInt32, UInt32, UInt32, UInt32, UInt32, UInt32) = (0xE9D3A8, 0xCBAC78, 0x2F6DB5, 0x37B5BF, 0x8CE6E2, 0x23808F, 0xFFD76A)
        /// Fullest a little above its foot.
        func dome(_ x: Int, _ y: Int, _ widths: [Int]) {
            for (row, width) in widths.enumerated() {
                block(x - width / 2, y + row, width, 1, turquoise)
                block(x - width / 2, y + row, max(1, width / 5), 1, bright)
                block(x + width - width / 2 - max(1, width / 4), y + row, max(1, width / 4), 1, deep)
            }
            block(x, y + widths.count, 1, 2, gold)
        }
        for side in [-1, 1] { // the minarets
            let x = side * 30 - 1
            block(x, 0, 4, 21, wall)
            block(x + 3, 0, 1, 21, shade)
            for y in [6, 13] { block(x, y, 4, 1, tile) }
            block(x - 1, 21, 6, 1, tile)
            block(x, 22, 4, 2, wall)
            dome(x + 2, 24, [4, 4, 2])
        }
        block(-24, 0, 49, 8, wall)
        block(-24, 8, 49, 1, tile)
        for side in [-1, 1] { dome(side * 18, 9, [9, 11, 11, 9, 7, 3]) }
        block(-7, 9, 15, 5, wall) // under the great dome
        block(-7, 13, 15, 1, tile)
        dome(0, 14, [15, 17, 17, 17, 15, 13, 11, 7, 3])
        block(-9, 0, 19, 12, wall) // the portal
        block(9, 0, 1, 12, shade)
        for (x, y, width, height) in [(-9, 11, 19, 1), (-9, 0, 1, 12), (-7, 9, 15, 1)] { block(x, y, width, height, tile) }
        for (row, width) in [9, 9, 9, 9, 9, 7, 5, 1].enumerated() { block(-(width / 2), row, width, 1, 0x1C3560) }
        guard isDark else { return }
        // Someone is up.
        for (x, y, width, height) in [(-2, 0, 5, 4), (-1, 4, 3, 1), (-20, 2, 2, 3), (-15, 2, 2, 3), (14, 2, 2, 3), (19, 2, 2, 3), (-30, 22, 2, 1), (30, 22, 2, 1)] {
            context.fill(middle + x, ground + y, width, height, 0xFFC65C)
        }
    }
}

/// The next prayer's name, and how long until then, in the closed notch.
struct PrayerMeter: View {
    static let width: CGFloat = 42
    @ObservedObject var prayers: PrayerStore

    var body: some View {
        TimelineView(.everyMinute) { context in
            if let next = prayers.next(after: context.date) {
                VStack(spacing: -2.5) {
                    Text(next.prayer.name(in: prayers.city?.country_code).uppercased()).font(.system(size: 8, weight: .heavy)).foregroundStyle(Color.sun)
                    Text(PrayerStore.left(next.time, from: context.date)).font(.system(size: 13, weight: .bold).monospacedDigit())
                        .foregroundStyle(next.time.timeIntervalSince(context.date) <= 15 * 60 ? AnyShapeStyle(Color.sun) : AnyShapeStyle(.primary)) // Soon.
                }
                .fixedSize()
                .accessibilityElement(children: .combine)
            }
        }
    }
}
