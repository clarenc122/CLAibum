import Foundation
import AVFoundation
@main struct Verify {
    @MainActor static func main() async throws {
        var q = QueueState(ids: ["a", "b"])
        precondition(q.advance() == "b"); precondition(q.advance() == nil)
        q.repeatMode = .all; precondition(q.advance() == "a")
        q.repeatMode = .one; precondition(q.advance() == "a")
        var empty = QueueState(); precondition(empty.advance() == nil)
        precondition(MusicProvider.all.allSatisfy { !$0.capabilities.qr && !$0.capabilities.cookie })
        let url = URL(fileURLWithPath: CommandLine.arguments[1])
        let asset = AVURLAsset(url: url)
        let duration = try await asset.load(.duration).seconds
        precondition(abs(duration - 3) < 0.01)
        let player = AVPlayer(url: url); player.volume = 0; player.play()
        try await Task.sleep(for: .seconds(1))
        precondition(player.currentItem?.status == .readyToPlay)
        precondition(player.currentTime().seconds > 0)
        player.pause()
        print("PASS: queue end / repeat all / repeat one / empty queue / provider capability guards / WAV duration / AVPlayer ready and time advancement (muted)")
    }
}
