import SwiftUI

/// The weather now and today, from Open-Meteo, which needs no key and gets a city's name and place, nothing else.
/// Asked only when the Home tab is opened.
@MainActor final class WeatherStore: ObservableObject {
    struct City: Codable, Equatable { let name: String, latitude, longitude: Double, timezone, country_code: String? }
    struct Forecast: Decodable, Equatable {
        struct Current: Decodable, Equatable { let temperature_2m: Double, weather_code, is_day: Int }
        struct Daily: Decodable, Equatable { let temperature_2m_max, temperature_2m_min: [Double] }
        let current: Current, daily: Daily
    }

    @Published private(set) var city: City?
    @Published private(set) var forecast: Forecast?
    private let defaults: UserDefaults
    private var checked = Date.distantPast, isLoading = false

    init(defaults: UserDefaults = .standard) {
        self.defaults = defaults
        let kept = { (key: String) in defaults.data(forKey: key).flatMap { try? JSONDecoder().decode(City.self, from: $0) } }
        city = kept("city") ?? kept("usualCity").flatMap { $0.timezone == TimeZone.current.identifier ? $0 : nil }
    }

    func refresh() async {
        let age = Date().timeIntervalSince(checked)
        if age > 3 * 3600 { forecast = nil } // Rather none than this morning's.
        guard age > 20 * 60, !isLoading else { return }
        isLoading = true
        defer { isLoading = false }
        if city == nil {
            city = await Self.find(Self.cityOfTimeZone(TimeZone.current.identifier), in: TimeZone.current.identifier)
            defaults.set(city.flatMap { try? JSONEncoder().encode($0) }, forKey: "usualCity") // The prayers need it also without internet.
        }
        guard let asked = city else { return }
        let new = await fetch(Forecast.self, "https://api.open-meteo.com/v1/forecast", [
            "latitude": "\(asked.latitude)", "longitude": "\(asked.longitude)", "timezone": "auto", "forecast_days": "1",
            "current": "temperature_2m,weather_code,is_day", "daily": "temperature_2m_max,temperature_2m_min",
        ])
        guard let new, city == asked else { return }
        (forecast, checked) = (new, Date())
    }

    /// False when there is no such city, or no internet.
    func choose(_ name: String) async -> Bool {
        guard let found = await Self.find(name) else { return false }
        defaults.set(try? JSONEncoder().encode(found), forKey: "city")
        while isLoading { try? await Task.sleep(for: .seconds(0.1)) }
        (city, forecast, checked) = (found, nil, .distantPast)
        await refresh()
        return true
    }

    private struct Answer: Decodable { let results: [City]? }
    private static func find(_ name: String, in zone: String? = nil) async -> City? {
        let found = await fetch(Answer.self, "https://geocoding-api.open-meteo.com/v1/search", ["name": name, "count": "10", "language": "en"])?.results ?? []
        return found.first { zone == nil || $0.timezone == zone }
    }

    /// Needs no permission to see where the Mac is, and is right for whoever lives in the city their clock is named after.
    nonisolated static func cityOfTimeZone(_ id: String) -> String { id.split(separator: "/").last.map { $0.replacingOccurrences(of: "_", with: " ") } ?? id }

    /// By the codes of the World Meteorological Organization.
    nonisolated static func look(_ code: Int, isDay: Bool) -> (symbol: String, words: String) {
        switch code {
        case 0: isDay ? ("sun.max.fill", "Sunny") : ("moon.stars.fill", "Clear")
        case 1, 2: (isDay ? "cloud.sun.fill" : "cloud.moon.fill", "Partly cloudy")
        case 45, 48: ("cloud.fog.fill", "Fog")
        case 51...57: ("cloud.drizzle.fill", "Drizzle")
        case 61...67, 80...82: ("cloud.rain.fill", "Rain")
        case 71...77, 85, 86: ("cloud.snow.fill", "Snow")
        case 95...99: ("cloud.bolt.rain.fill", "Thunderstorm")
        default: ("cloud.fill", "Cloudy")
        }
    }

    /// As people in that city count them. The Mac's region would not do: many outside America leave it at United States.
    nonisolated static func degrees(_ celsius: Double, in city: City?) -> String {
        "\(Int((city?.country_code == "US" ? celsius * 1.8 + 32 : celsius).rounded()))°"
    }
}

struct WeatherView: View {
    @ObservedObject var weather: WeatherStore

    var body: some View {
        let forecast = weather.forecast, look = forecast.map { WeatherStore.look($0.current.weather_code, isDay: $0.current.is_day == 1) }
        HStack(spacing: 9) {
            Image(systemName: look?.symbol ?? "cloud.fill").symbolRenderingMode(.multicolor).font(.system(size: 19)).frame(width: 28)
                .opacity(look == nil ? 0.4 : 1)
                .accessibilityLabel(look?.words ?? "No weather yet")
            VStack(alignment: .leading, spacing: 0) {
                HStack(alignment: .firstTextBaseline, spacing: 6) {
                    Text(forecast.map { WeatherStore.degrees($0.current.temperature_2m, in: weather.city) } ?? "–").font(.system(size: 15, weight: .bold))
                    if let low = forecast?.daily.temperature_2m_min.first, let high = forecast?.daily.temperature_2m_max.first {
                        Text("\(WeatherStore.degrees(low, in: weather.city)) to \(WeatherStore.degrees(high, in: weather.city))").font(.system(size: 11, weight: .medium))
                    }
                }
                CityField(weather: weather).font(.system(size: 12, weight: .medium))
            }
        }
        .shadow(color: .black.opacity(0.8), radius: 2.5) // The mountains behind it are light.
        .help("\(look.map { $0.words + ". " } ?? "")Type another city to change it. Weather by Open-Meteo.com")
    }
}

/// The city, to read and to type another.
struct CityField: View {
    @ObservedObject var weather: WeatherStore
    @State private var draft = ""
    @State private var notFound = false
    @FocusState private var typing: Bool

    var body: some View {
        TextField(notFound ? "Not found" : "Your city", text: $draft)
            .textFieldStyle(.plain)
            .focused($typing)
            .onSubmit {
                let name = draft
                Task {
                    notFound = await !weather.choose(name)
                    draft = notFound ? "" : weather.city?.name ?? ""
                }
            }
            .onAppear { draft = weather.city?.name ?? "" }
            .onChange(of: weather.city) { draft = weather.city?.name ?? "" }
            .onChange(of: typing) { if !typing, !notFound { draft = weather.city?.name ?? "" } }
    }
}
