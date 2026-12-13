//  MeowPlayer.swift
//  expense

import AVFoundation

nonisolated enum MeowPlayer {
    nonisolated(unsafe) private static var player: AVAudioPlayer?

    // Set once, off the main thread.
    private static let configureSession: Void = {
        DispatchQueue.global().async { try? AVAudioSession.sharedInstance().setCategory(.ambient) }
    }()

    /// Plays a random meow, respecting the silent switch.
    static func play() {
        guard let url = ["meow-1", "meow-2"].randomElement().flatMap({ Bundle.main.url(forResource: $0, withExtension: "mp3") }) else { return }
        _ = configureSession
        player = try? AVAudioPlayer(contentsOf: url)
        player?.play()
    }
}
