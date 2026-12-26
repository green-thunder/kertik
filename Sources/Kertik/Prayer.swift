import SwiftUI

enum Prayer: Int, CaseIterable {
    case fajr, sunrise, dhuhr, asr, maghrib, isha

    /// As people there call them.
    func name(in country: String?) -> String {
        (country == "UZ" ? ["Bomdod", "Quyosh", "Peshin", "Asr", "Shom", "Xufton"] : ["Fajr", "Sunrise", "Dhuhr", "Asr", "Maghrib", "Isha"])[rawValue]
    }
}

/// How an institute reads the times off the sun.
struct PrayerMethod {
    let name: String, countries: [String]
    /// How many degrees under the horizon the sun is when Fajr and Isha begin.
    let fajr, isha: Double
    /// After Maghrib, instead of by the sun.
    var ishaMinutes: Double?
    /// Asr begins when a shadow has grown by twice its thing's height, not once.
    var isHanafi = false
    /// Added to each, in the order of `Prayer`.
    var minutes = [0.0, 0, 0, 0, 0, 0]

    static let all = [
        // Not published as such: it gives the tables islom.uz has had since 2025, to the minute.
        PrayerMethod(name: "Uzbekistan", countries: ["UZ"], fajr: 15.5, isha: 15.5, isHanafi: true, minutes: [0, 0, 0, 0, 3, 0]),
        PrayerMethod(name: "Muslim World League", countries: [], fajr: 18, isha: 17),
        PrayerMethod(name: "Turkey", countries: ["TR"], fajr: 18, isha: 17, minutes: [0, -7, 5, 4, 7, 0]),
        PrayerMethod(name: "Umm al-Qura", countries: ["SA"], fajr: 18.5, isha: 0, ishaMinutes: 90),
        PrayerMethod(name: "Egypt", countries: ["EG"], fajr: 19.5, isha: 17.5),
        PrayerMethod(name: "Karachi", countries: ["PK", "IN", "BD", "AF"], fajr: 18, isha: 18, isHanafi: true),
        PrayerMethod(name: "Russia", countries: ["RU"], fajr: 16, isha: 15, isHanafi: true),
        PrayerMethod(name: "North America", countries: ["US", "CA"], fajr: 15, isha: 15),
        PrayerMethod(name: "France", countries: ["FR"], fajr: 12, isha: 12),
        PrayerMethod(name: "Southeast Asia", countries: ["SG", "MY", "ID", "BN"], fajr: 20, isha: 18),
    ]

    /// All six on the day that begins at this midnight in Greenwich. Nil where the sun does not rise or set that day.
    func times(_ midnight: Date, latitude: Double, longitude: Double, isHanafi: Bool) -> [Date]? {
        let phi = latitude * .pi / 180
        /// In minutes from midnight, when the sun is that high before (-1) or after (1) noon.
        func time(_ side: Double, _ height: (_ declination: Double) -> Double) -> Double? {
            var time = 720 - 4 * longitude
            for _ in 0..<4 { // The sun moves on until then, so look again from there.
                let sun = Sun(midnight.addingTimeInterval(time * 60))
                let angle = (sin(height(sun.declination)) - sin(phi) * sin(sun.declination)) / (cos(phi) * cos(sun.declination))
                guard abs(angle) <= 1 else { return nil }
                time = 720 - 4 * longitude - sun.ahead + side * 4 * acos(angle) * 180 / .pi
            }
            return time
        }
        func under(_ degrees: Double) -> (Double) -> Double { { _ in -degrees * .pi / 180 } }
        // The air bends its light, and it is not a point.
        guard let sunrise = time(-1, under(0.833)), let sunset = time(1, under(0.833)),
              let asr = time(1, { atan(1 / ((isHanafi ? 2 : 1) + tan(abs(phi - $0)))) }) else { return nil }
        let noon = 720 - 4 * longitude - Sun(midnight.addingTimeInterval((720 - 4 * longitude) * 60)).ahead, night = 1440 - (sunset - sunrise)
        // In a northern summer it does not get that dark, or hardly: then a share of the night.
        let dawn = max(time(-1, under(fajr)) ?? -.infinity, sunrise - night * fajr / 60), dark = min(time(1, under(isha)) ?? .infinity, sunset + night * isha / 60)
        let isRamadan = Calendar(identifier: .islamicUmmAlQura).component(.month, from: midnight) == 9
        let end = ishaMinutes.map { sunset + $0 + (isRamadan ? 30 : 0) } ?? dark
        return zip([dawn, sunrise, noon, asr, sunset, end], minutes).map { midnight.addingTimeInterval(($0 + $1).rounded() * 60) }
    }
}

/// Where the sun is, after Jean Meeus, to a few seconds.
struct Sun {
    /// How far north of the equator it stands, in radians, and how many minutes it is ahead of the clock.
    let declination, ahead: Double

    init(_ date: Date) {
        let t = (date.timeIntervalSince1970 / 86400 - 10957.5) / 36525, radians = Double.pi / 180
        let long = (280.46646 + t * (36000.76983 + t * 0.0003032)).truncatingRemainder(dividingBy: 360) * radians
        let m = (357.52911 + t * (35999.05029 - 0.0001537 * t)) * radians, e = 0.016708634 - t * 0.000042037, moon = (125.04 - 1934.136 * t) * radians
        let center = sin(m) * (1.914602 - t * 0.004817) + sin(2 * m) * 0.019993 + sin(3 * m) * 0.000289
        let seen = long + (center - 0.00569 - 0.00478 * sin(moon)) * radians, tilt = (23.439291 - t * 0.0130042 + 0.00256 * cos(moon)) * radians
        declination = asin(sin(tilt) * sin(seen))
        let y = pow(tan(tilt / 2), 2)
        ahead = 4 / radians * (y * sin(2 * long) - 2 * e * sin(m) + 4 * e * y * sin(m) * cos(2 * long) - y * y * sin(4 * long) / 2 - 1.25 * e * e * sin(2 * m))
    }

    /// In degrees above the horizon.
    static func height(_ date: Date, latitude: Double, longitude: Double) -> Double {
        let sun = Sun(date), phi = latitude * .pi / 180, minutes = date.timeIntervalSince1970.truncatingRemainder(dividingBy: 86400) / 60
        let angle = (minutes + sun.ahead + 4 * longitude - 720) / 4 * .pi / 180
        return asin(sin(phi) * sin(sun.declination) + cos(phi) * cos(sun.declination) * cos(angle)) * 180 / .pi
    }
}

/// The prayers of the weather's city, worked out here: nothing is asked of the internet.
@MainActor final class PrayerStore: ObservableObject {
    struct Next { let prayer: Prayer, time: Date, times: [Date], isTomorrow: Bool }

    @Published private(set) var city: WeatherStore.City?
    /// Nil goes by the city's country.
    @Published var chosenMethod: String? { didSet { defaults.set(chosenMethod, forKey: "prayerMethod") } }
    @Published var chosenHanafi: Bool? { didSet { defaults.set(chosenHanafi, forKey: "prayerHanafi") } }
    @Published var isInNotch: Bool { didSet { defaults.set(isInNotch, forKey: "prayerInNotch") } }
    private let defaults: UserDefaults

    init(_ weather: WeatherStore, defaults: UserDefaults = .standard) {
        self.defaults = defaults
        chosenMethod = defaults.string(forKey: "prayerMethod")
        chosenHanafi = defaults.object(forKey: "prayerHanafi") as? Bool
        isInNotch = defaults.object(forKey: "prayerInNotch") as? Bool ?? true
        weather.$city.assign(to: &$city)
    }

    var usualMethod: PrayerMethod { PrayerMethod.all.first { $0.countries.contains(city?.country_code ?? "") } ?? PrayerMethod.all[1] }
    var method: PrayerMethod { PrayerMethod.all.first { $0.name == chosenMethod } ?? usualMethod }
    var isHanafi: Bool { chosenHanafi ?? method.isHanafi }
    var zone: TimeZone { city?.timezone.flatMap { TimeZone(identifier: $0) } ?? .current }

    /// The sunrise is no prayer, it ends one. Yesterday's Isha can be after midnight, and after today's comes tomorrow's Fajr.
    func next(after now: Date) -> Next? {
        guard let city else { return nil }
        // That city's date, at Greenwich's midnight.
        let today = ((now.timeIntervalSince1970 + Double(zone.secondsFromGMT(for: now))) / 86400).rounded(.down)
        for day in -1...1 {
            guard let times = method.times(Date(timeIntervalSince1970: (today + Double(day)) * 86400), latitude: city.latitude, longitude: city.longitude, isHanafi: isHanafi),
                  let prayer = Prayer.allCases.first(where: { $0 != .sunrise && times[$0.rawValue] > now }) else { continue }
            return Next(prayer: prayer, time: times[prayer.rawValue], times: times, isTomorrow: day == 1)
        }
        return nil
    }

    /// "1:24", in hours and begun minutes.
    nonisolated static func left(_ time: Date, from now: Date) -> String {
        let minutes = max(0, Int((time.timeIntervalSince(now) / 60).rounded(.up)))
        return String(format: "%d:%02d", minutes / 60, minutes % 60)
    }
}
