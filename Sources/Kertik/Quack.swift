import AVFoundation

/// Quacks along with the keyboard, in whatever app the user types.
enum Quack {
    /// All of it happens here: starting a sound takes tens of milliseconds, and on the main thread the animations would show it.
    private static let queue = DispatchQueue(label: "app.kertik.quack", qos: .userInteractive)
    private static var volume: Float = 0
    private static var poller: DispatchSourceTimer?
    private static var presses: UInt32 = 0
    private static var ending: DispatchWorkItem?

    // Only how many keys were pressed, never which: listening to the keys themselves takes the user's permission.
    private static var count: UInt32 { CGEventSource.counterForEventType(.hidSystemState, eventType: .keyDown) }

    // shortcut: a ringtone inside a private framework of macOS, bundle a recording if Apple ever moves it.
    private static let sound: AVAudioPlayer? = {
        let duck = "/System/Library/PrivateFrameworks/ToneLibrary.framework/Resources/Ringtones/Duck.m4r"
        let files = [duck, "/System/Library/Sounds/Pop.aiff"].map { URL(fileURLWithPath: $0) }
        let sound = files.lazy.compactMap { try? AVAudioPlayer(contentsOf: $0) }.first
        // The Mac's own speakers, also while headphones are connected.
        sound?.currentDevice = Speakers.uid
        return sound
    }()

    /// On the scale of the Mac's own volume, 0 to 1. At 0 it is off.
    static func set(volume: Float, preview: Bool = false) {
        queue.async {
            self.volume = volume
            poller?.cancel()
            poller = nil
            guard volume > 0 else { return }
            presses = count
            let timer = DispatchSource.makeTimerSource(queue: queue)
            timer.schedule(deadline: .now(), repeating: 0.03)
            timer.setEventHandler { poll() }
            timer.resume()
            poller = timer
            // Loads it before the first key.
            _ = sound
            if preview { play() }
        }
    }

    private static func poll() {
        let count = count
        guard count != presses else { return }
        presses = count
        play()
    }

    private static func play() {
        // A held key repeats too fast for the quack to be heard, so each gets a moment before the next one cuts in.
        guard let sound, !sound.isPlaying || sound.currentTime > 0.1 else { return }
        ending?.cancel()
        if Speakers.areShared {
            // Other sounds come out of them too, so only the quack may change.
            Speakers.giveBack()
            sound.volume = gain(Speakers.decibels(volume) - Speakers.decibels(Speakers.volume))
        } else {
            Speakers.borrow(at: volume)
            sound.volume = gain(0)
        }
        // The ringtone is a row of quacks after a short silence: the first ends at 0.52 s, the second starts at 0.8 s.
        sound.currentTime = 0.07
        sound.play()
        let end = DispatchWorkItem {
            sound.stop()
            Speakers.giveBack()
        }
        ending = end
        queue.asyncAfter(deadline: .now() + 0.6, execute: end)
    }

    /// The recording is loud, so it plays at half its strength. That leaves room to go a little above the Mac's volume.
    static func gain(_ decibels: Float) -> Float { min(1, 0.5 * pow(10, decibels / 20)) }
}

/// The Mac's own speakers. With headphones connected nothing but the quack uses them, and the volume keys do not reach
/// them: the quack then borrows them for as long as it sounds, and leaves them as loud or as muted as they were.
// shortcut: quitting within 0.6 s of a key leaves them at the quack's volume, give them back on quit if that ever matters.
private enum Speakers {
    static let uid = "BuiltInSpeakerDevice"
    private static let system = AudioObjectID(kAudioObjectSystemObject)
    private static let volumeKey = kAudioHardwareServiceDeviceProperty_VirtualMainVolume
    private static var before: (volume: Float, mute: UInt32)?

    static var areShared: Bool {
        read(kAudioHardwarePropertyDefaultOutputDevice, of: system, AudioObjectID(0)) == id
    }
    static var volume: Float { read(volumeKey, of: id, Float(0)) }
    static func decibels(_ volume: Float) -> Float { read(kAudioDevicePropertyVolumeScalarToDecibels, of: id, volume) }

    static func borrow(at volume: Float) {
        if before == nil { before = (Self.volume, read(kAudioDevicePropertyMute, of: id, UInt32(0))) }
        write(volumeKey, volume)
        write(kAudioDevicePropertyMute, UInt32(0))
    }

    static func giveBack() {
        guard let before else { return }
        write(kAudioDevicePropertyMute, before.mute)
        write(volumeKey, before.volume)
        self.before = nil
    }

    private static var id: AudioObjectID {
        var address = address(kAudioHardwarePropertyTranslateUIDToDevice, kAudioObjectPropertyScopeGlobal)
        var uid = uid as CFString, id = AudioObjectID(0), size = UInt32(MemoryLayout<AudioObjectID>.size)
        withUnsafePointer(to: &uid) { _ = AudioObjectGetPropertyData(system, &address, UInt32(MemoryLayout<CFString>.size), $0, &size, &id) }
        return id
    }

    private static func address(_ selector: AudioObjectPropertySelector, _ scope: AudioObjectPropertyScope) -> AudioObjectPropertyAddress {
        AudioObjectPropertyAddress(mSelector: selector, mScope: scope, mElement: kAudioObjectPropertyElementMain)
    }

    /// Returns `value` itself when the device does not have the property.
    private static func read<T>(_ selector: AudioObjectPropertySelector, of object: AudioObjectID, _ value: T) -> T {
        var address = address(selector, object == system ? kAudioObjectPropertyScopeGlobal : kAudioObjectPropertyScopeOutput), result = value, size = UInt32(MemoryLayout<T>.size)
        return withUnsafeMutablePointer(to: &result) { AudioObjectGetPropertyData(object, &address, 0, nil, &size, $0) } == noErr ? result : value
    }

    private static func write<T>(_ selector: AudioObjectPropertySelector, _ value: T) {
        var address = address(selector, kAudioObjectPropertyScopeOutput)
        withUnsafePointer(to: value) { _ = AudioObjectSetPropertyData(id, &address, 0, nil, UInt32(MemoryLayout<T>.size), $0) }
    }
}
