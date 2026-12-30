import AVFoundation
import WorkoutCore

/// 휴식하는 동안만 무음을 반복 재생해 앱이 잠금 중에도 깨어 있게 하고, 끝나기 전에는 비프음을, 0초에는 끝났다는 소리를 낸다.
/// iOS는 백그라운드에서 소리를 재생 중인 앱의 잠금화면 갱신을 막으므로, 끝난 소리가 다 울리면 반드시 멈춘다.
/// `.playback`이라 무음 모드에서도 울리고, `.mixWithOthers`라 듣던 음악은 끊기지 않는다.
@MainActor
final class BeepPlayer {
    /// 설정의 휴식음 크기(0~100). 50이 기본 크기, 100이 그 두 배, 0은 소리 없음
    nonisolated static let volumeKey = "beepVolume"
    static var volume: Int { UserDefaults.standard.object(forKey: volumeKey) as? Int ?? 50 }

    private var silence: AVAudioPlayer?
    private var low: AVAudioPlayer?
    private var high: AVAudioPlayer?
    private var finish: AVAudioPlayer?
    /// 끝난 소리가 다 울리는 시각. 그 전에는 소리를 끄지 않는다.
    private var finishEndsAt = Date.distantPast
    private var timers: [DispatchSourceTimer] = []
    private var observer: NSObjectProtocol?

    // 소리를 만드는 데 시간이 걸려 휴식할 때마다 새로 만들지 않고 한 번만 만든다.
    private static let quiet = tone([], seconds: 1)
    private static let lowTone = tone([(523.25, 0)], seconds: 0.45)
    private static let highTone = tone([(659.25, 0)], seconds: 0.45)
    /// 앞의 짧은 한 음과 헷갈리지 않게 더 높은 두 음을 이어서 길게 울린다.
    private static let finishTone = tone([(783.99, 0), (1046.5, 0.18)], seconds: 0.9, fade: 2.2)

    func start() throws {
        guard !isRunning else { return }
        stop()
        let session = AVAudioSession.sharedInstance()
        try session.setCategory(.playback, options: [.mixWithOthers])
        try session.setActive(true)
        silence = try AVAudioPlayer(data: Self.quiet)
        silence?.numberOfLoops = -1
        low = try AVAudioPlayer(data: Self.lowTone)
        high = try AVAudioPlayer(data: Self.highTone)
        finish = try AVAudioPlayer(data: Self.finishTone)
        low?.prepareToPlay()
        high?.prepareToPlay()
        finish?.prepareToPlay()
        silence?.play()

        // 전화 등으로 끊겼다가 돌아오면 다시 재생한다. 끝난 소리가 울리는 중에 다시 켜면 앞의 것이 남아 있다.
        if let observer { NotificationCenter.default.removeObserver(observer) }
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
        let left = finishEndsAt.timeIntervalSinceNow
        if left > 0 {
            schedule(after: left) { [weak self] in self?.stop() }
            return
        }
        silence.stop()
        self.silence = nil
        if let observer { NotificationCenter.default.removeObserver(observer) }
        observer = nil
        // 듣던 음악을 끊은 적이 없으므로 다른 앱에 다시 재생하라고 알리지 않는다. 알리면 음악 앱이 소리를 다시 잡을 수 있다.
        try? AVAudioSession.sharedInstance().setActive(false)
    }

    /// 3, 2, 1초에 나는 소리와 끝난 소리를 이어서 들려준다. 쉬는 중이면 예약한 소리를 건드리지 않고 끝난 소리만 낸다.
    func preview(isBusy: Bool) throws {
        guard !isBusy else { return play(finish) }
        try start()
        cancelBeeps()
        for index in 0..<3 {
            schedule(after: Double(index) * 0.6) { [weak self] in self?.play(self?.high) }
        }
        schedule(after: 1.8) { [weak self] in
            guard let self else { return }
            self.playFinish()
            self.stop()
        }
    }

    var isRunning: Bool { silence?.isPlaying ?? false }

    /// 끝난 소리가 다 울릴 때까지 기다린다.
    func waitForFinishSound() async {
        try? await Task.sleep(for: .seconds(max(0, finishEndsAt.timeIntervalSinceNow) + 0.05))
    }

    /// `onEnd`는 끝난 소리가 울리기 시작하는 0초에 불린다.
    func scheduleBeeps(until end: Date, onEnd: @escaping @MainActor () -> Void) {
        cancelBeeps()
        let now = Date()
        for beep in RestBeeps.delays(until: end, from: now) {
            schedule(after: beep.delay) { [weak self] in
                self?.play(beep.mark == 10 ? self?.low : self?.high)
            }
        }
        schedule(after: max(0, end.timeIntervalSince(now))) { [weak self] in
            self?.playFinish()
            onEnd()
        }
    }

    private func cancelBeeps() {
        timers.forEach { $0.cancel() }
        timers = []
    }

    private func playFinish() {
        guard let finish else { return }
        play(finish)
        finishEndsAt = Date(timeIntervalSinceNow: finish.duration + 0.1)
    }

    private func play(_ player: AVAudioPlayer?) {
        player?.volume = Float(Self.volume) / 100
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

    /// 부드럽게 시작해 서서히 사라지는 짧은 음을 WAV로 만든다. 음마다 높이와 시작하는 때를 주고, 음이 없으면 무음. fade가 작을수록 여운이 길다.
    /// 폰 스피커와 귀에 잘 들리는 두 배, 세 배 높이의 소리를 섞어, 같은 볼륨에서도 한 가지 소리만 낼 때보다 크게 들린다.
    private static func tone(_ notes: [(frequency: Double, start: Double)], seconds: Double, fade: Double = 3.3) -> Data {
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
            let release = min(1, (seconds - t) / 0.05)
            var sample = 0.0
            for (index, note) in notes.enumerated() where t >= note.start {
                // 다음 음이 시작되면 앞의 음을 빨리 줄여, 겹쳐서 찌그러지지 않게 한다.
                let over = index + 1 < notes.count ? max(0, t - notes[index + 1].start) : 0
                let t = t - note.start, angle = 2 * .pi * note.frequency * t
                let wave = sin(angle) + 0.35 * cos(2 * angle) + 0.35 * sin(3 * angle)
                sample += wave * min(1, t / 0.02) * release * exp(-fade * t - 25 * over)
            }
            // 두 음이 겹쳐 너무 커지는 곳만 부드럽게 누른다.
            if abs(sample) > 0.75 { sample = (sample < 0 ? -1 : 1) * (0.75 + 0.25 * tanh((abs(sample) - 0.75) / 0.25)) }
            append(Int16(sample * Double(Int16.max)))
        }
        return data
    }
}
