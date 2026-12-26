import AudioToolbox
import CoreAudio
import SwiftUI

/// The Mac's volume.
@MainActor final class VolumeStore: ObservableObject {
    /// From 0 to 1; nil where the output has none, as with HDMI.
    @Published private(set) var main: Double?

    nonisolated private static func address(_ selector: AudioObjectPropertySelector, _ scope: AudioObjectPropertyScope) -> AudioObjectPropertyAddress {
        AudioObjectPropertyAddress(mSelector: selector, mScope: scope, mElement: kAudioObjectPropertyElementMain)
    }
    nonisolated private static func read<Value>(_ object: AudioObjectID, _ selector: AudioObjectPropertySelector, _ scope: AudioObjectPropertyScope, _ start: Value) -> Value? {
        var address = address(selector, scope), value = start, size = UInt32(MemoryLayout<Value>.size)
        return withUnsafeMutablePointer(to: &value) { AudioObjectGetPropertyData(object, &address, 0, nil, &size, $0) } == noErr ? value : nil
    }
    nonisolated private static var output: AudioObjectID? {
        read(AudioObjectID(kAudioObjectSystemObject), kAudioHardwarePropertyDefaultOutputDevice, kAudioObjectPropertyScopeGlobal, AudioObjectID(0))
    }

    /// Asked in the background: the first answer of Core Audio takes a tenth of a second.
    func refresh() async {
        let new = await Task.detached { Self.output.flatMap { Self.read($0, kAudioHardwareServiceDeviceProperty_VirtualMainVolume, kAudioDevicePropertyScopeOutput, Float32(0)) }.map(Double.init) }.value
        if new != main { main = new }
    }
    func set(_ volume: Double) {
        guard let output = Self.output else { return }
        var address = Self.address(kAudioHardwareServiceDeviceProperty_VirtualMainVolume, kAudioDevicePropertyScopeOutput), value = Float32(volume)
        AudioObjectSetPropertyData(output, &address, 0, nil, UInt32(MemoryLayout<Float32>.size), &value)
        main = volume
    }
}

struct VolumeSlider: View {
    let volume: Double
    let set: (Double) -> Void

    var body: some View {
        HStack(spacing: 8) {
            Image(systemName: volume < 0.01 ? "speaker.slash.fill" : "speaker.wave.2.fill").font(.system(size: 10)).frame(width: 14, height: 16).accessibilityHidden(true)
            DragBar(title: "Volume", value: volume, fill: AnyShapeStyle(iceGradient)) { new, _ in set(new) }
            Text(volume < 0.01 ? "Muted" : "\(Int((volume * 100).rounded()))%").font(.system(size: 11, weight: .medium).monospacedDigit()).frame(width: 36, alignment: .trailing)
        }
        .foregroundStyle(.white.opacity(0.85))
    }
}
