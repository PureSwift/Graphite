import Synchronization
import Testing
import GraphiteCore
import GraphiteSound

@Suite struct SoundSystemTests {

    private func sound(_ samples: [Int16]) -> SampledSound {
        var bytes: [UInt8] = []
        for sample in samples {
            bytes.append(UInt8(truncatingIfNeeded: sample >> 8))
            bytes.append(UInt8(truncatingIfNeeded: sample))
        }
        return SampledSound(encoding: .signedBigEndian, sampleRate: 8000, channels: 1, bitsPerSample: 16, count: samples.count, data: bytes)
    }

    private func left(_ mixer: SoundMixer, _ frames: Int) -> [Float] {
        let out = mixer.render(frames: frames)
        return stride(from: 0, to: out.count, by: 2).map { out[$0] * 32768 }
    }

    @Test func thereIsNoHardwareUntilADeviceIsAttached() throws {
        let system = SoundSystem()
        #expect(system.mixer == nil)
        #expect(throws: MacError.notEnoughHardware) { try system.newChannel(at: 0x1000) }
        #expect(system.channel(at: 0x1000) == nil)
        #expect(system.channelCount == 0)
        #expect(throws: MacError.badChannel) { try system.disposeChannel(at: 0x1000) }

        system.attach(SoundMixer(sampleRate: 8000))
        try system.newChannel(at: 0x1000)
        #expect(system.channelCount == 1)

        system.detach()
        #expect(system.mixer == nil)
        #expect(system.channelCount == 0)
        #expect(throws: MacError.notEnoughHardware) { try system.newChannel(at: 0x1000) }
    }

    @Test func channelsAreFoundByTheirRecordsAddresses() throws {
        let system = SoundSystem()
        let mixer = SoundMixer(sampleRate: 8000)
        system.attach(mixer)
        let first = try system.newChannel(at: 0x1000), second = try system.newChannel(at: 0x2000, synth: 5)
        #expect(system.channel(at: 0x1000) === first)
        #expect(system.channel(at: 0x2000) === second)
        #expect(system.channel(at: 0x3000) == nil)
        #expect(system.channelCount == 2)

        try first.doCommand(.buffer(sound([1, 2, 3])))
        #expect(left(mixer, 4) == [1, 2, 3, 0])

        try system.disposeChannel(at: 0x1000)
        #expect(system.channel(at: 0x1000) == nil)
        #expect(system.channelCount == 1)
        #expect(throws: MacError.badChannel) { try first.doCommand(.null) }
        #expect(throws: MacError.badChannel) { try system.disposeChannel(at: 0x1000) }
    }

    @Test func aChannelMadeWhereOneWasReplacesIt() throws {
        let system = SoundSystem()
        system.attach(SoundMixer(sampleRate: 8000))
        let first = try system.newChannel(at: 0x1000)
        let second = try system.newChannel(at: 0x1000)
        #expect(system.channel(at: 0x1000) === second)
        #expect(system.channelCount == 1)
        #expect(throws: MacError.badChannel) { try first.doCommand(.null) }
    }

    @Test func synthesizers() throws {
        let system = SoundSystem()
        system.attach(SoundMixer(sampleRate: 8000))
        // No kind of sound, and a device by name: the sampled sounds of the device there is.
        try system.newChannel(at: 1, synth: 0)
        try system.newChannel(at: 2, synth: -1)
        try system.newChannel(at: 3, synth: 5)
        #expect(throws: MacError.unimplemented) { try system.newChannel(at: 4, synth: 1) }
        #expect(throws: MacError.unimplemented) { try system.newChannel(at: 4, synth: 3) }
        #expect(throws: MacError.parameter) { try system.newChannel(at: 4, synth: 2) }
        #expect(system.channelCount == 3)
    }

    @Test func aDisposedChannelPlaysOutUnlessQuietNow() throws {
        let system = SoundSystem()
        let mixer = SoundMixer(sampleRate: 8000)
        system.attach(mixer)
        let playing = try system.newChannel(at: 0x1000)
        try playing.doCommand(.buffer(sound([5, 6, 7])))
        try system.disposeChannel(at: 0x1000, quietNow: false)
        #expect(system.channelCount == 0)
        #expect(left(mixer, 4) == [5, 6, 7, 0])

        let stopped = try system.newChannel(at: 0x1000)
        try stopped.doCommand(.buffer(sound([5, 6, 7])))
        try system.disposeChannel(at: 0x1000, quietNow: true)
        #expect(left(mixer, 4) == [0, 0, 0, 0])
    }

    @Test func theCallBackIsCalledWithItsCommand() throws {
        let system = SoundSystem()
        let mixer = SoundMixer(sampleRate: 8000)
        system.attach(mixer)
        let called = Mutex<[SoundCommand]>([])
        let channel = try system.newChannel(at: 0x1000) { command in called.withLock { $0.append(command) } }
        try channel.doCommand(.buffer(sound([1, 2])))
        try channel.doCommand(.callBack(param1: 7, param2: 9))
        #expect(called.withLock { $0 } == [])
        _ = mixer.render(frames: 4)
        #expect(called.withLock { $0 } == [.callBack(param1: 7, param2: 9)])
    }

    @Test func volumesAndTheAlertSound() throws {
        let system = SoundSystem()
        #expect(system.defaultOutputVolume == 0x0100_0100)
        #expect(system.systemBeepVolume == 0x0100_0100)
        #expect(system.isSystemBeepEnabled)

        // The volume set with no device is the volume of the one that comes.
        system.defaultOutputVolume = 0x0080_0040
        let mixer = SoundMixer(sampleRate: 8000)
        system.attach(mixer)
        #expect(mixer.defaultOutputVolume == 0x0080_0040)
        system.defaultOutputVolume = 0x0100_0080
        #expect(mixer.defaultOutputVolume == 0x0100_0080)
        #expect(system.defaultOutputVolume == 0x0100_0080)

        system.systemBeepVolume = 0x0040_0040
        system.isSystemBeepEnabled = false
        #expect(system.systemBeepVolume == 0x0040_0040)
        #expect(!system.isSystemBeepEnabled)
    }

    @Test func theAlertSoundPlaysAtItsVolumeOnceForEachCall() throws {
        func loudest(_ frames: [Float], side: Int) -> Float { stride(from: side, to: frames.count, by: 2).map { abs(frames[$0]) }.max() ?? 0 }
        let system = SoundSystem()
        system.playSystemAlert() // with no device
        let mixer = SoundMixer(sampleRate: 22050), length = SampledSound.systemAlert.count
        system.attach(mixer)
        system.systemBeepVolume = 0x0000_0100
        system.playSystemAlert()
        system.playSystemAlert()
        #expect(system.channelCount == 0)
        // Both are heard, one after the other, on the left alone.
        for _ in 0..<2 {
            let frames = mixer.render(frames: length)
            #expect(loudest(frames, side: 0) > 0.2 && loudest(frames, side: 1) < 0.001)
        }
        _ = mixer.render(frames: 4096)
        #expect(loudest(mixer.render(frames: length), side: 0) == 0)
        system.isSystemBeepEnabled = false
        system.playSystemAlert()
        #expect(loudest(mixer.render(frames: length), side: 0) == 0)
        system.isSystemBeepEnabled = true
        system.systemBeepVolume = 0
        system.playSystemAlert()
        #expect(loudest(mixer.render(frames: length), side: 0) == 0)
        // Another device has its own.
        let second = SoundMixer(sampleRate: 22050)
        system.attach(second)
        system.systemBeepVolume = SoundSystem.fullVolume
        system.playSystemAlert()
        #expect(mixer.channelCount == 0 && loudest(second.render(frames: length), side: 1) > 0.2)
    }

    @Test func attachingAnotherMixerDisposesOfTheFirstsChannels() throws {
        let system = SoundSystem()
        system.attach(SoundMixer(sampleRate: 8000))
        let channel = try system.newChannel(at: 0x1000)
        let second = SoundMixer(sampleRate: 8000)
        system.attach(second)
        #expect(system.mixer === second)
        #expect(system.channelCount == 0)
        #expect(throws: MacError.badChannel) { try channel.doCommand(.null) }
    }

    @Test func aDeviceIsStartedAndStopped() throws {
        final class Device: AudioOutput {
            let sampleRate = 8000
            let render = Mutex<(@Sendable (UnsafeMutableBufferPointer<Float>) -> Void)?>(nil)
            func start(render: @escaping @Sendable (UnsafeMutableBufferPointer<Float>) -> Void) { self.render.withLock { $0 = render } }
            func stop() { render.withLock { $0 = nil } }
            var isPlaying: Bool { render.withLock { $0 != nil } }
        }
        let system = SoundSystem(), device = Device()
        system.attach(output: device)
        #expect(device.isPlaying)
        #expect(system.mixer?.sampleRate == 8000)
        try system.newChannel(at: 0x1000)
        system.detach()
        #expect(!device.isPlaying)
    }
}
