import AVFoundation
import WorkoutCore

/// 휴식하는 동안만 무음을 반복 재생해 앱이 잠금 중에도 깨어 있게 하고, 휴식 끝에 비프음을 낸다.
/// iOS는 백그라운드에서 소리를 재생 중인 앱의 잠금화면 갱신을 막으므로, 휴식이 끝나면 반드시 멈춘다.
/// `.playback`이라 무음 모드에서도 울리고, `.mixWithOthers`라 듣던 음악은 끊기지 않는다.
@MainActor
final class BeepPlayer {
    private var silence: AVAudioPlayer?
    private var low: AVAudioPlayer?
    private var high: AVAudioPlayer?
    private var timers: [DispatchSourceTimer] = []
    private var observer: NSObjectProtocol?

    func start() throws {
        guard !isRunning else { return }
        stop()
        let session = AVAudioSession.sharedInstance()
        try session.setCategory(.playback, options: [.mixWithOthers])
        try session.setActive(true)
        silence = try AVAudioPlayer(data: Self.tone(frequency: 0, seconds: 1))
        silence?.numberOfLoops = -1
        low = try AVAudioPlayer(data: Self.tone(frequency: 523.25, seconds: 0.45))
        high = try AVAudioPlayer(data: Self.tone(frequency: 659.25, seconds: 0.45))
        low?.prepareToPlay()
        high?.prepareToPlay()
        silence?.play()

        // 전화 등으로 끊겼다가 돌아오면 다시 재생한다.
        observer = NotificationCenter.default.addObserver(
            forName: AVAudioSession.interruptionNotification, object: nil, queue: .main
        ) { [weak self] note in
            let raw = note.userInfo?[AVAudioSessionInterruptionTypeKey] as? UInt
            guard raw == AVAudioSession.InterruptionType.ended.rawValue else { return }
            MainActor.assumeIsolated {
                try? AVAudioSession.sharedInstance().setActive(true)
                self?.silence?.play()
            }
        }
    }

    func stop() {
        cancelBeeps()
        // 숫자를 고칠 때마다 불리므로, 켠 적이 없으면 시간이 걸리는 오디오 정리를 하지 않는다.
        guard let silence else { return }
        silence.stop()
        self.silence = nil
        if let observer { NotificationCenter.default.removeObserver(observer) }
        observer = nil
        try? AVAudioSession.sharedInstance().setActive(false, options: .notifyOthersOnDeactivation)
    }

    var isRunning: Bool { silence?.isPlaying ?? false }

    /// `afterLastBeep`는 마지막 비프음이 끝나는 휴식 종료 0.5초 전에 불린다.
    func scheduleBeeps(until end: Date, afterLastBeep: @escaping @MainActor () -> Void) {
        cancelBeeps()
        let now = Date()
        for beep in RestBeeps.delays(until: end, from: now) {
            schedule(after: beep.delay) { [weak self] in
                self?.play(beep.mark == 10 ? self?.low : self?.high)
            }
        }
        schedule(after: max(0, end.timeIntervalSince(now) - 0.5), afterLastBeep)
    }

    private func cancelBeeps() {
        timers.forEach { $0.cancel() }
        timers = []
    }

    private func play(_ player: AVAudioPlayer?) {
        player?.currentTime = 0
        player?.play()
    }

    private func schedule(after delay: TimeInterval, _ action: @escaping @MainActor () -> Void) {
        let timer = DispatchSource.makeTimerSource(flags: .strict, queue: .main)
        timer.schedule(deadline: .now() + delay, leeway: .milliseconds(10))
        timer.setEventHandler { MainActor.assumeIsolated { action() } }
        timer.resume()
        timers.append(timer)
    }

    /// 부드럽게 시작해 서서히 사라지는 짧은 음을 WAV로 만든다. frequency가 0이면 무음.
    private static func tone(frequency: Double, seconds: Double) -> Data {
        let rate = 44_100
        let count = Int(Double(rate) * seconds)
        var data = Data()
        func append<T: FixedWidthInteger>(_ value: T) {
            withUnsafeBytes(of: value.littleEndian) { data.append(contentsOf: $0) }
        }
        data.append(contentsOf: Array("RIFF".utf8)); append(UInt32(36 + count * 2))
        data.append(contentsOf: Array("WAVEfmt ".utf8)); append(UInt32(16))
        append(UInt16(1)); append(UInt16(1)); append(UInt32(rate)); append(UInt32(rate * 2))
        append(UInt16(2)); append(UInt16(16))
        data.append(contentsOf: Array("data".utf8)); append(UInt32(count * 2))
        for i in 0..<count {
            let t = Double(i) / Double(rate)
            let attack = min(1, t / 0.02)
            let release = min(1, (seconds - t) / 0.05)
            let sample = frequency == 0 ? 0 : sin(2 * .pi * frequency * t) * 0.4 * attack * release * exp(-6 * t)
            append(Int16(sample * Double(Int16.max)))
        }
        return data
    }
}
