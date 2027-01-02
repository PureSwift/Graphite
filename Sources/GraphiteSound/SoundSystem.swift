// The sound a program's Sound Manager calls go to: one mixer for the
// process, which plays through the device a host gives, and the channels a
// program made on it, by where their records are in its memory.

import Synchronization
import GraphiteCore

/// The Sound Manager's state for a process. There is no sound hardware until a
/// host attaches its device, or a mixer to pull frames from: `newChannel`
/// refuses with `notEnoughHardware` before that, as a Macintosh with no sound
/// output would, and programs go on without sound.
public final class SoundSystem: Sendable {

    /// The one programs' calls use.
    public static let shared = SoundSystem()

    private struct State {
        var mixer: SoundMixer?
        var channels: [UInt: SoundChannel] = [:]
        var outputVolume: UInt32 = SoundSystem.fullVolume
        var beepVolume: UInt32 = SoundSystem.fullVolume
        var beepEnabled = true
        /// The alert sound's channel, which is no program's.
        var alert: SoundChannel?
    }

    /// 256 on each side: as mixed.
    public static let fullVolume: UInt32 = 0x0100_0100

    private let state = Mutex(State())

    public init() {}

    // MARK: The device

    /// The mixer channels are made on; nil while there is no device.
    public var mixer: SoundMixer? {
        state.withLock { $0.mixer }
    }

    /// Takes a mixer as the sound hardware, at the volume that was set. The
    /// channels of the one before it are disposed of, and its device stopped.
    public func attach(_ mixer: SoundMixer) {
        let former = state.withLock { state in
            defer {
                state.mixer = mixer
                state.channels = [:]
                state.alert = nil
            }
            mixer.defaultOutputVolume = state.outputVolume
            return (state.mixer, Array(state.channels.values) + [state.alert].compactMap { $0 })
        }
        retire(former.0, former.1, except: mixer)
    }

    /// Takes a host's device as the sound hardware: a mixer plays through it.
    public func attach(output: any AudioOutput) {
        attach(SoundMixer(output: output))
    }

    /// Lets go of the sound hardware: its channels are disposed of and its
    /// device is stopped.
    public func detach() {
        let former = state.withLock { state in
            defer {
                state.mixer = nil
                state.channels = [:]
                state.alert = nil
            }
            return (state.mixer, Array(state.channels.values) + [state.alert].compactMap { $0 })
        }
        retire(former.0, former.1, except: nil)
    }

    private func retire(_ mixer: SoundMixer?, _ channels: [SoundChannel], except kept: SoundMixer?) {
        for channel in channels { channel.dispose(quietNow: true) }
        if let mixer, mixer !== kept { mixer.stop() }
    }

    // MARK: Volumes and the alert sound

    /// GetDefaultOutputVolume and SetDefaultOutputVolume: the left volume in
    /// the low word and the right in the high, 256 for full. It is kept while
    /// there is no device, for the one that comes.
    public var defaultOutputVolume: UInt32 {
        get { state.withLock { $0.outputVolume } }
        set {
            let mixer = state.withLock { state in
                state.outputVolume = newValue
                return state.mixer
            }
            mixer?.defaultOutputVolume = newValue
        }
    }

    /// GetSysBeepVolume and SetSysBeepVolume: the alert sound's volume, as
    /// `defaultOutputVolume` says one.
    public var systemBeepVolume: UInt32 {
        get { state.withLock { $0.beepVolume } }
        set { state.withLock { $0.beepVolume = newValue } }
    }

    /// SndGetSysBeepState and SndSetSysBeepState: whether the alert sound is
    /// enabled. It is to begin with.
    public var isSystemBeepEnabled: Bool {
        get { state.withLock { $0.beepEnabled } }
        set { state.withLock { $0.beepEnabled = newValue } }
    }

    /// The channel the alert sound plays on, made when it is first needed;
    /// nil with no device.
    func alertChannel() -> SoundChannel? {
        let (kept, mixer) = state.withLock { ($0.alert, $0.mixer) }
        if let kept { return kept }
        guard let mixer, let made = try? mixer.newChannel() else { return nil }
        let (shown, isUsed): (SoundChannel?, Bool) = state.withLock { state in
            // The device went, or another call made one, in the meantime.
            guard state.mixer === mixer else { return (nil, false) }
            if let other = state.alert { return (other, false) }
            state.alert = made
            return (made, true)
        }
        if !isUsed { made.dispose(quietNow: true) }
        return shown
    }

    // MARK: Channels

    /// SndNewChannel: a channel for the record at an address in the program's
    /// memory. A synth of 0, which names no kind of sound, and of -1, which
    /// asks for a device by name, are the sampled sounds of the device there
    /// is. `notEnoughHardware` with no device, `parameter` for a synth that
    /// isn't one, and what the mixer's `newChannel` throws. A channel that
    /// was at the address is disposed of.
    @discardableResult
    public func newChannel(
        at address: UInt, synth: Int16 = 0, initBits: UInt32 = 0,
        callBack: (@Sendable (SoundCommand) -> Void)? = nil
    ) throws(MacError) -> SoundChannel {
        let kind: SoundSynth
        switch synth {
        case 0, -1:
            kind = .sampled
        default:
            guard let known = SoundSynth(rawValue: synth) else { throw .parameter }
            kind = known
        }
        guard let mixer else { throw .notEnoughHardware }
        let channel = try mixer.newChannel(synth: kind, initBits: SoundInit(rawValue: initBits)) { _, command in
            callBack?(command)
        }
        let replaced: SoundChannel? = state.withLock { state in
            // The device went, or another came, while the channel was made.
            guard state.mixer === mixer else { return channel }
            defer { state.channels[address] = channel }
            return state.channels[address]
        }
        replaced?.dispose(quietNow: true)
        guard replaced !== channel else { throw .notEnoughHardware }
        return channel
    }

    /// The channel of the record at an address; nil if there is none.
    public func channel(at address: UInt) -> SoundChannel? {
        state.withLock { $0.channels[address] }
    }

    /// SndDisposeChannel: the channel of the record at an address is gone, at
    /// once or, with `quietNow` false, when it has played what it was given.
    /// `badChannel` if there is none.
    public func disposeChannel(at address: UInt, quietNow: Bool = true) throws(MacError) {
        guard let channel = state.withLock({ $0.channels.removeValue(forKey: address) }) else { throw .badChannel }
        channel.dispose(quietNow: quietNow)
    }

    /// SndManagerStatus's smNumChannels: the channels programs have made.
    public var channelCount: Int {
        state.withLock { $0.channels.count }
    }
}
