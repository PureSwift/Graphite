// The system alert sound, which SysBeep plays. It is a tone of our own: a
// quarter of a second of 880 Hz that fades away.

public extension SampledSound {

    /// The alert sound SoundSystem plays.
    static let systemAlert: SampledSound = {
        let rate = 22050, count = rate / 4
        // Each sample of a sine follows from the two before it.
        // 2 cos w and sin w, for w = 2 pi 880 / 22050.
        let step = 1.937448
        var before = -0.248141, now = 0.0
        var data: [UInt8] = []
        data.reserveCapacity(count * 2)
        for index in 0..<count {
            let left = 1 - Double(index) / Double(count)
            let bits = UInt16(bitPattern: Int16(now * left * left * 16000))
            data += [UInt8(bits >> 8), UInt8(truncatingIfNeeded: bits)]
            (before, now) = (now, step * now - before)
        }
        return SampledSound(encoding: .signedBigEndian, sampleRate: Double(rate), channels: 1, bitsPerSample: 16, count: count, data: data)
    }()
}

public extension SoundSystem {

    /// SysBeep: plays the alert sound at its volume, after any that is still
    /// playing, and comes back at once. Nothing is heard while the alert
    /// sound is disabled, or with no device.
    func playSystemAlert() {
        guard isSystemBeepEnabled, let channel = alertChannel() else { return }
        let volume = systemBeepVolume
        // A queue that is full has alerts enough to play.
        try? channel.doCommand(.volume(left: UInt16(truncatingIfNeeded: volume), right: UInt16(truncatingIfNeeded: volume >> 16)))
        try? channel.doCommand(.buffer(.systemAlert))
    }
}
