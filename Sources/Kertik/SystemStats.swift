import Foundation

/// Processor, memory and disk use, for the closed notch.
@MainActor final class SystemStats: ObservableObject {
    struct Reading: Equatable {
        var cpu = 0, memory = 0, disk = 0 // percent in use
        var diskFree = 0 // GB, as Finder counts them
    }
    @Published private(set) var reading = Reading()

    private var ticks: (busy: UInt64, all: UInt64)?
    private var poller: Timer?
    private var count = 0
    private let host = mach_host_self()

    func start() {
        update()
        poller = .common(every: 3) { [weak self] in self?.update() }
        poller?.tolerance = 0.5
    }

    func update() {
        var new = reading
        if let now = cpuTicks() {
            if let ticks, now.all > ticks.all { new.cpu = Int((Double(now.busy - ticks.busy) / Double(now.all - ticks.all) * 100).rounded()) }
            ticks = now
        }
        new.memory = memoryPercent() ?? new.memory
        // Free space changes slowly and is slower to ask for.
        if count % 20 == 0 { (new.disk, new.diskFree) = disk() ?? (new.disk, new.diskFree) }
        count += 1
        if new != reading { reading = new }
    }

    private func cpuTicks() -> (busy: UInt64, all: UInt64)? {
        var info = host_cpu_load_info()
        var size = mach_msg_type_number_t(MemoryLayout<host_cpu_load_info>.stride / MemoryLayout<integer_t>.stride)
        let result = withUnsafeMutablePointer(to: &info) {
            $0.withMemoryRebound(to: integer_t.self, capacity: Int(size)) { host_statistics(host, HOST_CPU_LOAD_INFO, $0, &size) }
        }
        guard result == KERN_SUCCESS else { return nil }
        let (user, system, idle, nice) = info.cpu_ticks
        let busy = UInt64(user) + UInt64(system) + UInt64(nice)
        return (busy, busy + UInt64(idle))
    }

    /// The same sum as "Memory Used" in Activity Monitor: app memory, wired and compressed.
    private func memoryPercent() -> Int? {
        var info = vm_statistics64()
        var size = mach_msg_type_number_t(MemoryLayout<vm_statistics64>.stride / MemoryLayout<integer_t>.stride)
        let result = withUnsafeMutablePointer(to: &info) {
            $0.withMemoryRebound(to: integer_t.self, capacity: Int(size)) { host_statistics64(host, HOST_VM_INFO64, $0, &size) }
        }
        guard result == KERN_SUCCESS else { return nil }
        let pages = Double(info.internal_page_count) - Double(info.purgeable_count) + Double(info.wire_count) + Double(info.compressor_page_count)
        return Int((pages * Double(vm_kernel_page_size) / Double(ProcessInfo.processInfo.physicalMemory) * 100).rounded())
    }

    private func disk() -> (used: Int, free: Int)? {
        let home = URL(fileURLWithPath: NSHomeDirectory())
        guard let values = try? home.resourceValues(forKeys: [.volumeAvailableCapacityForImportantUsageKey, .volumeTotalCapacityKey]),
              let free = values.volumeAvailableCapacityForImportantUsage, let total = values.volumeTotalCapacity, total > 0 else { return nil }
        return (100 - Int((Double(free) / Double(total) * 100).rounded()), Int(free / 1_000_000_000))
    }
}
