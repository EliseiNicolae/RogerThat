import AVFoundation
import Observation

/// Plays a note's recordings one after the other, as one recording, and follows the word being said.
@MainActor
@Observable
final class NotePlayer {
    private(set) var isPlaying = false
    /// Seconds from the start of the first recording.
    private(set) var currentTime: TimeInterval = 0
    /// All the recordings together.
    private(set) var duration: TimeInterval = 0
    /// The word being said, as an index into `wordTimes`.
    private(set) var activeWord: Int?

    /// When each word lit in the text starts and ends, in order. The view sets it when it matches the text to the
    /// recordings.
    @ObservationIgnored var wordTimes: [(start: TimeInterval, end: TimeInterval)] = [] {
        didSet { self.updateActiveWord() }
    }

    private struct Segment {
        var id: UUID
        var url: URL
        /// Where it starts in the note's timeline.
        var start: TimeInterval
    }

    @ObservationIgnored private var segments: [Segment] = []
    @ObservationIgnored private var player: AVAudioPlayer?
    @ObservationIgnored private var segment = 0
    @ObservationIgnored private var ticker: Task<Void, Never>?
    @ObservationIgnored private var observers: [NSObjectProtocol] = []
    @ObservationIgnored private var ownsSession = false
    @ObservationIgnored private let finishWatcher = FinishWatcher()

    /// A word stays lit this long after it ends, then a pause shows nothing lit.
    private static let wordLinger: TimeInterval = 0.4

    init() {
        self.finishWatcher.onFinish = { [weak self] player in
            self?.segmentFinished(player)
        }
    }

    /// The recordings to play. The same ones again change nothing, so a note being edited keeps playing.
    func load(_ recordings: [Recording]) {
        guard recordings.map(\.id) != self.segments.map(\.id) else { return }
        self.stop()
        var start: TimeInterval = 0
        self.segments = recordings.map { recording in
            defer { start += recording.duration }
            return Segment(id: recording.id, url: recording.fileURL, start: start)
        }
        self.duration = start
    }

    func toggle() {
        if self.isPlaying {
            self.pause()
        } else {
            self.play()
        }
    }

    func play() {
        guard !self.isPlaying, !self.segments.isEmpty else { return }
        // At the end, play from the start again.
        if self.currentTime >= self.duration - 0.05 { self.currentTime = 0 }
        let session = AVAudioSession.sharedInstance()
        do {
            // Spoken audio, which plays with the Ring/Silent switch on and keeps playing with the screen locked.
            try session.setCategory(.playback, mode: .spokenAudio)
            try session.setActive(true)
            self.ownsSession = true
        } catch {
            DiagnosticLog.note("playback: audio session failed: \(error.localizedDescription)", from: "app")
        }
        let index = self.segments.lastIndex { $0.start <= self.currentTime } ?? 0
        guard self.startPlayer(segment: index, at: self.currentTime - self.segments[index].start) else {
            self.finished()
            return
        }
        self.isPlaying = true
        self.observeSession()
        self.ticker?.cancel()
        self.ticker = Task { [weak self] in
            while !Task.isCancelled {
                self?.tick()
                try? await Task.sleep(for: .milliseconds(30))
            }
        }
    }

    func pause() {
        guard self.isPlaying else { return }
        self.tick()
        self.player?.pause()
        self.isPlaying = false
        self.endTicking()
    }

    /// Stops and goes back to the start.
    func stop() {
        self.player?.stop()
        self.player = nil
        self.isPlaying = false
        self.currentTime = 0
        self.endTicking()
        self.updateActiveWord()
    }

    /// Moves to this point of the note, playing on from there if it was playing.
    func seek(to time: TimeInterval) {
        self.currentTime = min(max(0, time), self.duration)
        if self.isPlaying {
            self.player?.stop()
            let index = self.segments.lastIndex { $0.start <= self.currentTime } ?? 0
            if !self.startPlayer(segment: index, at: self.currentTime - self.segments[index].start) {
                self.finished()
            }
        } else {
            // The next Play starts here.
            self.player = nil
        }
        self.updateActiveWord()
    }

    // MARK: - Playing

    /// Plays from this point of a recording, or from the next recording that opens.
    private func startPlayer(segment index: Int, at time: TimeInterval) -> Bool {
        var index = index
        var time = time
        while self.segments.indices.contains(index) {
            if let player = try? AVAudioPlayer(contentsOf: self.segments[index].url) {
                player.delegate = self.finishWatcher
                player.currentTime = min(max(0, time), player.duration)
                if player.play() {
                    self.player = player
                    self.segment = index
                    return true
                }
            }
            DiagnosticLog.note("playback: recording \(index + 1) of \(self.segments.count) did not open", from: "app")
            index += 1
            time = 0
        }
        return false
    }

    private func segmentFinished(_ finished: AVAudioPlayer) {
        guard finished === self.player, self.isPlaying else { return }
        if !self.startPlayer(segment: self.segment + 1, at: 0) {
            self.finished()
        }
    }

    /// The end of the last recording: back to the start, ready to play again.
    private func finished() {
        self.player = nil
        self.isPlaying = false
        self.currentTime = 0
        self.endTicking()
        self.updateActiveWord()
    }

    private func tick() {
        guard let player = self.player, self.segments.indices.contains(self.segment) else { return }
        self.currentTime = min(self.duration, self.segments[self.segment].start + player.currentTime)
        self.updateActiveWord()
    }

    /// The last word that started by now, unless it ended a while ago.
    private func updateActiveWord() {
        var active: Int?
        if self.isPlaying || self.currentTime > 0 {
            var low = 0
            var high = self.wordTimes.count
            while low < high {
                let middle = (low + high) / 2
                if self.wordTimes[middle].start <= self.currentTime {
                    low = middle + 1
                } else {
                    high = middle
                }
            }
            if low > 0, self.currentTime <= self.wordTimes[low - 1].end + Self.wordLinger {
                active = low - 1
            }
        }
        // Set only when it changes: the text redraws for each new value.
        if active != self.activeWord { self.activeWord = active }
    }

    private func endTicking() {
        self.ticker?.cancel()
        self.ticker = nil
        self.observers.forEach(NotificationCenter.default.removeObserver)
        self.observers = []
        if self.ownsSession {
            self.ownsSession = false
            // Music or a podcast you paused for this can carry on.
            try? AVAudioSession.sharedInstance().setActive(false, options: .notifyOthersOnDeactivation)
        }
    }

    /// Pauses for a phone call or Siri, and when headphones are unplugged, as other players do.
    private func observeSession() {
        guard self.observers.isEmpty else { return }
        let center = NotificationCenter.default
        self.observers.append(center.addObserver(
            forName: AVAudioSession.interruptionNotification, object: nil, queue: .main
        ) { [weak self] note in
            guard let raw = note.userInfo?[AVAudioSessionInterruptionTypeKey] as? UInt,
                  AVAudioSession.InterruptionType(rawValue: raw) == .began else { return }
            MainActor.assumeIsolated { self?.pause() }
        })
        self.observers.append(center.addObserver(
            forName: AVAudioSession.routeChangeNotification, object: nil, queue: .main
        ) { [weak self] note in
            guard let raw = note.userInfo?[AVAudioSessionRouteChangeReasonKey] as? UInt,
                  AVAudioSession.RouteChangeReason(rawValue: raw) == .oldDeviceUnavailable else { return }
            MainActor.assumeIsolated { self?.pause() }
        })
    }
}

/// Tells the player when a recording has played to its end.
private final class FinishWatcher: NSObject, AVAudioPlayerDelegate {
    var onFinish: (@MainActor (AVAudioPlayer) -> Void)?

    func audioPlayerDidFinishPlaying(_ player: AVAudioPlayer, successfully flag: Bool) {
        Task { @MainActor in self.onFinish?(player) }
    }
}
