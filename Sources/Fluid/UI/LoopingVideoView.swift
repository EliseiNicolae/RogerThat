import AVFoundation
import SwiftUI

/// Plays a silent video over and over, without controls.
struct LoopingVideoView: NSViewRepresentable {
    let url: URL

    func makeNSView(context: Context) -> LoopingVideoPlayerView {
        LoopingVideoPlayerView(url: self.url)
    }

    func updateNSView(_ nsView: LoopingVideoPlayerView, context: Context) {}

    static func dismantleNSView(_ nsView: LoopingVideoPlayerView, coordinator: ()) {
        nsView.player.pause()
    }
}

final class LoopingVideoPlayerView: NSView {
    let player = AVQueuePlayer()
    private let looper: AVPlayerLooper

    init(url: URL) {
        self.looper = AVPlayerLooper(player: self.player, templateItem: AVPlayerItem(url: url))
        super.init(frame: .zero)

        let playerLayer = AVPlayerLayer(player: self.player)
        playerLayer.videoGravity = .resizeAspectFill
        self.layer = playerLayer
        self.wantsLayer = true

        self.player.isMuted = true
        self.player.preventsDisplaySleepDuringVideoPlayback = false
        self.player.play()
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }
}
