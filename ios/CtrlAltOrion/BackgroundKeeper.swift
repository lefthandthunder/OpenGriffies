import AVFoundation
import Foundation
import UIKit

/// Keeps the app running while it is in the background so the inbox poll,
/// Bark alerts and Away AI replies keep working. iOS only lets an app stay
/// alive in the background while it has an active audio session, so this
/// plays a silent looping track through the playback category.
@MainActor
final class BackgroundKeeper: NSObject, ObservableObject {
    static let shared = BackgroundKeeper()

    @Published private(set) var running = false
    private var enabled = false
    private var player: AVAudioPlayer?
    private var observers: [NSObjectProtocol] = []
    private var files: [URL] = []

    private override init() {
        super.init()
        let center = NotificationCenter.default
        observers.append(center.addObserver(
            forName: AVAudioSession.interruptionNotification, object: nil, queue: .main
        ) { [weak self] note in
            Task { @MainActor in self?.interruption(note) }
        })
        observers.append(center.addObserver(
            forName: UIApplication.didEnterBackgroundNotification, object: nil, queue: .main
        ) { [weak self] _ in
            Task { @MainActor in self?.resumeIfNeeded() }
        })
        observers.append(center.addObserver(
            forName: UIApplication.willEnterForegroundNotification, object: nil, queue: .main
        ) { [weak self] _ in
            Task { @MainActor in self?.resumeIfNeeded() }
        })
    }

    /// Turn the keeper on or off. On means the app keeps polling in the background.
    func sync(enabled on: Bool) {
        enabled = on
        if on {
            start()
        } else {
            stop()
        }
    }

    private func start() {
        guard enabled else { return }
        if running, let player, player.isPlaying { return }
        do {
            let session = AVAudioSession.sharedInstance()
            try session.setCategory(.playback, mode: .default, options: [])
            try session.setActive(true)
            if player == nil {
                let url = try silentTrack()
                let p = try AVAudioPlayer(contentsOf: url)
                p.numberOfLoops = -1
                p.volume = 1
                p.prepareToPlay()
                player = p
            }
            _ = player?.play()
            running = player?.isPlaying == true
        } catch {
            running = false
        }
    }

    private func stop() {
        player?.stop()
        player = nil
        running = false
        try? AVAudioSession.sharedInstance().setActive(false, options: .notifyOthersOnDeactivation)
    }

    private func resumeIfNeeded() {
        guard enabled else { return }
        if !running || player?.isPlaying != true {
            start()
        }
    }

    private func interruption(_ note: Notification) {
        guard enabled else { return }
        let raw = note.userInfo?[AVAudioSessionInterruptionTypeKey] as? UInt
        let type = raw.flatMap { AVAudioSession.InterruptionType(rawValue: $0) }
        if type == .ended {
            // Another app used the audio session (a call, media). Take it back.
            start()
        }
    }

    /// Build a short silent WAV in the caches folder for the looping player.
    private func silentTrack() throws -> URL {
        let dir = FileManager.default.urls(for: .cachesDirectory, in: .userDomainMask)[0]
        let url = dir.appendingPathComponent("ctrlaltorion-silence.wav")
        if FileManager.default.fileExists(atPath: url.path),
           let size = try? FileManager.default.attributesOfItem(atPath: url.path)[.size] as? NSNumber,
           size.intValue > 44 {
            return url
        }
        let sampleRate: UInt32 = 44100
        let seconds = 2
        let channels: UInt16 = 1
        let bits: UInt16 = 16
        let dataSize = Int(sampleRate) * seconds * Int(channels) * Int(bits / 8)
        let byteRate = sampleRate * UInt32(channels) * UInt32(bits / 8)
        let blockAlign = channels * (bits / 8)
        var data = Data(capacity: 44 + dataSize)
        data.append(contentsOf: Array("RIFF".utf8))
        data.append(little(UInt32(36 + dataSize)))
        data.append(contentsOf: Array("WAVEfmt ".utf8))
        data.append(little(UInt32(16)))          // PCM header size
        data.append(little(UInt16(1)))           // PCM format
        data.append(little(channels))
        data.append(little(sampleRate))
        data.append(little(byteRate))
        data.append(little(blockAlign))
        data.append(little(bits))
        data.append(contentsOf: Array("data".utf8))
        data.append(little(UInt32(dataSize)))
        data.append(Data(count: dataSize))       // zero samples = silence
        try data.write(to: url, options: .atomic)
        return url
    }

    private func little<T: FixedWidthInteger>(_ value: T) -> Data {
        var v = value.littleEndian
        return withUnsafeBytes(of: &v) { Data($0) }
    }
}
