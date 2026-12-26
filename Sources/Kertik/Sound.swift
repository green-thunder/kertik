import AudioToolbox
import CoreAudio
import SwiftUI

/// macOS knows which app started a helper process, such as a browser's, but has no public way to ask.
@_silgen_name("responsibility_get_pid_responsible_for_pid") private func responsiblePID(_ pid: pid_t) -> pid_t

/// One property of an audio object.
private func audio<Value>(_ object: AudioObjectID, _ selector: AudioObjectPropertySelector, scope: AudioObjectPropertyScope = kAudioObjectPropertyScopeGlobal, _ start: Value) -> Value? {
    var address = AudioObjectPropertyAddress(mSelector: selector, mScope: scope, mElement: kAudioObjectPropertyElementMain), value = start, size = UInt32(MemoryLayout<Value>.size)
    return withUnsafeMutablePointer(to: &value) { AudioObjectGetPropertyData(object, &address, 0, nil, &size, $0) } == noErr ? value : nil
}
private let system = AudioObjectID(kAudioObjectSystemObject)

/// The Mac's volume, and a volume for each app that makes sound.
@MainActor final class Mixer: ObservableObject {
    struct Source: Identifiable, Equatable {
        let id: pid_t, name: String, isPlaying: Bool
        /// What Core Audio calls the app's processes.
        let processes: [AudioObjectID]
    }
    @Published private(set) var sources: [Source] = []
    /// Of the Mac, from 0 to 1; nil where the output has none, as with HDMI.
    @Published private(set) var main: Double?
    /// Only of the apps that are not at their full volume.
    @Published private(set) var volumes: [pid_t: Double] = [:]
    /// macOS gives silence instead of an app's sound until the user has allowed it.
    @Published private(set) var needsPermission = false
    private var taps: [pid_t: AnyObject] = [:]
    private var watcher: Timer?

    static var canSetApps: Bool { if #available(macOS 14.2, *) { true } else { false } }

    nonisolated private static var output: AudioObjectID? { audio(system, kAudioHardwarePropertyDefaultOutputDevice, AudioObjectID(0)) }

    /// Asked in the background: the first answer of Core Audio takes a tenth of a second.
    func refreshMain() async {
        let new = await Task.detached { Self.output.flatMap { audio($0, kAudioHardwareServiceDeviceProperty_VirtualMainVolume, scope: kAudioDevicePropertyScopeOutput, Float32(0)) }.map(Double.init) }.value
        if new != main { main = new }
    }
    func setMain(_ volume: Double) {
        guard let output = Self.output else { return }
        var address = AudioObjectPropertyAddress(mSelector: kAudioHardwareServiceDeviceProperty_VirtualMainVolume, mScope: kAudioDevicePropertyScopeOutput, mElement: kAudioObjectPropertyElementMain), value = Float32(volume)
        AudioObjectSetPropertyData(output, &address, 0, nil, UInt32(MemoryLayout<Float32>.size), &value)
        main = volume
    }

    /// The processes that can make sound, by the app they belong to.
    nonisolated private static func processes() -> [pid_t: (processes: [AudioObjectID], isPlaying: Bool)] {
        guard #available(macOS 14.2, *) else { return [:] }
        var address = AudioObjectPropertyAddress(mSelector: kAudioHardwarePropertyProcessObjectList, mScope: kAudioObjectPropertyScopeGlobal, mElement: kAudioObjectPropertyElementMain), size: UInt32 = 0
        guard AudioObjectGetPropertyDataSize(system, &address, 0, nil, &size) == noErr else { return [:] }
        var all = [AudioObjectID](repeating: 0, count: Int(size) / MemoryLayout<AudioObjectID>.size)
        guard AudioObjectGetPropertyData(system, &address, 0, nil, &size, &all) == noErr else { return [:] }
        var found: [pid_t: (processes: [AudioObjectID], isPlaying: Bool)] = [:]
        for process in all {
            // Not this one: it plays what comes out of the taps, which would go round for ever.
            guard let pid = audio(process, kAudioProcessPropertyPID, pid_t(0)), pid > 0, pid != getpid() else { continue }
            let responsible = responsiblePID(pid), owner = NSRunningApplication(processIdentifier: responsible) == nil ? pid : responsible
            found[owner, default: ([], false)].processes.append(process)
            if audio(process, kAudioProcessPropertyIsRunningOutput, UInt32(0)) == 1 { found[owner]?.isPlaying = true }
        }
        return found
    }

    func refresh() async {
        await refreshMain()
        guard #available(macOS 14.2, *) else { return }
        let found = await Task.detached { Self.processes() }.value
        let new = found.compactMap { pid, about -> Source? in
            guard about.isPlaying || volumes[pid] != nil, let app = NSRunningApplication(processIdentifier: pid), app.activationPolicy != .prohibited, let name = app.localizedName else { return nil }
            return Source(id: pid, name: name, isPlaying: about.isPlaying, processes: about.processes.sorted())
        }.sorted { $0.name.localizedCaseInsensitiveCompare($1.name) == .orderedAscending }
        if new != sources { sources = new }
        volumes = volumes.filter { found[$0.key] != nil }
        for (pid, tap) in taps where volumes[pid] == nil {
            (tap as! AppTap).stop()
            taps[pid] = nil
        }
        apply()
    }

    /// 1 gives the app's sound back to macOS, untouched.
    func set(_ volume: Double, for source: Source) {
        volumes[source.id] = volume > 0.985 ? nil : volume
        if volumes[source.id] == nil, #available(macOS 14.2, *) {
            (taps[source.id] as? AppTap)?.stop()
            taps[source.id] = nil
        }
        apply()
        // A browser starts new processes, and headphones come and go, also when nobody looks at this.
        if volumes.isEmpty {
            watcher?.invalidate()
            (watcher, needsPermission) = (nil, false)
        } else if watcher == nil {
            watcher = .common(every: 1) { [weak self] in Task { await self?.refresh() } }
        }
    }

    func reset() { for source in sources where volumes[source.id] != nil { set(1, for: source) } }

    private func apply() {
        guard #available(macOS 14.2, *), !volumes.isEmpty, let output = Self.output, let name = audio(output, kAudioDevicePropertyDeviceUID, "" as CFString) as String? else { return }
        for source in sources {
            guard let volume = volumes[source.id] else { continue }
            var tap = taps[source.id] as? AppTap
            if tap?.processes != source.processes || tap?.output != name {
                tap?.stop()
                tap = AppTap(source.processes, output: name)
                taps[source.id] = tap
            }
            tap?.gain.pointee = Float(volume)
            tap?.takeOver()
            if source.isPlaying { needsPermission = tap.map { !$0.hasTakenOver && Date().timeIntervalSince($0.started) > 3 } ?? true }
        }
    }
}

/// Takes the sound of an app's processes and plays it on, quieter. Until any of it arrives, which takes the user's
/// permission, the app goes on playing for itself, so that it can never fall silent by mistake.
@available(macOS 14.2, *)
final class AppTap {
    let processes: [AudioObjectID], output: String, started = Date()
    /// Read by the audio thread, which must not wait for anything.
    let gain = UnsafeMutablePointer<Float>.allocate(capacity: 1)
    private let heard = UnsafeMutablePointer<Bool>.allocate(capacity: 1), plays = UnsafeMutablePointer<Bool>.allocate(capacity: 1)
    private(set) var hasTakenOver = false
    private let about: CATapDescription
    private var tap = AudioObjectID(kAudioObjectUnknown), device = AudioObjectID(kAudioObjectUnknown), run: AudioDeviceIOProcID?

    init?(_ processes: [AudioObjectID], output: String) {
        (self.processes, self.output) = (processes, output)
        gain.initialize(to: 1)
        heard.initialize(to: false)
        plays.initialize(to: false)
        about = CATapDescription(stereoMixdownOfProcesses: processes)
        about.isPrivate = true
        about.muteBehavior = .unmuted
        guard AudioHardwareCreateProcessTap(about, &tap) == noErr else { return nil }
        let both: [String: Any] = [
            kAudioAggregateDeviceNameKey: "Kertik", kAudioAggregateDeviceUIDKey: UUID().uuidString, kAudioAggregateDeviceMainSubDeviceKey: output,
            kAudioAggregateDeviceIsPrivateKey: true, kAudioAggregateDeviceIsStackedKey: false, kAudioAggregateDeviceTapAutoStartKey: true,
            kAudioAggregateDeviceSubDeviceListKey: [[kAudioSubDeviceUIDKey: output]],
            kAudioAggregateDeviceTapListKey: [[kAudioSubTapUIDKey: about.uuid.uuidString, kAudioSubTapDriftCompensationKey: true]],
        ]
        let (gain, heard, plays) = (gain, heard, plays)
        guard AudioHardwareCreateAggregateDevice(both as CFDictionary, &device) == noErr,
              AudioDeviceCreateIOProcIDWithBlock(&run, device, nil, { _, input, _, output, _ in
                  let isSound = Self.pass(UnsafeMutableAudioBufferListPointer(UnsafeMutablePointer(mutating: input)), to: UnsafeMutableAudioBufferListPointer(output), gain: plays.pointee ? gain.pointee : 0)
                  if isSound { heard.pointee = true }
              }) == noErr, AudioDeviceStart(device, run) == noErr
        else {
            stop()
            return nil
        }
    }

    /// What came in goes to the first two channels, quieter, and silence to all others. False if it was silence too.
    static func pass(_ input: UnsafeMutableAudioBufferListPointer, to output: UnsafeMutableAudioBufferListPointer, gain: Float) -> Bool {
        for buffer in output { if let data = buffer.mData { memset(data, 0, Int(buffer.mDataByteSize)) } }
        // The output's own microphones, if it has any, come before the tap.
        guard let from = input.last, let samples = from.mData?.assumingMemoryBound(to: Float.self), from.mNumberChannels > 0 else { return false }
        let channels = Int(from.mNumberChannels), frames = Int(from.mDataByteSize) / 4 / channels
        var first = 0 // of the channels that lie in earlier buffers
        for buffer in output {
            let width = Int(buffer.mNumberChannels)
            guard width > 0, let data = buffer.mData?.assumingMemoryBound(to: Float.self) else { continue }
            for channel in 0..<width where first + channel < 2 {
                for frame in 0..<min(frames, Int(buffer.mDataByteSize) / 4 / width) {
                    data[frame * width + channel] = samples[frame * channels + min(first + channel, channels - 1)] * gain
                }
            }
            first += width
        }
        return (0..<frames * channels).contains { samples[$0] != 0 }
    }

    func takeOver() {
        guard !hasTakenOver, heard.pointee else { return }
        about.muteBehavior = .mutedWhenTapped
        var address = AudioObjectPropertyAddress(mSelector: kAudioTapPropertyDescription, mScope: kAudioObjectPropertyScopeGlobal, mElement: kAudioObjectPropertyElementMain), new = Unmanaged.passUnretained(about)
        guard AudioObjectSetPropertyData(tap, &address, 0, nil, UInt32(MemoryLayout<CATapDescription?>.size), &new) == noErr else { return }
        hasTakenOver = true
        plays.pointee = true
    }

    func stop() {
        if device != kAudioObjectUnknown {
            AudioDeviceStop(device, run)
            if let run { AudioDeviceDestroyIOProcID(device, run) }
            AudioHardwareDestroyAggregateDevice(device)
        }
        if tap != kAudioObjectUnknown { AudioHardwareDestroyProcessTap(tap) }
        (device, tap, run) = (AudioObjectID(kAudioObjectUnknown), AudioObjectID(kAudioObjectUnknown), nil)
    }
    deinit {
        stop()
        gain.deallocate()
        heard.deallocate()
        plays.deallocate()
    }
}

struct SoundView: View {
    @ObservedObject var mixer: Mixer

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            if let main = mixer.main {
                HStack(spacing: 14) {
                    Label("Mac", systemImage: "laptopcomputer").font(.system(size: 13, weight: .semibold))
                    VolumeSlider(volume: main, set: mixer.setMain)
                }
                .padding(.horizontal, 14).frame(height: 44).card(0.14)
            }
            if mixer.sources.isEmpty {
                EmptyHint(text: Mixer.canSetApps ? "Apps show up here while they play something" : "A volume for each app needs macOS 14.2")
            } else {
                ScrollView {
                    LazyVGrid(columns: [GridItem(spacing: 8), GridItem(spacing: 8)], spacing: 8) { ForEach(mixer.sources) { card($0) } }
                }
            }
            ToolFooter {
                if mixer.needsPermission {
                    Button("Allow Kertik under System Audio Recording Only to change an app's volume") {
                        NSWorkspace.shared.open(URL(string: "x-apple.systempreferences:com.apple.preference.security?Privacy_ScreenCapture")!)
                    }
                    .buttonStyle(.plain).foregroundStyle(Color.ice)
                } else if !mixer.sources.isEmpty {
                    Text("An app's volume is a share of the Mac's, until Kertik quits")
                }
            } actions: {
                if !mixer.volumes.isEmpty { Button { mixer.reset() } label: { Label("Reset all", systemImage: "arrow.counterclockwise") }.buttonStyle(PillButton()) }
            }
        }
        .task {
            while !Task.isCancelled {
                await mixer.refresh()
                try? await Task.sleep(for: .seconds(1))
            }
        }
    }

    private func card(_ source: Mixer.Source) -> some View {
        HStack(spacing: 11) {
            Image(nsImage: NSRunningApplication(processIdentifier: source.id)?.icon ?? NSImage()).resizable().frame(width: 30, height: 30)
            VStack(alignment: .leading, spacing: 1) {
                HStack(spacing: 6) {
                    Text(source.name).font(.system(size: 12.5, weight: .semibold)).lineLimit(1)
                    if source.isPlaying { Circle().fill(Color.ice).frame(width: 5, height: 5).accessibilityLabel("Playing") }
                }
                VolumeSlider(volume: mixer.volumes[source.id] ?? 1, canMute: true) { mixer.set($0, for: source) }
            }
        }
        .padding(.leading, 11).padding(.trailing, 14).frame(height: 52).card()
    }
}

struct VolumeSlider: View {
    let volume: Double
    /// Only where full volume is harmless: a second click goes back to that.
    var canMute = false
    let set: (Double) -> Void

    var body: some View {
        HStack(spacing: 8) {
            Button { set(volume < 0.01 ? 1 : 0) } label: {
                Label(volume < 0.01 ? "Unmute" : "Mute", systemImage: volume < 0.01 ? "speaker.slash.fill" : "speaker.wave.2.fill").labelStyle(.iconOnly)
                    .font(.system(size: 10)).frame(width: 14, height: 16).contentShape(Rectangle())
            }
            .buttonStyle(.plain).allowsHitTesting(canMute).accessibilityHidden(!canMute)
            DragBar(title: "Volume", value: volume, fill: AnyShapeStyle(iceGradient)) { new, _ in set(new) }
            Text(volume < 0.01 ? "Muted" : "\(Int((volume * 100).rounded()))%").font(.system(size: 11, weight: .medium).monospacedDigit()).frame(width: 36, alignment: .trailing)
        }
        .foregroundStyle(.white.opacity(0.85))
    }
}
