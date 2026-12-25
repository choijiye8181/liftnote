#if DEBUG
import QuartzCore

/// 움직임 하나가 걸린 시간과, 그동안 화면이 가장 오래 멈춰 있던 시간. 속도 시험이 읽도록 파일에 남긴다.
@MainActor final class MotionMeter: NSObject {
    static let shared = MotionMeter()
    private var link: CADisplayLink?
    private var start = 0.0, end = 0.0, last = 0.0, longest = 0.0
    private var frames = 0

    func begin() {
        guard UserDefaults.standard.string(forKey: "motionFile") != nil else { return }
        link?.invalidate()
        start = CACurrentMediaTime()
        (last, longest, frames) = (start, 0, 0)
        link = CADisplayLink(target: self, selector: #selector(tick))
        link?.add(to: .main, forMode: .common)
    }

    @objc private func tick() {
        let now = CACurrentMediaTime()
        longest = max(longest, now - last)
        last = now
        frames += 1
    }

    /// 끝난 뒤 화면을 다시 그리느라 멈추는 것까지 보려고 조금 더 잰다.
    func finish() {
        guard let link else { return }
        end = CACurrentMediaTime()
        Task {
            try? await Task.sleep(for: .milliseconds(200))
            guard link === self.link, let file = UserDefaults.standard.string(forKey: "motionFile") else { return }
            tick()
            link.invalidate()
            self.link = nil
            let old = (try? String(contentsOfFile: file, encoding: .utf8)) ?? ""
            try? (old + "\(end - start) \(longest) \(frames)\n").write(toFile: file, atomically: true, encoding: .utf8)
        }
    }
}
#endif
