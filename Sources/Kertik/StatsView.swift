import IOKit.ps
import SwiftUI

/// What the closed notch has no room for. Read only while the Stats tool is on screen.
struct MachineDetails: Equatable {
    struct Battery: Equatable { let percent: Int, isCharging: Bool, minutes: Int? }
    struct Device: Equatable { let name: String, percent: Int }
    var gpu: Int?, swap: (used: Double, total: Double)?, battery: Battery?
    var received: UInt64 = 0, sent: UInt64 = 0

    static func == (a: Self, b: Self) -> Bool { false } // The bytes change every time anyway.

    static func read() -> MachineDetails {
        var new = MachineDetails()
        new.gpu = gpuPercent()
        var usage = xsw_usage(), size = MemoryLayout<xsw_usage>.size
        if sysctlbyname("vm.swapusage", &usage, &size, nil, 0) == 0 { new.swap = (Double(usage.xsu_used), Double(usage.xsu_total)) }
        new.battery = readBattery()
        (new.received, new.sent) = traffic()
        return new
    }

    private static func gpuPercent() -> Int? {
        var list: io_iterator_t = 0
        guard IOServiceGetMatchingServices(kIOMainPortDefault, IOServiceMatching("IOAccelerator"), &list) == KERN_SUCCESS else { return nil }
        defer { IOObjectRelease(list) }
        var most: Int?
        while case let card = IOIteratorNext(list), card != 0 {
            defer { IOObjectRelease(card) }
            let numbers = IORegistryEntryCreateCFProperty(card, "PerformanceStatistics" as CFString, kCFAllocatorDefault, 0)?.takeRetainedValue() as? [String: Any]
            if let use = (numbers?["Device Utilization %"] ?? numbers?["GPU Activity(%)"]) as? Int { most = max(most ?? 0, use) }
        }
        return most
    }

    private static func readBattery() -> Battery? {
        guard let info = IOPSCopyPowerSourcesInfo()?.takeRetainedValue(), let list = IOPSCopyPowerSourcesList(info)?.takeRetainedValue() as? [CFTypeRef] else { return nil }
        for source in list {
            guard let battery = IOPSGetPowerSourceDescription(info, source)?.takeUnretainedValue() as? [String: Any],
                  battery[kIOPSTypeKey] as? String == kIOPSInternalBatteryType, let percent = battery[kIOPSCurrentCapacityKey] as? Int else { continue }
            let isCharging = battery[kIOPSPowerSourceStateKey] as? String == kIOPSACPowerValue
            let minutes = battery[isCharging ? kIOPSTimeToFullChargeKey : kIOPSTimeToEmptyKey] as? Int
            return Battery(percent: percent, isCharging: isCharging, minutes: minutes.flatMap { $0 > 0 ? $0 : nil }) // -1 while macOS works it out
        }
        return nil
    }

    /// Bytes through Wi-Fi and cables since the Mac was started.
    private static func traffic() -> (received: UInt64, sent: UInt64) {
        var query = [CTL_NET, PF_ROUTE, 0, 0, NET_RT_IFLIST2, 0], length = 0
        guard sysctl(&query, 6, nil, &length, nil, 0) == 0, length > 0 else { return (0, 0) }
        var bytes = [UInt8](repeating: 0, count: length)
        guard sysctl(&query, 6, &bytes, &length, nil, 0) == 0 else { return (0, 0) }
        var place = 0, sum: (received: UInt64, sent: UInt64) = (0, 0)
        bytes.withUnsafeBytes { all in
            while place + MemoryLayout<if_msghdr>.size <= length {
                let head = all.loadUnaligned(fromByteOffset: place, as: if_msghdr.self)
                guard head.ifm_msglen > 0 else { break }
                if Int32(head.ifm_type) == RTM_IFINFO2, place + MemoryLayout<if_msghdr2>.size <= length {
                    let card = all.loadUnaligned(fromByteOffset: place, as: if_msghdr2.self)
                    var name = [CChar](repeating: 0, count: Int(IF_NAMESIZE))
                    // A VPN's traffic goes through one of these as well, and would count twice.
                    if if_indextoname(UInt32(card.ifm_index), &name) != nil, String(cString: name).hasPrefix("en") {
                        sum.received += card.ifm_data.ifi_ibytes
                        sum.sent += card.ifm_data.ifi_obytes
                    }
                }
                place += Int(head.ifm_msglen)
            }
        }
        return sum
    }

    /// Mice, keyboards and headphones that tell how full they are. Takes a third of a second.
    static func devices() -> [Device] {
        let profiler = Process(), output = Pipe()
        profiler.executableURL = URL(fileURLWithPath: "/usr/sbin/system_profiler")
        profiler.arguments = ["SPBluetoothDataType", "-json"]
        (profiler.standardOutput, profiler.standardError) = (output, FileHandle.nullDevice)
        guard (try? profiler.run()) != nil else { return [] }
        return devices(in: output.fileHandleForReading.readDataToEndOfFile())
    }
    static func devices(in json: Data) -> [Device] {
        let all = (try? JSONSerialization.jsonObject(with: json)) as? [String: [[String: Any]]]
        let connected = all?["SPBluetoothDataType"]?.first?["device_connected"] as? [[String: [String: Any]]] ?? []
        return connected.flatMap { $0 }.compactMap { name, about in
            // Of two earphones the emptier one counts.
            let levels = ["Main", "Left", "Right"].compactMap { (about["device_batteryLevel" + $0] as? String).flatMap { Int($0.filter(\.isNumber)) } }
            return levels.min().map { Device(name: name, percent: $0) }
        }
    }
}

struct StatsView: View {
    /// How many readings the lines show: a minute.
    private static let most = 30
    @ObservedObject var stats: SystemStats
    @State private var now = MachineDetails()
    @State private var speed: (down: Double, up: Double)?
    @State private var devices: [MachineDetails.Device]?
    @State private var past: (cpu: [Double], gpu: [Double], down: [Double]) = ([], [], [])

    var body: some View {
        let memory = Double(ProcessInfo.processInfo.physicalMemory), used = stats.reading.memory
        VStack(spacing: 8) {
            LazyVGrid(columns: Array(repeating: GridItem(spacing: 8), count: 4), spacing: 8) {
                StatCard("Processor", "cpu", "\(stats.reading.cpu)", "%", "\(ProcessInfo.processInfo.activeProcessorCount) cores", past: past.cpu)
                StatCard("Graphics", "display", now.gpu.map(String.init) ?? "–", "%", "", past: past.gpu)
                StatCard("Memory", "memorychip", gigabytes(memory * Double(used) / 100), "GB", "of \(gigabytes(memory)) GB", percent: used)
                StatCard("Swap", "arrow.left.arrow.right", now.swap.map { gigabytes($0.used) } ?? "–", "GB", now.swap.map { "of \(gigabytes($0.total)) GB on disk" } ?? "", percent: now.swap.map { $0.total > 0 ? Int($0.used / $0.total * 100) : 0 })
                StatCard("Disk", "internaldrive", "\(stats.reading.diskFree)", "GB free", "\(stats.reading.disk)% full", percent: stats.reading.disk)
                let down = Self.rate(speed?.down ?? 0).split(separator: " ")
                StatCard("Network", "network", "↓ " + down[0], String(down[1]), "↑ " + Self.rate(speed?.up ?? 0), past: past.down.map { $0 / max(past.down.max() ?? 1, 50_000) })
                if let battery = now.battery {
                    let time = battery.minutes.map { "\($0 / 60)h \($0 % 60)m \(battery.isCharging ? "to full" : "left")" }
                    StatCard("Battery", battery.isCharging ? "battery.100percent.bolt" : "battery.75percent", "\(battery.percent)", "%", time ?? (battery.isCharging ? "Plugged in" : ""), percent: battery.percent, isUse: false)
                }
                DevicesCard(devices: devices)
            }
            ToolFooter { Text("Every two seconds, only while this is open") } actions: {
                Button { NSWorkspace.shared.open(URL(fileURLWithPath: "/System/Applications/Utilities/Activity Monitor.app")) } label: { Label("Activity Monitor", systemImage: "arrow.up.right") }.buttonStyle(PillButton())
            }
        }
        .task {
            while !Task.isCancelled {
                let new = await Task.detached { MachineDetails.read() }.value
                // Two seconds apart. Counters start again when a card does.
                if now.received > 0, new.received >= now.received, new.sent >= now.sent {
                    speed = (Double(new.received - now.received) / 2, Double(new.sent - now.sent) / 2)
                }
                now = new
                past = ((past.cpu + [Double(stats.reading.cpu) / 100]).suffix(Self.most), (past.gpu + [Double(new.gpu ?? 0) / 100]).suffix(Self.most), (past.down + [speed?.down ?? 0]).suffix(Self.most))
                try? await Task.sleep(for: .seconds(2))
            }
        }
        .task {
            while !Task.isCancelled {
                devices = await Task.detached { MachineDetails.devices() }.value
                try? await Task.sleep(for: .seconds(60))
            }
        }
    }

    private func gigabytes(_ bytes: Double) -> String { (bytes / 1_073_741_824).formatted(.number.precision(.fractionLength(0...1))) }
    nonisolated static func rate(_ bytes: Double) -> String { bytes >= 1_000_000 ? String(format: "%.1f MB/s", bytes / 1_000_000) : "\(Int(bytes / 1000)) KB/s" }
}

/// What comes and goes has a line of its last minute, what fills up has a bar.
private struct StatCard: View {
    let title: String, icon: String, value: String, unit: String, detail: String, percent: Int?, past: [Double], isUse: Bool
    /// `isUse` is off where more is better, as for a battery.
    init(_ title: String, _ icon: String, _ value: String, _ unit: String, _ detail: String, percent: Int? = nil, past: [Double] = [], isUse: Bool = true) {
        (self.title, self.icon, self.value, self.unit, self.detail, self.percent, self.past, self.isUse) = (title, icon, value, unit, detail, percent, past, isUse)
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            StatTitle(title: title, icon: icon)
            HStack(alignment: .firstTextBaseline, spacing: 3) {
                Text(value).font(.system(size: 20, weight: .bold).monospacedDigit())
                Text(unit).font(.system(size: 11, weight: .medium)).foregroundStyle(.white.opacity(0.7))
            }
            .minimumScaleFactor(0.7).padding(.top, 1)
            Spacer(minLength: 0)
            if let percent {
                let share = Double(min(max(percent, 0), 100)) / 100
                GeometryReader { area in
                    Capsule().fill(.white.opacity(0.15))
                    Capsule().fill((isUse ? share > 0.9 : share < 0.2) ? AnyShapeStyle(Color.orange) : AnyShapeStyle(iceGradient)).frame(width: max(4, area.size.width * share))
                }
                .frame(height: 4).padding(.bottom, 4)
            }
            Text(detail).font(.system(size: 10.5)).foregroundStyle(.white.opacity(0.7)).minimumScaleFactor(0.8)
        }
        .lineLimit(1)
        .padding(.horizontal, 11).padding(.vertical, 8).frame(maxWidth: .infinity, alignment: .leading).frame(height: 79)
        .background(alignment: .bottom) { if percent == nil { PastLine(past: past).frame(height: 34).clipShape(UnevenRoundedRectangle(bottomLeadingRadius: 14, bottomTrailingRadius: 14, style: .continuous)) } }
        .card()
        .accessibilityElement(children: .combine)
    }
}

private struct StatTitle: View {
    let title: String, icon: String
    var body: some View {
        HStack(spacing: 5) {
            Image(systemName: icon).frame(width: 15, alignment: .leading)
            Text(title)
        }
        .font(.system(size: 10.5, weight: .semibold)).foregroundStyle(.white.opacity(0.7)).frame(height: 13)
    }
}

/// The newest reading is at the right edge, the oldest kept one at the left.
private struct PastLine: View {
    let past: [Double]
    var body: some View {
        Canvas { context, size in
            guard past.count > 1 else { return }
            let step = size.width / CGFloat(past.count - 1)
            let line = Path { path in path.addLines(past.enumerated().map { CGPoint(x: CGFloat($0) * step, y: size.height - 1.5 - (size.height - 4) * min($1, 1)) }) }
            var area = line
            area.addLine(to: CGPoint(x: size.width, y: size.height))
            area.addLine(to: CGPoint(x: 0, y: size.height))
            context.fill(area, with: .linearGradient(Gradient(colors: [.ice.opacity(0.4), .ice.opacity(0.05)]), startPoint: .zero, endPoint: CGPoint(x: 0, y: size.height)))
            context.stroke(line, with: .color(.ice.opacity(0.8)), style: StrokeStyle(lineWidth: 1.5, lineJoin: .round))
        }
        .accessibilityHidden(true)
    }
}

/// Up to three, the emptiest first.
private struct DevicesCard: View {
    let devices: [MachineDetails.Device]?

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            StatTitle(title: "Devices", icon: "headphones")
            if let devices, !devices.isEmpty {
                HStack(spacing: 10) {
                    ForEach(devices.sorted { $0.percent < $1.percent }.prefix(3), id: \.name) { device in
                        VStack(spacing: 2) {
                            ZStack {
                                Circle().stroke(.white.opacity(0.15), lineWidth: 3)
                                Circle().trim(from: 0, to: Double(device.percent) / 100).stroke(device.percent < 20 ? Color.orange : .ice, style: StrokeStyle(lineWidth: 3, lineCap: .round)).rotationEffect(.degrees(-90))
                                Image(systemName: Self.icon(device.name)).font(.system(size: 10, weight: .medium))
                            }
                            .frame(width: 25, height: 25)
                            Text("\(device.percent)%").font(.system(size: 10, weight: .medium).monospacedDigit())
                        }
                        .help("\(device.name), \(device.percent)%").accessibilityElement().accessibilityLabel("\(device.name), \(device.percent)%")
                    }
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity)
            } else {
                Text(devices == nil ? "" : "None tells its battery").font(.system(size: 10.5)).foregroundStyle(.white.opacity(0.7)).frame(maxHeight: .infinity, alignment: .bottom)
            }
        }
        .lineLimit(1)
        .padding(.horizontal, 11).padding(.vertical, 8).frame(maxWidth: .infinity, alignment: .leading).frame(height: 79).card()
    }

    private static func icon(_ name: String) -> String {
        let name = name.lowercased()
        return name.contains("mouse") ? "computermouse.fill" : name.contains("keyboard") ? "keyboard.fill" : name.contains("trackpad") ? "rectangle.and.hand.point.up.left.fill" : "headphones"
    }
}

// MARK: - Screen time

/// Which app was in front, and for how long, in the last seven days. Counted here and kept on this Mac.
@MainActor final class ScreenTimeStore: ObservableObject {
    private static let step = 10
    /// By day, then by the app's bundle identifier, in seconds.
    @Published private(set) var days: [String: [String: Int]]
    @Published var isOn: Bool { didSet { defaults.set(!isOn, forKey: "screenTimeOff") } }
    private let defaults: UserDefaults
    private var poller: Timer?, unsaved = 0

    init(defaults: UserDefaults = .standard) {
        self.defaults = defaults
        days = defaults.dictionary(forKey: "screenTime") as? [String: [String: Int]] ?? [:]
        isOn = !defaults.bool(forKey: "screenTimeOff")
    }

    func start() {
        poller = .common(every: TimeInterval(Self.step)) { [weak self] in
            // Whoever has touched nothing for five minutes is most likely elsewhere.
            guard let self, self.isOn, CGEventSource.secondsSinceLastEventType(.combinedSessionState, eventType: CGEventType(rawValue: ~0)!) < 300,
                  let app = NSWorkspace.shared.frontmostApplication?.bundleIdentifier else { return }
            self.count(app, at: Date())
        }
        poller?.tolerance = 1
    }

    func count(_ app: String, at date: Date) {
        guard app != "com.apple.loginwindow", !app.hasPrefix("com.apple.ScreenSaver") else { return }
        let today = Self.key(date)
        if days[today] == nil {
            let oldest = Self.key(date.addingTimeInterval(-6 * 86400))
            days = days.filter { $0.key >= oldest }
        }
        days[today, default: [:]][app, default: 0] += Self.step
        unsaved += 1
        if unsaved >= 6 { save() }
    }
    func save() {
        unsaved = 0
        defaults.set(days, forKey: "screenTime")
    }
    func clear() {
        days = [:]
        save()
    }

    nonisolated static func key(_ date: Date) -> String {
        let day = Calendar(identifier: .gregorian).dateComponents([.year, .month, .day], from: date)
        return String(format: "%04d-%02d-%02d", day.year!, day.month!, day.day!)
    }
    func total(_ date: Date) -> Int { days[Self.key(date)]?.values.reduce(0, +) ?? 0 }
}

struct ScreenTimeView: View {
    @ObservedObject var screenTime: ScreenTimeStore

    var body: some View {
        let today = Date(), week = (0..<7).reversed().map { today.addingTimeInterval(Double($0) * -86400) }
        let most = max(week.map(screenTime.total).max() ?? 0, 1)
        let apps = (screenTime.days[ScreenTimeStore.key(today)] ?? [:]).sorted { $0.value > $1.value }.prefix(6)
        VStack(spacing: 8) {
            HStack(alignment: .top, spacing: 8) {
                VStack(alignment: .leading, spacing: 0) {
                    HStack(alignment: .lastTextBaseline, spacing: 8) {
                        PixelTime(text: Self.clock(screenTime.total(today)), pixel: 5)
                        Text("today").font(.system(size: 12, weight: .medium)).foregroundStyle(.white.opacity(0.7))
                    }
                    Spacer(minLength: 0)
                    HStack(alignment: .bottom, spacing: 0) {
                        ForEach(week, id: \.self) { day in
                            VStack(spacing: 4) {
                                RoundedRectangle(cornerRadius: 5, style: .continuous).fill(day == today ? AnyShapeStyle(LinearGradient(colors: [.lavender, .ice], startPoint: .top, endPoint: .bottom)) : AnyShapeStyle(.white.opacity(0.25)))
                                    .frame(width: 20, height: max(4, 72 * CGFloat(screenTime.total(day)) / CGFloat(most)))
                                Text(day.formatted(.dateTime.weekday(.narrow))).font(.system(size: 10, weight: day == today ? .bold : .medium)).foregroundStyle(.white.opacity(day == today ? 1 : 0.6))
                            }
                            .frame(maxWidth: .infinity)
                            .help("\(day.formatted(.dateTime.weekday(.wide))), \(Self.clock(screenTime.total(day)))")
                        }
                    }
                    .padding(.horizontal, -5)
                }
                .padding(14).frame(width: 218).frame(maxHeight: .infinity).card()
                VStack(alignment: .leading, spacing: 0) {
                    if apps.isEmpty { Text(screenTime.isOn ? "The apps you use today show up here" : "Nothing is counted now").foregroundStyle(.white.opacity(0.7)).frame(maxWidth: .infinity, maxHeight: .infinity) }
                    ForEach(apps, id: \.key) { app, seconds in
                        HStack(spacing: 10) {
                            let (name, icon) = Self.about(app)
                            Image(nsImage: icon).resizable().frame(width: 20, height: 20)
                            Text(name).font(.system(size: 12.5, weight: .semibold)).lineLimit(1).frame(width: 106, alignment: .leading)
                            GeometryReader { area in
                                Capsule().fill(iceGradient).frame(width: max(5, area.size.width * CGFloat(seconds) / CGFloat(apps.first!.value)), height: 5).frame(maxHeight: .infinity)
                            }
                            Text(Self.clock(seconds)).font(.system(size: 12, weight: .medium).monospacedDigit()).frame(width: 38, alignment: .trailing)
                        }
                        .frame(height: 24)
                    }
                }
                .padding(.horizontal, 14).padding(.vertical, 10).frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading).card()
            }
            ToolFooter { Text("Counted on this Mac only, and kept for seven days") } actions: {
                if !screenTime.days.isEmpty { Button("Clear") { screenTime.clear() }.buttonStyle(PillButton()) }
                Button(screenTime.isOn ? "Stop counting" : "Count again") { screenTime.isOn.toggle() }.buttonStyle(PillButton())
            }
        }
    }

    /// Asking macOS takes a hundredth of a second for each.
    private static var known: [String: (String, NSImage)] = [:]
    private static func about(_ app: String) -> (name: String, icon: NSImage) {
        if let known = known[app] { return known }
        let url = NSWorkspace.shared.urlForApplication(withBundleIdentifier: app)
        let new = (url?.deletingPathExtension().lastPathComponent ?? app, url.map { NSWorkspace.shared.icon(forFile: $0.path) } ?? NSImage())
        known[app] = new
        return new
    }

    /// Hours and minutes.
    private static func clock(_ seconds: Int) -> String { String(format: "%d:%02d", seconds / 3600, seconds / 60 % 60) }
}
