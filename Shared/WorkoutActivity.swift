import ActivityKit
import Foundation

/// 잠금화면에 보여줄 내용. App Group 없이 ActivityKit으로만 앱에서 위젯으로 전달한다.
struct WorkoutAttributes: ActivityAttributes {
    struct ContentState: Codable, Hashable {
        var exercise: String
        var detail: String
        var restStartedAt: Date?
        var restEndsAt: Date?
        var finished: Bool
        /// 운동 시간이 흐르는 중이면 세기 시작할 시각, 멈췄으면 nil
        var clockStart: Date?
        var pausedClock: String
        /// 위젯은 앱의 설정을 읽지 못해 강조색을 함께 보낸다.
        var accent: String?
        /// 휴식이 아니라 버티기 시간을 재는 중이면 true
        var isHolding: Bool?
        /// 할 세트가 없어 다음 운동을 추가하기를 기다리는 중이면 true
        var isWaiting: Bool?
    }

    var workoutName: String
}
