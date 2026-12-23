import ActivityKit
import Foundation
import SwiftUI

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
    }

    var workoutName: String
}

extension Color {
    /// 버튼처럼 흰 글자를 얹는 파란 바탕
    static let accentBlue = adaptive(0x2F5A8C, dark: 0x2F74C8)
    /// 바탕 위에 쓰는 파란 글자·선. 어두운 바탕에서도 읽히도록 더 밝다.
    static let accentText = adaptive(0x2F5A8C, dark: 0x7ABCFF)
    static let page = adaptive(0xD9DCE1, dark: 0x1F252B)
    static let card = adaptive(0xE8EAED, dark: 0x2A333C)
    static let control = adaptive(0xCDD1D8, dark: 0x3B4753)
    static let ink = adaptive(0x1F2630, dark: 0xF2F4F6)
    static let muted = adaptive(0x48515D, dark: 0xA9B4C0)
    static let danger = adaptive(0x963224, dark: 0xC0392B)
    static let dangerText = adaptive(0x963224, dark: 0xFF9A8F)

    private static func adaptive(_ light: UInt32, dark: UInt32) -> Color {
        func color(_ hex: UInt32) -> UIColor {
            UIColor(red: CGFloat(hex >> 16 & 0xFF) / 255, green: CGFloat(hex >> 8 & 0xFF) / 255,
                    blue: CGFloat(hex & 0xFF) / 255, alpha: 1)
        }
        return Color(uiColor: UIColor { $0.userInterfaceStyle == .dark ? color(dark) : color(light) })
    }
}
