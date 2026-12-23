import AVFoundation
import FluidAudio

/// Keeps a recording with its note: the audio as an AAC file, and the words with the times Parakeet heard them.
enum RecordingWriter {
    /// About 240 KB a minute, plenty for a voice at 16 kHz.
    static let bitRate = 32_000

    enum WriteError: LocalizedError {
        case noBuffer

        var errorDescription: String? { "The audio could not be prepared for saving." }
    }

    /// Writes 16 kHz mono samples as an AAC file. Call it off the main thread: a long recording takes a moment.
    static func write(_ samples: [Float], sampleRate: Double, to url: URL) throws {
        try FileManager.default.createDirectory(at: url.deletingLastPathComponent(), withIntermediateDirectories: true)
        let settings: [String: Any] = [
            AVFormatIDKey: kAudioFormatMPEG4AAC,
            AVSampleRateKey: sampleRate,
            AVNumberOfChannelsKey: 1,
            AVEncoderBitRateKey: Self.bitRate,
        ]
        let file = try AVAudioFile(
            forWriting: url, settings: settings, commonFormat: .pcmFormatFloat32, interleaved: false)
        defer { file.close() }
        // Ten seconds at a time, so the copy for the encoder stays small.
        let chunk = Int(sampleRate) * 10
        var offset = 0
        while offset < samples.count {
            let count = min(chunk, samples.count - offset)
            guard let buffer = AVAudioPCMBuffer(pcmFormat: file.processingFormat, frameCapacity: AVAudioFrameCount(count)),
                  let channel = buffer.floatChannelData?[0] else { throw WriteError.noBuffer }
            buffer.frameLength = AVAudioFrameCount(count)
            samples.withUnsafeBufferPointer { source in
                channel.update(from: source.baseAddress! + offset, count: count)
            }
            try file.write(from: buffer)
            offset += count
        }
    }

    /// Whole words from Parakeet's word pieces, moved back by the silence put before the recording so that 0 is where
    /// the audio file starts.
    static func words(from timings: [TokenTiming]?, leadIn: TimeInterval, duration: TimeInterval) -> [TimedWord] {
        guard let timings, !timings.isEmpty else { return [] }
        return WordAudioChunkExtractor.words(from: timings).map { word in
            TimedWord(
                text: word.text,
                start: Self.milliseconds(min(duration, max(0, word.startTime - leadIn))),
                end: Self.milliseconds(min(duration, max(0, word.endTime - leadIn)))
            )
        }
    }

    /// Times to the millisecond, so the notes file stays short.
    private static func milliseconds(_ seconds: TimeInterval) -> TimeInterval {
        (seconds * 1000).rounded() / 1000
    }
}
