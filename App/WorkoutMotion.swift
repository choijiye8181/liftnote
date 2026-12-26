import SwiftUI
import WorkoutCore

/// 운동 화면이 줄어들며 아래의 ‘진행중 운동’ 바로 내려가고, 그 바나 ‘자유 운동 시작’ 버튼에서 커지는 움직임.
/// 화면 상태는 누르는 즉시 바뀌고, 여기서는 그 위에 겹쳐 보이는 모습만 움직인다.
@MainActor final class WorkoutMotion: ObservableObject {
    static let shared = WorkoutMotion()
    /// 설정의 ‘움직임 효과’. 따로 끄지 않았으면 켜져 있다.
    nonisolated static let key = "motionEffects"
    /// 끄면 휴식 팝업은 바로 뜨고 닫히고, 운동 화면은 옆으로 드나든다.
    static var isOn: Bool {
        let settings = UserDefaults.standard
        return !UIAccessibility.isReduceMotionEnabled && (settings.object(forKey: key) == nil || settings.bool(forKey: key))
    }

    /// 작아졌을 때의 자리
    enum Spot { case bar, button }

    /// 움직이는 동안의 작은 쪽 자리. 멈춰 있으면 nil
    @Published private(set) var spot: Spot?
    /// 0이면 화면을 채우고 1이면 바나 버튼 자리에 있다.
    @Published private(set) var dock: CGFloat = 0
    /// 화면과 함께 사라지지 않고 제자리를 찾아 옮겨 가는 것
    @Published private(set) var flyers: Set<Flyer> = []
    private(set) var target = CGRect.zero
    private var turn = 0
    private var store: WorkoutStore { .shared }

    /// 뒤로 버튼. 시작한 운동은 바로 내려가고, 시작 전이면 옆으로 나간다.
    func goBack() {
        guard store.workout?.isStarted == true, Self.isOn else {
            withAnimation(.easeOut(duration: 0.25)) { store.goBack() }
            return
        }
        begin(.bar)
        store.goBack()
        move(to: 1)
    }

    /// 바를 눌러 운동 화면으로 돌아간다.
    func returnToWorkout() {
        guard Self.isOn, Place.menuBar != .zero else {
            withAnimation(.easeOut(duration: 0.25)) { store.returnToWorkout() }
            return
        }
        begin(.bar)
        dock = 1
        // 커지는 화면 뒤에서 메뉴가 갑자기 바뀌어 보이지 않게, 캘린더로는 다 가린 뒤에 옮긴다.
        store.returnToWorkout(movesMenu: false)
        move(to: 0)
    }

    /// 움직임을 바로 그만둔다. 덜 끝났을 때 손으로 밀어 나가면 화면이 남아 있지 않게 한다.
    func stop() {
        guard spot != nil else { return }
        turn += 1
        finish()
    }

    private func finish() {
        #if DEBUG
        MotionMeter.shared.finish()
        #endif
        spot = nil
        flyers = []
        dock = 0
        if store.showsWorkout { store.tab = .calendar }
    }

    /// 자유 운동을 시작한다. 버튼이 커지면서 운동 화면이 된다.
    func startFree() {
        guard Self.isOn, Place.freeButton != .zero else {
            withAnimation(.easeOut(duration: 0.25)) { store.startFree() }
            return
        }
        begin(.button)
        dock = 1
        store.startFree()
        move(to: 0)
    }

    private func begin(_ new: Spot) {
        #if DEBUG
        MotionMeter.shared.begin()
        #endif
        turn += 1
        spot = new
        flyers = []
        target = new == .bar ? Place.menuBar : Place.freeButton
    }

    /// 새로 나타난 화면이나 바가 자리를 잡은 다음 움직인다.
    private func move(to end: CGFloat) {
        let mine = turn
        Task {
            try? await Task.sleep(for: .milliseconds(20))
            guard mine == turn, let spot else { return }
            if spot == .bar { target = Place.menuBar }
            flyers = Flyer.ready(for: spot)
            #if DEBUG
            if let stop = Self.demoStop {
                dock = stop
                return
            }
            #endif
            withAnimation(.smooth(duration: 0.45), completionCriteria: .removed) { dock = end } completion: {
                if mine == self.turn { self.finish() }
            }
        }
    }

    #if DEBUG
    /// 도중의 모습을 찍어 보려고 멈출 곳. 예: sink60은 바와 화면 사이, grow60은 버튼과 화면 사이
    private static let demoStop: CGFloat? = {
        guard let demo = UserDefaults.standard.string(forKey: "demo"), ["sink", "grow"].contains(String(demo.prefix(4))) else { return nil }
        return Double(demo.dropFirst(4)).map { $0 / 100 }
    }()

    func showDemo() {
        guard Self.demoStop != nil else { return }
        Task {
            try? await Task.sleep(for: .seconds(3))
            if store.workout == nil { startFree() } else { returnToWorkout() }
        }
    }
    #endif
}

/// 움직일 때 쓰는 자리. 바뀔 때마다 화면을 다시 그릴 필요는 없다.
@MainActor enum Place {
    /// 운동 화면 안의 좌표. 화면이 줄어드는 동안에도 원래 자리를 알려 준다.
    nonisolated static let screenSpace = "운동 화면"
    /// 폰의 시계 자리를 뺀 화면의 왼쪽 위
    static var origin = CGPoint.zero
    /// 메뉴 위에 뜬 바와 운동 화면의 바
    static var menuBar = CGRect.zero
    static var screenBar = CGRect.zero
    static var freeButton = CGRect.zero
    static var small: [Flyer: CGRect] = [:]
    static var large: [Flyer: (owner: UUID, frame: CGRect)] = [:]

    /// 지금 보이는 바
    static var bar: CGRect { WorkoutStore.shared.showsWorkout ? screenBar : menuBar }
}

/// 작은 쪽과 화면 사이를 옮겨 가는 것
enum Flyer: CaseIterable {
    case figure, clock, title

    @MainActor static func ready(for spot: WorkoutMotion.Spot) -> Set<Flyer> {
        let wanted: [Flyer] = spot == .bar ? [.figure, .clock] : [.title]
        return Set(wanted.filter { flyer in
            guard Place.small[flyer] != nil, let large = Place.large[flyer]?.frame else { return false }
            // 목록을 내려서 안 보이는 그림은 옮기지 않는다.
            return flyer != .figure || (large.midY > 60 && large.midY + Place.origin.y < Place.screenBar.minY)
        })
    }
}

extension EnvironmentValues {
    /// 지금 옮겨 가는 중이라 제자리에서는 숨길 것
    @Entry var flyers: Set<Flyer> = []
    /// 버튼이 커지는 동안에는 뒤의 캘린더를 누르기 전 모습 그대로 둔다.
    @Entry var isStartingFree = false
}

/// 옮겨 가는 것의 자리를 알리고, 옮겨 가는 동안 숨긴다.
struct FlyPoint: ViewModifier {
    @Environment(\.flyers) private var flyers
    let flyer: Flyer
    /// 운동 화면 안에 있는지. 아니면 바나 버튼에 있다.
    let isLarge: Bool
    var isOn = true
    @State private var owner = UUID()

    func body(content: Content) -> some View {
        let space: CoordinateSpace = isLarge ? .named(Place.screenSpace) : .global
        let isOn = isOn
        content
            .opacity(isOn && flyers.contains(flyer) ? 0 : 1)
            .onGeometryChange(for: CGRect?.self) { isOn ? $0.frame(in: space) : nil } action: { frame in
                if !isLarge {
                    if let frame { Place.small[flyer] = frame }
                } else if let frame {
                    Place.large[flyer] = (owner, frame)
                } else {
                    forget()
                }
            }
            .onDisappear { if isLarge { forget() } }
    }

    private func forget() {
        if Place.large[flyer]?.owner == owner { Place.large[flyer] = nil }
    }
}

private func between(_ large: CGFloat, _ small: CGFloat, _ dock: CGFloat) -> CGFloat { large + (small - large) * dock }

private func between(_ large: CGRect, _ small: CGRect, _ dock: CGFloat) -> CGRect {
    CGRect(x: between(large.minX, small.minX, dock), y: between(large.minY, small.minY, dock),
           width: between(large.width, small.width, dock), height: between(large.height, small.height, dock))
}

/// 운동 화면을 `dock`만큼 작은 쪽 자리로 줄여 보인다. 폭에 맞춰 줄이고 넘치는 아래쪽은 자른다.
struct Docking: ViewModifier, Animatable {
    var dock: CGFloat
    let spot: WorkoutMotion.Spot?
    let target: CGRect
    /// 폰 화면 전체와, 그중 시계 자리를 뺀 화면의 왼쪽 위
    let full: CGRect
    let origin: CGPoint

    var animatableData: CGFloat {
        get { dock }
        set { dock = newValue }
    }

    func body(content: Content) -> some View {
        let isMoving = spot != nil && dock != 0 && full.width > 0
        let box = isMoving ? between(full, target, dock) : full
        let scale = isMoving ? box.width / full.width : 1
        let local = box.offsetBy(dx: -origin.x, dy: -origin.y)
        let radius = between(44, spot == .button ? 20 : 28, dock)
        content
            // 화면이 제자리를 벗어나면 배경이 시계 자리까지 저절로 칠해지지 않아 위쪽에 다른 색 띠가 보인다.
            // 비쳐 보이는 동안 색이 달라지지 않게 한 겹만 칠한다.
            .background(alignment: .top) {
                if isMoving {
                    Color.page.frame(height: full.height).offset(y: full.minY - origin.y)
                } else {
                    Color.page.ignoresSafeArea()
                }
            }
            .opacity(!isMoving ? 1 : spot == .button ? min(1, max(0, (0.65 - dock) / 0.55)) : min(1, max(0, 1.05 - dock * 1.25)))
            .scaleEffect(scale, anchor: .topLeading)
            .offset(x: isMoving ? local.minX + (origin.x - full.minX) * scale : 0,
                    y: isMoving ? local.minY + (origin.y - full.minY) * scale : 0)
            .clipShape(BoxShape(box: isMoving ? local : nil, radius: radius))
            // 바나 버튼을 두 번 누르면 두 번째가 커지는 화면의 엉뚱한 버튼에 닿는다. 거의 다 커진 뒤부터 받는다.
            .allowsHitTesting(!isMoving || dock < 0.1)
            .background(alignment: .topLeading) {
                if isMoving {
                    RoundedRectangle(cornerRadius: radius)
                        .fill(Color.card)
                        .overlay { if spot == .button { RoundedRectangle(cornerRadius: radius).fill(Color.soft) } }
                        .overlay(alignment: .top) {
                            if spot == .button { FreeStartLabel(hidesTitle: true).opacity(max(0, 1 - (1 - dock) * 12)) }
                        }
                        .shadow(color: .black.opacity(0.25), radius: 18, y: 6)
                        .frame(width: box.width, height: box.height)
                        .offset(x: local.minX, y: local.minY)
                }
            }
            .opacity(isMoving && spot == .bar ? min(1, max(0, (1 - dock) / 0.2)) : 1)
    }
}

/// 상자 모양. 상자가 없으면 아무것도 자르지 않는다.
private struct BoxShape: Shape {
    let box: CGRect?
    let radius: CGFloat

    func path(in rect: CGRect) -> Path {
        guard let box else { return Path(rect.insetBy(dx: -500, dy: -500)) }
        return Path(roundedRect: box, cornerRadius: min(radius, box.height / 2))
    }
}

/// 옮겨 가는 그림, 운동 시간, 이름
struct FlyersView: View, Animatable {
    var dock: CGFloat
    let flyers: Set<Flyer>
    let workout: Workout

    var animatableData: CGFloat {
        get { dock }
        set { dock = newValue }
    }

    var body: some View {
        ZStack(alignment: .topLeading) {
            Color.clear
            if let spot = box(.figure), let next = workout.next {
                FigureView(exercise: workout.exercises[next.exercise].name, size: 64)
                    .scaleEffect(spot.width / 64)
                    .position(x: spot.midX, y: spot.midY)
            }
            if let spot = box(.clock) {
                // 형광 줄에서는 짙은 글자, 운동 화면에서는 그 화면의 글자색
                ZStack {
                    ClockText(workout: workout).opacity(1 - dock)
                    ClockText(workout: workout, color: .onLive).opacity(dock)
                }
                    .fixedSize()
                    .frame(width: spot.width, height: spot.height, alignment: .trailing)
                    .position(x: spot.midX, y: spot.midY)
            }
            if let spot = box(.title) {
                Text(workout.name).font(.headline.weight(.black)).fixedSize()
                    .frame(width: spot.width, height: spot.height, alignment: .leading)
                    .position(x: spot.midX, y: spot.midY)
            }
        }
        .allowsHitTesting(false)
        .accessibilityHidden(true)
    }

    /// 지금 있을 자리. 위치는 시계 자리를 뺀 화면을 기준으로 한다.
    private func box(_ flyer: Flyer) -> CGRect? {
        guard flyers.contains(flyer), let small = Place.small[flyer], let large = Place.large[flyer]?.frame else { return nil }
        return between(large, small.offsetBy(dx: -Place.origin.x, dy: -Place.origin.y), dock)
    }
}
