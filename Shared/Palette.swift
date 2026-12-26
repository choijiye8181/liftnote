import SwiftUI

/// 어두운 화면에서 쓰는 강조색. 밝은 화면은 언제나 파란색이다.
enum DarkAccent: String, CaseIterable {
    case blue, amber

    static let key = "darkAccent"
    static var current: DarkAccent { DarkAccent(rawValue: UserDefaults.standard.string(forKey: key) ?? "") ?? .blue }

    var name: String { self == .blue ? "파란색" : "앰버" }

    /// 버튼처럼 글자를 얹는 강조 바탕
    var fill: Color { .adaptive(0x2F5A8C, dark: self == .blue ? 0x2F74C8 : 0xF0B252) }
    /// `fill` 위에 얹는 글자
    var onFill: Color { .adaptive(0xFFFFFF, dark: self == .blue ? 0xFFFFFF : 0x1A1F24) }
    /// 바탕 위에 쓰는 강조 글자·선. 어두운 바탕에서도 읽히도록 더 밝다.
    var text: Color { .adaptive(0x2F5A8C, dark: self == .blue ? 0x7ABCFF : 0xF0B252) }
}

/// 강조색을 따르는 색은 설정을 바꾸면 달라지므로 쓸 때마다 만든다.
extension Color {
    static var accentFill: Color { DarkAccent.current.fill }
    static var onAccent: Color { DarkAccent.current.onFill }
    static var accentText: Color { DarkAccent.current.text }
    // 앰버는 꼭 눌러야 하는 버튼과 지금 할 세트에만 쓰고, 아래 셋은 무채색으로 물러난다.
    /// 글자만 있는 버튼, 메뉴, 그래프 선
    static var link: Color { .adaptive(0x2F5A8C, dark: isAmber ? 0xD5DBE2 : 0x7ABCFF) }
    /// 고른 날짜처럼 흰 글자를 얹는 바탕
    static var selected: Color { .adaptive(0x2F5A8C, dark: isAmber ? 0x4A5866 : 0x2F74C8) }
    /// 막대 그래프
    static var bar: Color { .adaptive(0x2F5A8C, dark: isAmber ? 0x8C99A7 : 0x2F74C8) }
    /// 고른 줄이나 안내처럼 옅게 강조하는 바탕
    static var soft: Color { .adaptive(0xD3DEEA, dark: isAmber ? 0x524C40 : 0x2C4560) }
    /// 오래 쉰 부위처럼 눈길이 가야 하는 곳
    static var warm: Color { .adaptive(0xEADFCF, dark: isAmber ? 0x524C40 : 0x4B3B27) }
    static var warmText: Color { .adaptive(0x7A4A12, dark: isAmber ? 0xF0B252 : 0xF2C48D) }

    /// 메뉴 위에서 진행중인 운동을 알리는 형광색과 그 위의 글자. 밝은 화면과 어두운 화면이 같다.
    static let live = adaptive(0xC6F432, dark: 0xC6F432)
    static let liveFaded = adaptive(0xEEF8C9, dark: 0xEEF8C9)
    static let onLive = adaptive(0x1B2406, dark: 0x1B2406)

    static let page = adaptive(0xDDE0E5, dark: 0x1F252B)
    static let card = adaptive(0xF1F3F5, dark: 0x2A333C)
    static let control = adaptive(0xD0D5DC, dark: 0x3B4753)
    static let ink = adaptive(0x1F2630, dark: 0xF2F4F6)
    static let muted = adaptive(0x48515D, dark: 0xA9B4C0)
    static let fat = adaptive(0xC98A3A, dark: 0xD79A4B)
    static let danger = adaptive(0x963224, dark: 0xC0392B)
    static let dangerText = adaptive(0x963224, dark: 0xFF9A8F)

    private static var isAmber: Bool { DarkAccent.current == .amber }

    fileprivate static func adaptive(_ light: UInt32, dark: UInt32) -> Color {
        func color(_ hex: UInt32) -> UIColor {
            UIColor(red: CGFloat(hex >> 16 & 0xFF) / 255, green: CGFloat(hex >> 8 & 0xFF) / 255,
                    blue: CGFloat(hex & 0xFF) / 255, alpha: 1)
        }
        return Color(uiColor: UIColor { $0.userInterfaceStyle == .dark ? color(dark) : color(light) })
    }
}
