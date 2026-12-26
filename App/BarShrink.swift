import SwiftUI

/// 운동하지 않을 때 목록을 내리면 메뉴가 작아지고, 올리거나 누르면 원래 크기로 돌아온다.
/// 운동 중에는 메뉴 왼쪽에 원이 있고 크기가 바뀌지 않는다.
@MainActor final class BarShrink: ObservableObject {
    static let shared = BarShrink()

    @Published private(set) var isSmall = false
    private var isMoving = false
    private var turn = 0

    /// 큰 바가 자리를 잡고 있는지. 이때 잰 높이만 목록 아래 여백으로 쓴다.
    /// 작아진 높이를 쓰면 목록 끝에서 여백이 줄어 저절로 올라가고, 그래서 바가 다시 커지기를 되풀이한다.
    var isSettled: Bool { !isSmall && !isMoving }

    func set(_ small: Bool) {
        // 화면을 보지 않고 쓸 때는 버튼이 사라지지 않아야 한다.
        guard small != isSmall, !small || (WorkoutStore.shared.workout == nil && !UIAccessibility.isVoiceOverRunning) else { return }
        guard WorkoutMotion.isOn else {
            isSmall = small
            return
        }
        turn += 1
        let mine = turn
        isMoving = true
        withAnimation(.smooth(duration: 0.35), completionCriteria: .removed) { isSmall = small } completion: {
            if mine == self.turn { self.isMoving = false }
        }
    }

    /// 바의 내용이 바뀌거나 다른 화면이 덮을 때 움직임 없이 원래 크기로 둔다.
    func reset() {
        turn += 1
        isMoving = false
        if isSmall { isSmall = false }
    }
}

extension EnvironmentValues {
    /// 아래로 내리면 바가 작아지는 메뉴 화면인지
    @Entry var shrinksBar = false
}

/// 세로 목록을 손으로 내리고 올리는 방향을 바에 알린다.
struct ShrinksBar: ViewModifier {
    @Environment(\.shrinksBar) private var isMenu
    /// 바가 떠 있는 화면인지. 메뉴에서 올라온 창의 목록은 바와 상관없다.
    let hasBar: Bool
    @State private var track = Track()

    private final class Track {
        var last: CGFloat = 0
        /// 같은 방향으로 이어서 움직인 거리
        var run: CGFloat = 0
        var isTouched = false
    }

    func body(content: Content) -> some View {
        let isOn = isMenu && hasBar
        content
            .onScrollPhaseChange { _, phase in
                track.isTouched = phase != .idle && phase != .animating
                track.run = 0
            }
            .onScrollGeometryChange(for: CGFloat.self) { scroll in
                // 끝에서 튕기는 움직임은 방향으로 세지 않는다.
                let room = scroll.contentSize.height + scroll.contentInsets.top + scroll.contentInsets.bottom - scroll.containerSize.height
                return min(max(0, room), max(0, scroll.contentOffset.y + scroll.contentInsets.top))
            } action: { _, y in
                let step = y - track.last
                track.last = y
                guard isOn else { return }
                track.run = step * track.run >= 0 ? track.run + step : step
                if y < 10 {
                    BarShrink.shared.set(false)
                } else if track.isTouched, abs(track.run) > 14 {
                    BarShrink.shared.set(track.run > 0)
                }
            }
    }
}

/// 메뉴 위에 떠 있는 바들. 크기가 바뀔 때 이 안만 다시 그린다.
struct ShrinkReader<Content: View>: View {
    @ObservedObject private var shrink = BarShrink.shared
    @ViewBuilder let content: (Bool) -> Content

    var body: some View { content(shrink.isSmall) }
}

/// 운동 중임을 알리는 원의 형광 바탕. 2초마다 옅어졌다 돌아온다. ‘움직임 효과’를 끄면 멈춘다.
struct LiveBackground: View {
    @AppStorage(WorkoutMotion.key) private var moves = true
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        #if DEBUG
        // 끝나지 않는 움직임이 있으면 화면 시험이 누를 때마다 기다려서, 시험에서는 필요할 때만 켠다.
        let isAllowed = UserDefaults.standard.string(forKey: "breathes") != "NO"
        #else
        let isAllowed = true
        #endif
        Color.live.overlay { Breath(isOn: moves && !reduceMotion && isAllowed) }
    }
}

/// 옅은 색을 천천히 덮었다 걷는다. 앱이 화면을 다시 그리지 않고 시스템이 움직이게 해 배터리를 아낀다.
private struct Breath: UIViewRepresentable {
    let isOn: Bool

    func makeUIView(context: Context) -> UIView {
        let view = UIView()
        view.backgroundColor = UIColor(Color.liveFaded)
        view.layer.opacity = 0
        view.isUserInteractionEnabled = false
        return view
    }

    func updateUIView(_ view: UIView, context: Context) {
        guard isOn else { return view.layer.removeAnimation(forKey: "breath") }
        guard view.layer.animation(forKey: "breath") == nil else { return }
        let breath = CABasicAnimation(keyPath: "opacity")
        breath.fromValue = 0
        breath.toValue = 0.9
        breath.duration = 1
        breath.autoreverses = true
        breath.repeatCount = .infinity
        breath.timingFunction = CAMediaTimingFunction(name: .easeInEaseOut)
        // 다른 앱에 다녀와도 이어서 움직인다.
        breath.isRemovedOnCompletion = false
        view.layer.add(breath, forKey: "breath")
    }
}
