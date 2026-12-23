import SwiftUI
import UIKit

/// 왼쪽으로 밀면 오른쪽에 삭제 버튼이 나오는 줄
struct SwipeToDelete<Content: View>: View {
    @Binding var isOpen: Bool
    let label: String
    let onDelete: () -> Void
    @ViewBuilder let content: Content

    private let width: CGFloat = 84
    @State private var drag: CGFloat?

    var body: some View {
        let offset = min(0, max(-width * 1.3, (isOpen ? -width : 0) + (drag ?? 0)))
        content
            .background(Color.card)
            .contentShape(Rectangle())
            .offset(x: offset)
            .background(alignment: .trailing) {
                if offset < 0 {
                    Button(action: onDelete) {
                        Image(systemName: "trash").font(.title3).foregroundStyle(.white)
                            .frame(width: -offset)
                            .frame(maxHeight: .infinity)
                            .background(Color.danger)
                            .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                    .accessibilityLabel(label)
                }
            }
            .clipped()
            .gesture(HorizontalPan(isOpen: isOpen) { state, x in
                switch state {
                case .began, .changed:
                    drag = x
                default:
                    withAnimation(.easeOut(duration: 0.2)) {
                        if state == .ended { isOpen = (isOpen ? -width : 0) + x < -width / 2 }
                        drag = nil
                    }
                }
            })
    }
}

/// 닫힌 줄에서는 왼쪽, 열린 줄에서는 양쪽으로 밀 때만 반응한다. 그 밖의 방향은 세로 스크롤과 메뉴 넘기기에 넘긴다.
struct HorizontalPan: UIGestureRecognizerRepresentable {
    static let name = "swipeToDelete"
    let isOpen: Bool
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
        context.coordinator.isOpen = isOpen
        return pan
    }

    func updateUIGestureRecognizer(_ recognizer: UIPanGestureRecognizer, context: Context) {
        context.coordinator.isOpen = isOpen
    }

    func handleUIGestureRecognizerAction(_ recognizer: UIPanGestureRecognizer, context: Context) {
        onChange(recognizer.state, recognizer.translation(in: nil).x)
    }
}
