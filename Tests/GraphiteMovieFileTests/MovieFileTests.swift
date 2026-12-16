import Foundation
import GraphiteCore
import Testing
@testable import GraphiteMovieFile

/// A movie of two video samples of 3 and 5 bytes and a second of 16-bit stereo sound, its media at `base`.
private func sampleMovie(base: UInt64) -> MovieDescription {
    let video = MovieMedia(
        header: .init(timeScale: 600, duration: 1200),
        handler: .init(subtype: "vide"),
        descriptions: [SampleDescription(format: "rle ", fields: Data(count: 70))],
        samples: SampleTable(times: [.init(sampleCount: 2, sampleDuration: 600)], syncSamples: [1],
                             chunkRuns: [.init(firstChunk: 1, samplesPerChunk: 2, descriptionID: 1)],
                             sizes: .each([3, 5]), chunkOffsets: [base]))
    // Version 0, stereo, 16 bits.
    let sound = MovieMedia(
        header: .init(timeScale: 8, duration: 8),
        handler: .init(subtype: "soun"),
        descriptions: [SampleDescription(format: "twos",
                                         fields: Data([0, 0, 0, 0, 0, 0, 0, 0, 0, 2, 0, 16, 0, 0, 0, 0, 0, 8, 0, 0]))],
        samples: SampleTable(times: [.init(sampleCount: 8, sampleDuration: 1)],
                             chunkRuns: [.init(firstChunk: 1, samplesPerChunk: 4, descriptionID: 1)],
                             sizes: .uniform(1, count: 8), chunkOffsets: [base + 8, base + 24]))
    return MovieDescription(
        header: .init(timeScale: 600, duration: 1200, nextTrackID: 3),
        tracks: [MovieTrack(header: .init(trackID: 1, duration: 1200, width: Fixed(16), height: Fixed(8)), media: video),
                 MovieTrack(header: .init(trackID: 2, duration: 600, volume: 0x100), media: sound)],
        userData: [Atom("©nam", texts: [MovieText(bytes: Data("Test".utf8))])])
}

@Suite struct MovieFileTests {

    @Test func writtenMovieReadsBack() throws {
        let movie = sampleMovie(base: 8)
        let read = try MovieDescription(bytes: Data(movie.atom().serialized()))
        #expect(read == movie)
        #expect(read.userData.first?.movieTexts.first?.bytes == Data("Test".utf8))
    }

    @Test func samplesAreFoundByTimeAndPlace() throws {
        let video = sampleMovie(base: 100).tracks[0].media.samples
        #expect(video.sample(atDecodeTime: 599) == 1)
        #expect(video.sample(atDecodeTime: 600) == 2)
        #expect(video.sample(atDecodeTime: 1200) == nil)
        #expect(video.decodeTime(ofSample: 2)?.time == 600)
        #expect(try video.location(ofSample: 2)?.offset == 103)
        #expect(video.syncSample(atOrBefore: 2) == 1)
        #expect(!video.isSync(sample: 2))
        #expect(video.size(ofSample: 3) == nil)
    }

    @Test func editsPlaceTheMediaOnTheMoviesTimeLine() {
        var track = sampleMovie(base: 0).tracks[0]
        #expect(track.mediaTime(atMovieTime: 300, movieTimeScale: 600) == 300)
        #expect(track.mediaTime(atMovieTime: 1200, movieTimeScale: 600) == nil)
        track.edits = [TrackEdit(duration: 100, mediaTime: -1), TrackEdit(duration: 200, mediaTime: 600, rate: Fixed(2.0))]
        #expect(track.mediaTime(atMovieTime: 50, movieTimeScale: 600) == nil)
        #expect(track.mediaTime(atMovieTime: 150, movieTimeScale: 600) == 700)
        #expect(track.mediaTime(atMovieTime: 300, movieTimeScale: 600) == nil)
    }

    @Test func flatteningGathersEveryChunkAfterTheHeader() throws {
        // The source: eight bytes of video, then two chunks of sound, after 40 bytes of something else.
        let media = (0 ..< 40).map { UInt8($0) }
        let source = Data(count: 40) + Data(media)
        let file = Data(try sampleMovie(base: 40).flattened(from: source))
        #expect(try Atom.headers(in: file).map(\.type) == ["moov", "mdat"])
        let read = try MovieDescription(bytes: file)
        let video = read.tracks[0].media.samples.chunkOffsets[0]
        #expect(Array(file[Int(video) ..< Int(video) + 8]) == Array(media[0 ..< 8]))
        let sound = read.tracks[1].media.samples.chunkOffsets[1]
        #expect(Array(file[Int(sound) ..< Int(sound) + 16]) == Array(media[24 ..< 40]))
    }

    @Test func badBytesThrow() {
        #expect(throws: MovieFileError.missing("moov")) { try MovieDescription(bytes: Data()) }
        #expect(throws: MovieFileError.invalidAtom(type: "moov", offset: 0)) {
            try MovieDescription(bytes: Data([0, 0, 1, 0, 0x6D, 0x6F, 0x6F, 0x76]))
        }
        // Every truncation of a good movie is an error, never a crash.
        let bytes = sampleMovie(base: 8).atom().serialized()
        for count in 0 ..< bytes.count {
            #expect(throws: MovieFileError.self) { try MovieDescription(bytes: Data(bytes.prefix(count))) }
        }
        // Nor is any byte changed.
        for index in bytes.indices {
            var damaged = bytes
            damaged[index] ^= 0xFF
            if let movie = try? MovieDescription(bytes: Data(damaged)) {
                for track in movie.tracks {
                    _ = try? track.media.samples.location(ofSample: 1)
                    _ = track.mediaTime(atMovieTime: 0, movieTimeScale: movie.header.timeScale)
                }
                _ = try? movie.flattened(from: Data(bytes))
            }
        }
    }
}
