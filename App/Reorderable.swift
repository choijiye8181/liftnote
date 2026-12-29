import SwiftUI
import UIKit
import WorkoutCore

/// 끌어서 순서를 바꾸는 틀. 끄는 동안 모든 항목을 한 줄씩 접어 보인다.
/// 누른 항목은 손가락 아래에 그대로 있고, 위나 아래 끝으로 끌면 목록이 움직여 가려진 줄이 나온다.
/// `content`는 각 항목에서 손가락으로 누를 부분에 `.modifier(handle(순서))`를 붙인다.
/// 꾹 눌러야 움직이고, `.modifier(handle(순서).immediate)`면 누르자마자 끌 수 있다.
struct Reorderable<Content: View>: View {
    let names: [String]
    /// 아래에 떠 있는 바에 가려지는 높이
    var bottom: CGFloat = 0
    let onMove: (Int, Int) -> Void
    @ViewBuilder let content: (@escaping (Int) -> ReorderHandle) -> Content
    @State private var drag = ReorderDrag()

    var body: some View {
        // 손가락을 따라 바뀌는 값은 겹친 목록만 읽어, 움직일 때마다 화면 전체를 다시 그리지 않는다.
        content(handle)
            .onGeometryChange(for: CGRect.self) { $0.frame(in: .global) } action: { drag.frame = $0 }
            .overlay { ReorderList(names: names, bottom: bottom, drag: drag) }
            .onDisappear { drag.cancel() }
            #if DEBUG
            .task {
                guard UserDefaults.standard.string(forKey: "demo") == "reorder" else { return }
                try? await Task.sleep(for: .seconds(1))
                drag.begin(6, count: names.count, y: 330, bottom: bottom)
                drag.move(to: 375)
            }
            #endif
    }

    private func handle(_ index: Int) -> ReorderHandle {
        ReorderHandle(count: names.count, index: index, onMove: onMove) { state, y in
            let y = y - drag.frame.minY
            switch state {
            case .began:
                drag.begin(index, count: names.count, y: y, bottom: bottom)
            case .changed:
                drag.move(to: y)
            case .ended:
                guard let (from, target) = drag.end() else { return }
                if target != from { onMove(from, target) }
            default:
                drag.cancel()
            }
        }
    }
}

/// 끌고 있는 항목과 손가락의 자리
@MainActor @Observable
private final class ReorderDrag {
    @ObservationIgnored var frame = CGRect.zero
    @ObservationIgnored private var start: CGFloat = 0
    /// 손가락을 움직인 적이 있는지. 끝에 있는 항목을 누르기만 했을 때 목록이 움직이지 않게 한다.
    @ObservationIgnored private var hasMoved = false
    @ObservationIgnored private let frames = FrameTicker()
    private(set) var from: Int?
    private(set) var y: CGFloat = 0
    private(set) var layout = ReorderLayout(count: 1, from: 0, touch: 0, height: 0)

    var target: Int? { from == nil ? nil : layout.target(at: y) }

    func begin(_ index: Int, count: Int, y: CGFloat, bottom: CGFloat) {
        (start, hasMoved) = (y, false)
        layout = ReorderLayout(count: count, from: index, touch: y, height: frame.height - bottom)
        self.y = y
        from = index
        frames.start { [weak self] seconds in
            guard let self, hasMoved else { return }
            var new = layout
            new.scroll(touch: self.y, seconds: seconds)
            if new != layout { layout = new }
        }
    }

    func move(to y: CGFloat) {
        guard from != nil else { return }
        self.y = y
        if abs(y - start) > 8 { hasMoved = true }
    }

    func end() -> (from: Int, target: Int)? {
        guard let from, let target else { return nil }
        cancel()
        return (from, target)
    }

    func cancel() {
        frames.stop()
        if from != nil { from = nil }
    }
}

/// 화면을 새로 그릴 때마다 지난 시간을 알려 준다.
@MainActor
private final class FrameTicker: NSObject {
    private var link: CADisplayLink?
    private var last = 0.0
    private var onFrame: ((Double) -> Void)?

    func start(_ onFrame: @escaping (Double) -> Void) {
        stop()
        self.onFrame = onFrame
        last = CACurrentMediaTime()
        link = CADisplayLink(target: self, selector: #selector(tick))
        link?.add(to: .main, forMode: .common)
    }

    func stop() {
        link?.invalidate()
        link = nil
        onFrame = nil
    }

    @objc private func tick() {
        let now = CACurrentMediaTime()
        // 화면이 잠깐 멈췄다 이어져도 목록이 한꺼번에 뛰지 않게 한다.
        onFrame?(min(0.05, now - last))
        last = now
    }
}

/// 끄는 동안 화면을 덮는 한 줄짜리 목록
private struct ReorderList: View {
    let names: [String]
    let bottom: CGFloat
    let drag: ReorderDrag

    var body: some View {
        ZStack {
            if let from = drag.from, let target = drag.target, names.indices.contains(from) {
                GeometryReader { space in
                    let half = ReorderLayout.rowHeight / 2
                    ZStack {
                        Color.page
                        ReorderRows(names: names, from: from, target: target, width: space.size.width)
                            .offset(y: -drag.layout.offset)
                        VStack {
                            if drag.layout.hidesTop { more("chevron.up", from: .top) }
                            Spacer(minLength: 0)
                            if drag.layout.hidesBottom { more("chevron.down", from: .bottom) }
                        }
                        .padding(.bottom, bottom)
                        ReorderRow(name: names[from], number: target + 1, isMoving: true)
                            .position(x: space.size.width / 2, y: min(max(drag.y, half), max(half, space.size.height - bottom - half)))
                    }
                }
                .clipped()
                .accessibilityHidden(true)
            }
        }
        .sensoryFeedback(.impact, trigger: drag.from) { _, new in new != nil }
        .sensoryFeedback(.selection, trigger: drag.target)
    }

    /// 그쪽에 가려진 줄이 더 있다는 표시
    private func more(_ icon: String, from edge: UnitPoint) -> some View {
        Image(systemName: icon).font(.callout.weight(.bold)).foregroundStyle(Color.link)
            .frame(maxWidth: .infinity).frame(height: 40)
            .background(LinearGradient(stops: [.init(color: .page, location: 0.4), .init(color: .page.opacity(0), location: 1)],
                                       startPoint: edge, endPoint: edge == .top ? .bottom : .top))
    }
}

/// 끌고 있지 않은 줄들. 놓을 자리가 바뀔 때만 다시 그린다.
private struct ReorderRows: View {
    let names: [String]
    let from: Int
    let target: Int
    let width: CGFloat

    var body: some View {
        ZStack {
            ForEach(names.indices, id: \.self) { index in
                if index != from {
                    let slot = ReorderLayout.slot(of: index, moving: from, to: target)
                    ReorderRow(name: names[index], number: slot + 1)
                        .position(x: width / 2, y: ReorderLayout.center(ofSlot: slot))
                }
            }
        }
        .animation(.easeOut(duration: 0.18), value: target)
    }
}

private struct ReorderRow: View {
    let name: String
    let number: Int
    var isMoving = false

    var body: some View {
        HStack(spacing: 10) {
            Text("\(number)").font(.footnote.weight(.bold).monospacedDigit()).foregroundStyle(Color.muted).frame(width: 20)
            FigureView(exercise: name, size: 42)
            Text(name).font(.callout.weight(.bold)).lineLimit(1).minimumScaleFactor(0.8)
            Spacer(minLength: 0)
            Image(systemName: "equal").foregroundStyle(Color.muted)
        }
        .padding(.horizontal, 12)
        .frame(height: ReorderLayout.rowHeight - 6)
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
struct LongPressDrag: UIGestureRecognizerRepresentable {
    var isEnabled = true
    var seconds = 0.35
    let onChange: (UIGestureRecognizer.State, CGFloat) -> Void

    func makeUIGestureRecognizer(context: Context) -> UILongPressGestureRecognizer {
        let press = UILongPressGestureRecognizer()
        press.minimumPressDuration = seconds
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
