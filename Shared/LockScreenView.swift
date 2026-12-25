import ActivityKit
import AppIntents
import SwiftUI

extension WorkoutAttributes.ContentState {
    /// 휴식 중일 때만 값이 있다. staleDate를 휴식 종료 시각으로 잡으므로,
    /// 앱이 갱신하지 못해도 isStale이 되면 완료 화면으로 바뀐다.
    func activeRest(isStale: Bool) -> ClosedRange<Date>? {
        guard !isStale, let start = restStartedAt, let end = restEndsAt, start < end else { return nil }
        return start...end
    }
}

/// 잠금화면에 그려지는 내용. iOS가 높이를 160pt로 제한하므로 그 안에 들어가야 한다.
struct LockScreenView: View {
    let workoutName: String
    let state: WorkoutAttributes.ContentState
    let isStale: Bool

    var body: some View {
        let rest = state.activeRest(isStale: isStale)
        let accent = DarkAccent(rawValue: state.accent ?? "") ?? .blue
        VStack(alignment: .leading, spacing: 6) {
            HStack {
                Text("근력노트 · \(workoutName)").lineLimit(1)
                Spacer()
                clock.monospacedDigit().multilineTextAlignment(.trailing).frame(width: 70, alignment: .trailing)
            }
            .font(.caption)
            .foregroundStyle(Color.ink.opacity(0.75))

            Text(state.exercise).font(.headline).lineLimit(1).minimumScaleFactor(0.7)

            HStack(alignment: .center) {
                VStack(alignment: .leading, spacing: 1) {
                    Text(caption(isResting: rest != nil))
                        .font(.caption).foregroundStyle(Color.ink.opacity(0.75))
                    Text(state.detail).font(.subheadline)
                }
                .lineLimit(1)
                Spacer()
                if let rest {
                    Text(timerInterval: rest, countsDown: true)
                        .font(.system(size: 32, weight: .heavy).monospacedDigit())
                        .foregroundStyle(accent.text)
                        .multilineTextAlignment(.trailing)
                        .frame(width: 96, alignment: .trailing)
                }
            }

            // 0:00이 된 뒤 iOS가 화면을 바꿔 주기까지 몇 초 걸린다. 기다리지 않도록 휴식 중에도 완료를 둔다.
            if !state.finished || rest != nil {
                HStack(spacing: 6) {
                    if rest != nil, state.isHolding != true {
                        control("−10초", AdjustRestIntent(seconds: -10)).frame(width: 58)
                        control("+10초", AdjustRestIntent(seconds: 10)).frame(width: 58)
                        control("휴식 종료", SkipRestIntent()).frame(width: 70)
                    }
                    if !state.finished {
                        control(state.isHolding == true && rest != nil ? "버티기 종료" : "완료", CompleteSetIntent(), background: accent.fill, foreground: accent.onFill)
                    }
                }
            }
        }
        .foregroundStyle(Color.ink)
        .padding(.horizontal, 16)
        .padding(.vertical, 12)
        // 글자를 크게 설정해도 높이 제한을 넘어 잘리지 않게 한다.
        .dynamicTypeSize(...DynamicTypeSize.large)
    }

    private func caption(isResting: Bool) -> String {
        if state.isWaiting == true { return isResting ? "휴식 중" : "자유 운동 중" }
        if state.finished { return "수고하셨습니다" }
        return !isResting ? "지금 할 세트" : state.isHolding == true ? "버티는 중" : "다음 세트"
    }

    private var clock: Text {
        if let start = state.clockStart { return Text(start, style: .timer) }
        return Text(state.pausedClock)
    }

    private func control(_ label: String, _ intent: some LiveActivityIntent,
                         background: Color = .ink.opacity(0.14), foreground: Color = .ink) -> some View {
        Button(intent: intent) {
            Text(label)
                .font(.footnote.bold())
                .lineLimit(1)
                .foregroundStyle(foreground)
                .frame(maxWidth: .infinity, minHeight: 40)
                .background(background, in: RoundedRectangle(cornerRadius: 12))
        }
        .buttonStyle(.plain)
    }
}
