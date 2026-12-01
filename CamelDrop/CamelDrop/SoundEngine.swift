import AVFoundation
import GameCore

/// Every sound in the game is synthesized at launch: soft bell plucks for effects and a
/// gentle pentatonic loop for music. No audio files to license or ship.
@MainActor
final class SoundEngine {
    static let shared = SoundEngine()

    enum Effect: CaseIterable {
        case move, rotate, lock, drop, hold, clear1, clear2, clear3, clear4, spin, levelUp, gameOver, tap
    }

    private let engine = AVAudioEngine()
    private let format = AVAudioFormat(standardFormatWithSampleRate: Synth.rate, channels: 1)!
    private var effectPlayers: [AVAudioPlayerNode] = []
    private var nextPlayer = 0
    private let musicPlayer = AVAudioPlayerNode()
    private var buffers: [Effect: AVAudioPCMBuffer] = [:]
    private var musicBuffer: AVAudioPCMBuffer?
    private var started = false

    func start() {
        guard !started else { return }
        started = true
        // Ambient: mixes with the player's own music and honors the silent switch.
        try? AVAudioSession.sharedInstance().setCategory(.ambient)
        try? AVAudioSession.sharedInstance().setActive(true)

        for _ in 0..<6 {
            let player = AVAudioPlayerNode()
            engine.attach(player)
            engine.connect(player, to: engine.mainMixerNode, format: format)
            effectPlayers.append(player)
        }
        engine.attach(musicPlayer)
        engine.connect(musicPlayer, to: engine.mainMixerNode, format: format)
        musicPlayer.volume = 0.55

        for effect in Effect.allCases {
            buffers[effect] = makeBuffer(Synth.render(Synth.notes(for: effect)))
        }
        do { try engine.start() } catch { return }

        Task {
            let samples = await Task.detached(priority: .utility) { Synth.renderMusic() }.value
            musicBuffer = makeBuffer(samples)
            updateMusic()
        }
    }

    func play(_ effect: Effect) {
        guard started, Settings.shared.soundEffects, let buffer = buffers[effect], engine.isRunning else { return }
        let player = effectPlayers[nextPlayer]
        nextPlayer = (nextPlayer + 1) % effectPlayers.count
        player.scheduleBuffer(buffer, at: nil, options: .interrupts)
        if !player.isPlaying { player.play() }
    }

    /// Starts or stops the loop to match the Music setting.
    func updateMusic() {
        guard started, let musicBuffer, engine.isRunning else { return }
        if Settings.shared.music {
            if !musicPlayer.isPlaying {
                musicPlayer.scheduleBuffer(musicBuffer, at: nil, options: .loops)
                musicPlayer.play()
            }
        } else {
            musicPlayer.stop()
        }
    }

    private func makeBuffer(_ samples: [Float]) -> AVAudioPCMBuffer? {
        guard let buffer = AVAudioPCMBuffer(pcmFormat: format, frameCapacity: AVAudioFrameCount(samples.count)),
              let channel = buffer.floatChannelData?[0] else { return nil }
        buffer.frameLength = AVAudioFrameCount(samples.count)
        samples.withUnsafeBufferPointer { channel.update(from: $0.baseAddress!, count: samples.count) }
        return buffer
    }
}

// MARK: - Synthesis

private struct Note: Sendable {
    enum Wave: Sendable { case sine, triangle, bell }
    var midi: Double
    var start: Double
    var duration: Double
    var volume: Double
    var wave: Wave = .bell

    var frequency: Double { 440 * pow(2, (midi - 69) / 12) }
}

private enum Synth {
    nonisolated static let rate = 44_100.0

    nonisolated static func notes(for effect: SoundEngine.Effect) -> [Note] {
        func arp(_ midis: [Double], step: Double, length: Double, volume: Double) -> [Note] {
            midis.enumerated().map { Note(midi: $1, start: Double($0) * step, duration: length, volume: volume) }
        }
        switch effect {
        case .move: return [Note(midi: 93, start: 0, duration: 0.035, volume: 0.10, wave: .sine)]
        case .rotate: return [Note(midi: 88, start: 0, duration: 0.05, volume: 0.12),
                              Note(midi: 95, start: 0.025, duration: 0.05, volume: 0.08)]
        case .lock: return [Note(midi: 64, start: 0, duration: 0.09, volume: 0.28, wave: .sine)]
        case .drop: return [Note(midi: 52, start: 0, duration: 0.14, volume: 0.45, wave: .sine),
                            Note(midi: 40, start: 0, duration: 0.16, volume: 0.30, wave: .sine)]
        case .hold: return arp([81, 88], step: 0.05, length: 0.08, volume: 0.14)
        case .clear1: return arp([84, 88, 91], step: 0.06, length: 0.25, volume: 0.2)
        case .clear2: return arp([84, 88, 91, 96], step: 0.06, length: 0.28, volume: 0.2)
        case .clear3: return arp([84, 88, 91, 96, 100], step: 0.055, length: 0.3, volume: 0.2)
        case .clear4:
            return arp([84, 88, 91, 96], step: 0.07, length: 0.25, volume: 0.2)
                + [96, 100, 103].map { Note(midi: $0, start: 0.3, duration: 0.7, volume: 0.16) }
        case .spin: return arp([79, 83, 86, 89, 91], step: 0.04, length: 0.22, volume: 0.18)
        case .levelUp: return arp([84, 86, 88, 91, 96, 100], step: 0.07, length: 0.3, volume: 0.18)
        case .gameOver: return arp([79, 76, 72, 67, 60], step: 0.18, length: 0.4, volume: 0.22)
            .map { var n = $0; n.wave = .triangle; return n }
        case .tap: return [Note(midi: 86, start: 0, duration: 0.06, volume: 0.14)]
        }
    }

    /// 8 bars at 100 bpm over C – Am – F – G: soft bass, bell arpeggios and a
    /// pentatonic melody. Rendered so the loop point is seamless.
    nonisolated static func renderMusic() -> [Float] {
        let beat = 0.6
        let bars = 8
        let length = Double(bars * 4) * beat
        let chords: [(root: Double, minor: Bool)] = [(60, false), (57, true), (53, false), (55, false)]
        let scale: [Double] = [72, 74, 76, 79, 81, 84]
        var seed: UInt64 = 0xCA3E1
        func random(_ n: Int) -> Int {
            seed = seed &* 6364136223846793005 &+ 1442695040888963407
            return Int((seed >> 33) % UInt64(n))
        }

        var notes: [Note] = []
        for bar in 0..<bars {
            let chord = chords[(bar / 2) % chords.count]
            let tones = [chord.root, chord.root + (chord.minor ? 3 : 4), chord.root + 7, chord.root + 12]
            let barStart = Double(bar * 4) * beat
            for b in 0..<4 {
                notes.append(Note(midi: chord.root - 24, start: barStart + Double(b) * beat,
                                  duration: beat * 0.9, volume: 0.20, wave: .sine))
            }
            for e in 0..<8 {
                notes.append(Note(midi: tones[[0, 1, 2, 3, 2, 1, 2, 3][e]], start: barStart + Double(e) * beat / 2,
                                  duration: beat * 0.8, volume: 0.07))
            }
            for b in [0, 2, 3] where random(3) > 0 {
                notes.append(Note(midi: scale[random(scale.count)], start: barStart + Double(b) * beat,
                                  duration: beat * 1.2, volume: 0.10))
            }
        }
        return render(notes, length: length, wrap: true)
    }

    nonisolated static func render(_ notes: [Note], length: Double? = nil, wrap: Bool = false) -> [Float] {
        let total = length ?? (notes.map { $0.start + $0.duration }.max() ?? 0)
        let count = max(1, Int(total * rate))
        var out = [Float](repeating: 0, count: count)
        for note in notes {
            let first = Int(note.start * rate)
            let samples = Int(note.duration * rate)
            let step = 2 * Double.pi * note.frequency / rate
            for i in 0..<samples {
                var index = first + i
                if index >= count {
                    guard wrap else { break }
                    index %= count
                }
                let t = Double(i) / rate
                let envelope = min(1, t / 0.004) * exp(-t * 5 / note.duration)
                let phase = step * Double(i)
                let wave: Double = switch note.wave {
                case .sine: sin(phase)
                case .triangle: asin(sin(phase)) * 2 / .pi
                case .bell: sin(phase) + 0.3 * sin(2 * phase) + 0.1 * sin(3 * phase)
                }
                out[index] += Float(wave * envelope * note.volume)
            }
        }
        // Gentle limiter so stacked notes never clip harshly.
        return out.map { tanhf($0) }
    }
}
