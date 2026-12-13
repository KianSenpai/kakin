//  MeowPlayer.swift
//  expense

import AVFoundation

nonisolated enum MeowPlayer {
    nonisolated(unsafe) private static var player: AVAudioPlayer?

    /// Plays a random meow, respecting the silent switch.
    static func play() {
        guard let url = ["meow-1", "meow-2"].randomElement().flatMap({ Bundle.main.url(forResource: $0, withExtension: "mp3") }) else { return }
        try? AVAudioSession.sharedInstance().setCategory(.ambient)
        player = try? AVAudioPlayer(contentsOf: url)
        player?.play()
    }
}
