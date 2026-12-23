import SwiftUI
import UIKit
import WorkoutCore

/// 끌어서 순서를 바꾸는 틀. 끄는 동안 모든 항목을 한 줄씩 접어 보인다.
/// `content`는 각 항목에서 손가락으로 누를 부분에 `.modifier(handle(순서))`를 붙인다.
/// 꾹 눌러야 움직이고, `.modifier(handle(순서).immediate)`면 누르자마자 끌 수 있다.
struct Reorderable<Content: View>: View {
    let names: [String]
    let onMove: (Int, Int) -> Void
    @ViewBuilder let content: (@escaping (Int) -> ReorderHandle) -> Content

    private struct Drag: Equatable {
        var from: Int
        var start: CGFloat
        var y: CGFloat
    }

    @State private var drag = UserDefaults.standard.string(forKey: "demo") == "reorder" ? Drag(from: 0, start: 130, y: 225) : nil
    @State private var frame = CGRect.zero

    var body: some View {
        content(handle)
            .onGeometryChange(for: CGRect.self) { $0.frame(in: .global) } action: { frame = $0 }
            .overlay { if let drag { list(drag) } }
            .sensoryFeedback(.impact, trigger: drag?.from) { _, new in new != nil }
            .sensoryFeedback(.selection, trigger: drag.map(target))
    }

    private func layout(_ drag: Drag) -> ReorderLayout {
        ReorderLayout(count: names.count, from: drag.from, touch: drag.start, height: frame.height)
    }

    private func target(_ drag: Drag) -> Int { layout(drag).target(at: drag.y) }

    private func handle(_ index: Int) -> ReorderHandle {
        ReorderHandle(count: names.count, index: index, onMove: onMove) { state, y in
            let y = y - frame.minY
            switch state {
            case .began:
                drag = Drag(from: index, start: y, y: y)
            case .changed:
                drag?.y = y
            case .ended:
                guard let drag else { return }
                self.drag = nil
                let target = self.target(drag)
                if target != drag.from { onMove(drag.from, target) }
            default:
                drag = nil
            }
        }
    }

    private func list(_ drag: Drag) -> some View {
        let layout = self.layout(drag)
        let target = self.target(drag)
        return ZStack {
            Color.page
            ForEach(Array(names.enumerated()), id: \.offset) { index, name in
                let isMoving = index == drag.from
                row(name, isMoving: isMoving, height: layout.rowHeight)
                    .position(x: frame.width / 2,
                              y: isMoving ? drag.y : layout.center(ofSlot: layout.slot(of: index, moving: drag.from, to: target)))
                    .zIndex(isMoving ? 1 : 0)
                    .animation(isMoving ? nil : .easeOut(duration: 0.18), value: target)
            }
        }
        .accessibilityHidden(true)
    }

    private func row(_ name: String, isMoving: Bool, height: CGFloat) -> some View {
        HStack(spacing: 12) {
            FigureView(exercise: name, size: max(16, height - 18))
            Text(name).font(.callout.weight(.bold)).lineLimit(1)
            Spacer()
            Image(systemName: "equal").foregroundStyle(Color.muted)
        }
        .padding(.horizontal, 12)
        .frame(height: height - 6)
        .background(isMoving ? Color.control : Color.card, in: RoundedRectangle(cornerRadius: 14))
        .shadow(color: .black.opacity(isMoving ? 0.3 : 0), radius: 8, y: 4)
        .padding(.horizontal, 20)
    }
}

struct ReorderHandle: ViewModifier {
    let count: Int
    let index: Int
    let onMove: (Int, Int) -> Void
    let onPress: (UIGestureRecognizer.State, CGFloat) -> Void
    private var isImmediate = false

    init(count: Int, index: Int, onMove: @escaping (Int, Int) -> Void,
         onPress: @escaping (UIGestureRecognizer.State, CGFloat) -> Void) {
        self.count = count
        self.index = index
        self.onMove = onMove
        self.onPress = onPress
    }

    /// 기다리지 않고 위아래로 바로 끌 수 있는 손잡이
    var immediate: ReorderHandle {
        var copy = self
        copy.isImmediate = true
        return copy
    }

    func body(content: Content) -> some View {
        content
            .contentShape(Rectangle())
            .gesture(LongPressDrag(isEnabled: count > 1 && !isImmediate, onChange: onPress))
            .gesture(VerticalPan(isEnabled: count > 1 && isImmediate, onChange: onPress))
            .accessibilityElement(children: .combine)
            .accessibilityActions {
                if index > 0 { Button("위로 옮기기") { onMove(index, index - 1) } }
                if index < count - 1 { Button("아래로 옮기기") { onMove(index, index + 1) } }
            }
    }
}

/// 세로 스크롤·좌우 메뉴 넘기기와 섞이지 않도록 UIKit의 길게 누르기를 쓴다.
private struct LongPressDrag: UIGestureRecognizerRepresentable {
    let isEnabled: Bool
    let onChange: (UIGestureRecognizer.State, CGFloat) -> Void

    func makeUIGestureRecognizer(context: Context) -> UILongPressGestureRecognizer {
        let press = UILongPressGestureRecognizer()
        press.minimumPressDuration = 0.35
        press.isEnabled = isEnabled
        return press
    }

    func updateUIGestureRecognizer(_ recognizer: UILongPressGestureRecognizer, context: Context) {
        recognizer.isEnabled = isEnabled
    }

    func handleUIGestureRecognizerAction(_ recognizer: UILongPressGestureRecognizer, context: Context) {
        onChange(recognizer.state, context.converter.location(in: .global).y)
    }
}

/// 손잡이를 위아래로 끌 때 바로 시작한다. 옆으로 밀면 줄의 밀어서 삭제에 넘긴다.
private struct VerticalPan: UIGestureRecognizerRepresentable {
    let isEnabled: Bool
    let onChange: (UIGestureRecognizer.State, CGFloat) -> Void

    final class Coordinator: NSObject, UIGestureRecognizerDelegate {
        func gestureRecognizerShouldBegin(_ recognizer: UIGestureRecognizer) -> Bool {
            guard let pan = recognizer as? UIPanGestureRecognizer else { return false }
            let speed = pan.velocity(in: nil)
            return abs(speed.y) >= abs(speed.x)
        }

        /// 화면 스크롤은 이 동작을 기다린다. 밀어서 삭제까지 기다리게 하면 서로 기다리느라 둘 다 멈춘다.
        func gestureRecognizer(_ recognizer: UIGestureRecognizer,
                               shouldBeRequiredToFailBy other: UIGestureRecognizer) -> Bool {
            other is UIPanGestureRecognizer && other.name != HorizontalPan.name
        }
    }

    func makeCoordinator(converter: CoordinateSpaceConverter) -> Coordinator { Coordinator() }

    func makeUIGestureRecognizer(context: Context) -> UIPanGestureRecognizer {
        let pan = UIPanGestureRecognizer()
        pan.maximumNumberOfTouches = 1
        pan.delegate = context.coordinator
        pan.isEnabled = isEnabled
        return pan
    }

    func updateUIGestureRecognizer(_ recognizer: UIPanGestureRecognizer, context: Context) {
        recognizer.isEnabled = isEnabled
    }

    func handleUIGestureRecognizerAction(_ recognizer: UIPanGestureRecognizer, context: Context) {
        onChange(recognizer.state, context.converter.location(in: .global).y)
    }
}
