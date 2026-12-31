import SwiftUI
import UIKit

/// 줄을 밀면 나오는 버튼 하나
struct SwipeAction: Identifiable {
    /// 소리 내어 읽을 이름
    let label: String
    let icon: String
    /// 그림 아래에 적는 글자. 없으면 그림만 보인다.
    var title: String?
    var color = Color.danger
    let run: () -> Void
    var id: String { label }
}

/// 왼쪽으로 밀면 오른쪽에 버튼이 나오는 줄
/// `content`는 밀 수 있는 부분을 정할 때 받은 동작을 붙인다. `slidesAnywhere`면 줄 어디를 밀어도 된다.
struct SwipeRow<Content: View>: View {
    @Binding var isOpen: Bool
    let actions: [SwipeAction]
    var radius: CGFloat = 0
    var slidesAnywhere = true
    @ViewBuilder let content: (HorizontalPan) -> Content

    @State private var drag: CGFloat?

    private var width: CGFloat { actions.count == 1 ? 84 : 74 * CGFloat(actions.count) }
    private var offset: CGFloat { min(0, max(-width * 1.3, (isOpen ? -width : 0) + (drag ?? 0))) }

    var body: some View {
        if slidesAnywhere { row.gesture(pan) } else { row }
    }

    private var row: some View {
        content(pan)
            .contentShape(Rectangle())
            .offset(x: offset)
            .background(alignment: .trailing) {
                if offset < 0 {
                    HStack(spacing: 0) {
                        ForEach(actions) { action in
                            Button(action: action.run) {
                                VStack(spacing: 4) {
                                    Image(systemName: action.icon).font(.title3)
                                    if let title = action.title { Text(title).font(.caption.weight(.bold)).lineLimit(1).fixedSize() }
                                }
                                .foregroundStyle(.white)
                                .frame(width: -offset / CGFloat(actions.count))
                                .frame(maxHeight: .infinity)
                                .background(action.color)
                                .contentShape(Rectangle())
                            }
                            .buttonStyle(.plain)
                            .accessibilityLabel(action.label)
                        }
                    }
                }
            }
            .clipShape(RoundedRectangle(cornerRadius: radius))
    }

    private var pan: HorizontalPan {
        HorizontalPan(isOpen: isOpen) { state, x in
            switch state {
            case .began, .changed:
                drag = x
            default:
                withAnimation(.easeOut(duration: 0.2)) {
                    if state == .ended { isOpen = (isOpen ? -width : 0) + x < -width / 2 }
                    drag = nil
                }
            }
        }
    }
}

/// 왼쪽으로 밀면 오른쪽에 삭제 버튼이 나오는 줄
struct SwipeToDelete<Content: View>: View {
    @Binding var isOpen: Bool
    let label: String
    let onDelete: () -> Void
    @ViewBuilder let content: Content

    var body: some View {
        SwipeRow(isOpen: $isOpen, actions: [SwipeAction(label: label, icon: "trash", run: onDelete)]) { _ in
            content.background(Color.card)
        }
    }
}

/// 닫힌 줄에서는 왼쪽, 열린 줄에서는 양쪽으로 밀 때만 반응한다. 그 밖의 방향은 세로 스크롤과 메뉴 넘기기에 넘긴다.
struct HorizontalPan: UIGestureRecognizerRepresentable {
    static let name = "swipeToDelete"
    let isOpen: Bool
    var isEnabled = true
    let onChange: (UIGestureRecognizer.State, CGFloat) -> Void

    final class Coordinator: NSObject, UIGestureRecognizerDelegate {
        var isOpen = false

        func gestureRecognizerShouldBegin(_ recognizer: UIGestureRecognizer) -> Bool {
            guard let pan = recognizer as? UIPanGestureRecognizer else { return false }
            let speed = pan.velocity(in: nil)
            return abs(speed.x) > abs(speed.y) && (isOpen || speed.x < 0)
        }

        /// 스크롤 화면들은 이 동작이 아니라고 정해진 뒤에 움직인다.
        func gestureRecognizer(_ recognizer: UIGestureRecognizer,
                               shouldBeRequiredToFailBy other: UIGestureRecognizer) -> Bool {
            other is UIPanGestureRecognizer
        }
    }

    func makeCoordinator(converter: CoordinateSpaceConverter) -> Coordinator { Coordinator() }

    func makeUIGestureRecognizer(context: Context) -> UIPanGestureRecognizer {
        let pan = UIPanGestureRecognizer()
        pan.name = Self.name
        pan.maximumNumberOfTouches = 1
        pan.delegate = context.coordinator
        pan.isEnabled = isEnabled
        context.coordinator.isOpen = isOpen
        return pan
    }

    func updateUIGestureRecognizer(_ recognizer: UIPanGestureRecognizer, context: Context) {
        recognizer.isEnabled = isEnabled
        context.coordinator.isOpen = isOpen
    }

    func handleUIGestureRecognizerAction(_ recognizer: UIPanGestureRecognizer, context: Context) {
        onChange(recognizer.state, recognizer.translation(in: nil).x)
    }
}
