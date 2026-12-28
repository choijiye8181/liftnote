import SwiftUI
import WorkoutCore

@main
struct LiftNoteApp: App {
    @Environment(\.scenePhase) private var phase
    @StateObject private var store = WorkoutStore.shared
    @AppStorage("appearance") private var appearance = Appearance.system
    @AppStorage(DarkAccent.key) private var accent = DarkAccent.blue

    var body: some Scene {
        WindowGroup {
            root
                .environmentObject(store)
                .preferredColorScheme(appearance.scheme)
                .tint(Color.link)
                .onChange(of: accent) { store.resume() }
                .onChange(of: phase) { _, new in
                    if new == .active { store.resume() }
                    #if DEBUG
                    // 시험에서 잠금화면의 완료 버튼을 대신한다. 앱에서 나갈 때 정한 수만큼 완료한다.
                    if new == .background {
                        Task {
                            // 진짜 버튼처럼 끝낼 때까지 iOS가 앱을 재우지 않게 한다.
                            let task = UIApplication.shared.beginBackgroundTask()
                            defer { UIApplication.shared.endBackgroundTask(task) }
                            for _ in 0..<UserDefaults.standard.integer(forKey: "outside") {
                                await store.skipRestFromLockScreen()
                                await store.completeFromLockScreen()
                            }
                        }
                    }
                    #endif
                }
        }
    }
}

private extension LiftNoteApp {
    @ViewBuilder var root: some View {
        #if DEBUG
        if UserDefaults.standard.string(forKey: "demo") == "lock" { LockScreenDemo() } else {
            RootView().task {
                // 디스플레이 확대를 켠 아이폰의 좁은 화면(320pt)을 흉내 낸다.
                guard UserDefaults.standard.bool(forKey: "narrow") else { return }
                for _ in 0..<20 {
                    for case let scene as UIWindowScene in UIApplication.shared.connectedScenes {
                        scene.windows.first?.frame = CGRect(x: 0, y: 0, width: 320, height: 693)
                    }
                    try? await Task.sleep(for: .seconds(0.3))
                }
            }
        }
        #else
        RootView()
        #endif
    }
}

#if DEBUG
/// 잠금화면 표시를 실제 폭과 높이 제한(160pt) 안에서 그려 본다.
private struct LockScreenDemo: View {
    var body: some View {
        let now = Date()
        VStack(spacing: 20) {
            box(.init(exercise: "인클라인 벤치프레스", detail: "2 / 3세트 · 72.5kg × 10회", restStartedAt: now,
                      restEndsAt: now + 90, finished: false, clockStart: now - 2535, pausedClock: ""))
            box(.init(exercise: "사이드 레터럴 레이즈 머신 원암", detail: "1 / 3세트 · 72.5kg × 10회", finished: false,
                      clockStart: now - 4000, pausedClock: ""))
            box(.init(exercise: "스쿼트", detail: "3 / 3세트 · 82.5kg × 8회", restStartedAt: now, restEndsAt: now + 72, finished: false,
                      clockStart: now - 504, pausedClock: "", accent: "amber"))
            box(.init(exercise: "플랭크", detail: "2 / 3세트 · 1:00", restStartedAt: now - 20, restEndsAt: now + 40, finished: false,
                      clockStart: now - 504, pausedClock: "", isHolding: true))
            box(.init(exercise: "다음 운동을 추가해 주세요", detail: "3세트 완료", restStartedAt: now, restEndsAt: now + 80, finished: true,
                      clockStart: now - 504, pausedClock: "", isWaiting: true))
            box(.init(exercise: "모든 세트 완료", detail: "앱에서 운동을 종료해 주세요", finished: true,
                      clockStart: nil, pausedClock: "42:15"))
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(Color.gray)
    }

    private func box(_ state: WorkoutAttributes.ContentState) -> some View {
        VStack(spacing: 2) {
            LockScreenView(workoutName: "가슴 · 삼두", state: state, isStale: false)
                .background(Color.card.opacity(0.65), in: RoundedRectangle(cornerRadius: 24))
                .background(GeometryReader { size in
                    Text("높이 \(Int(size.size.height))").font(.caption).offset(y: -16)
                })
        }
        .frame(width: 358)
    }
}
#endif

struct RootView: View {
    @EnvironmentObject private var store: WorkoutStore
    @ObservedObject private var menu = WorkoutStore.shared.menu
    /// 바꾸면 다른 메뉴도 새 색으로 다시 그린다.
    @AppStorage(DarkAccent.key) private var accent = DarkAccent.blue
    @AppStorage("bigWorkout") private var isBig = false
    /// 크게 보기에서 잠깐 목록으로 바꿨는지
    @State private var showsList = false
    /// 휴식 팝업이 떠 있으면 0, 아래 바로 내려가 있으면 1
    @State private var restDock: CGFloat = 1
    @ObservedObject private var motion = WorkoutMotion.shared
    /// 폰 화면 전체와, 그중 시계 자리를 뺀 화면의 왼쪽 위
    @State private var full = CGRect.zero
    @State private var origin = CGPoint.zero
    @State private var barHeight: CGFloat = 0
    @State private var menuHeight: CGFloat = 0
    @State private var field = UserDefaults.standard.string(forKey: "demo") == "keypad"
        ? SetField(.init(exercise: 0, set: 1), .kg) : nil
    @GestureState(resetTransaction: Transaction(animation: .easeOut(duration: 0.25))) private var swipe: CGFloat = 0
    private let ticker = Timer.publish(every: 1, on: .main, in: .common).autoconnect()

    var body: some View {
        // 메뉴 위에 운동 화면을 겹친다. 운동하는 동안에는 운동 화면만 보이고 메뉴와 좌우 넘기기가 가려진다.
        ZStack {
            // 가려진 메뉴는 VoiceOver에서도 읽거나 누를 수 없어야 한다. 바깥 묶음에 걸면 안쪽 버튼이 남아서 각각에 건다.
            // 끄면 버튼 색이 흐려지므로 화면이 커지는 동안에는 누르지만 못하게 하고, 다 가린 뒤에 끈다.
            menus.disabled(isWorkoutVisible && motion.spot == nil).allowsHitTesting(!isWorkoutVisible)
            if store.showsWorkout || motion.spot != nil, let workout = store.workout {
                VStack(spacing: 0) {
                    WorkoutScreen(workout: workout, field: $field, showsList: $showsList, back: { motion.goBack() })
                        .environment(\.barHeight, isTyping ? 0 : barHeight)
                        .overlay(alignment: .leading) { backEdge }
                    if isTyping, let field {
                        KeypadView(workout: workout, field: field, move: { self.field = $0 },
                                   setValue: { value in store.edit { $0.setValue(value, of: field) } })
                            .id(field.keypadID(in: workout))
                    }
                }
                .floatingBar { if !isTyping { WorkoutBar(workout: workout, completesSet: !isBig || showsList).modifier(measured).modifier(barFade).accessibilityHidden(store.isRestOpen) } }
                .coordinateSpace(.named(Place.screenSpace))
                .modifier(Docking(dock: motion.dock, spot: motion.spot, target: motion.target, full: full, origin: origin))
                .allowsHitTesting(store.showsWorkout)
                .offset(x: swipe)
                .transition(.move(edge: .trailing))
                FlyersView(dock: motion.dock, flyers: motion.flyers, workout: workout)
            }
        }
        .environment(\.flyers, motion.flyers)
        .environment(\.isStartingFree, motion.spot == .button)
        .onGeometryChange(for: CGPoint.self) { $0.frame(in: .global).origin } action: {
            origin = $0
            Place.origin = $0
        }
        .background { Color.clear.onGeometryChange(for: CGRect.self) { $0.frame(in: .global) } action: { full = $0 }.ignoresSafeArea() }
        #if DEBUG
        .onAppear { motion.showDemo() }
        #endif
        .foregroundStyle(Color.ink)
        .background(Color.page.ignoresSafeArea())
        .overlay { if store.isRestOpen, let workout = store.workout { RestTimerView(workout: workout, dock: $restDock) } }
        .overlay { if store.isReminding, let workout = store.workout { ReminderView(workout: workout) } }
        // 이 화면에는 글자 입력칸이 없다. 위에 뜬 화면의 키보드 때문에 숫자 키패드가 밀려 눌리지 않는 일을 막는다.
        .ignoresSafeArea(.keyboard)
        .fullScreenCover(item: $store.summary) { SummaryView(log: $0) }
        .alert("확인해 주세요", isPresented: Binding(get: { store.problem != nil }, set: { if !$0 { store.problem = nil } })) {
            Button("확인") {}
        } message: { Text(store.problem ?? "") }
        .onReceive(ticker) { _ in store.checkIdle() }
        .onChange(of: store.isRestOpen) { _, open in
            BarShrink.shared.reset()
            if open { field = nil } else { restDock = 1 }
        }
        .onChange(of: menu.tab) { BarShrink.shared.set(false) }
        .onChange(of: [isWorkoutVisible, store.workout == nil]) { BarShrink.shared.reset() }
        .onChange(of: isWorkoutVisible) { field = nil }
        .onChange(of: store.workout == nil) { showsList = false }
    }

    /// 숫자 키패드가 떠 있는 동안에는 아래 바를 감춘다.
    private var isTyping: Bool { field.map { store.workout?.contains($0.position) == true } ?? false }
    /// 휴식 팝업이 떠 있는 동안에는 같은 시간이 두 번 보이지 않게 바를 감춘다.
    private var barFade: Fade { Fade(value: store.isRestOpen ? restDock : 1, from: 0.6, to: 1) }
    /// 운동 화면이 다 내려올 때쯤 메뉴 위의 바가 나타난다.
    private var dockFade: Fade { Fade(value: motion.spot == .bar ? motion.dock : 1, from: 0.75, to: 1) }
    private var measured: BarMeasure { BarMeasure(height: $barHeight) }

    private var isWorkoutVisible: Bool { store.showsWorkout && store.workout != nil }

    private var menus: some View {
        // 좌우로 밀어 메뉴를 넘길 수 있는 페이지
        TabView(selection: $menu.tab) {
            CalendarView().id(accent).tag(WorkoutStore.Tab.calendar)
            RoutinesView().id(accent).environment(\.isCovered, isWorkoutVisible || menu.tab != .routines).tag(WorkoutStore.Tab.routines)
            StatsView().id(accent).tag(WorkoutStore.Tab.stats)
            SettingsView().tag(WorkoutStore.Tab.settings)
        }
        .tabViewStyle(.page(indexDisplayMode: .never))
        .environment(\.barHeight, menuHeight)
        .environment(\.shrinksBar, true)
        .ignoresSafeArea(.container, edges: .bottom)
        .accessibilityHidden(isWorkoutVisible)
        .floatingBar {
            ShrinkReader { isSmall in
                let hasCircle = store.workout != nil && (!isWorkoutVisible || motion.spot == .bar)
                HStack(spacing: 8) {
                    if hasCircle, let workout = store.workout {
                        WorkoutCircle(workout: workout).modifier(barFade).modifier(dockFade).accessibilityHidden(store.isRestOpen || isWorkoutVisible)
                    }
                    tabs(isSmall, height: isSmall ? 36 : hasCircle ? WorkoutCircle.size - 8 : 56)
                }
                .padding(.horizontal, hasCircle ? 12 : 16)
                .modifier(BarMeasure(height: $menuHeight, isMenu: true))
            }
        }
    }

    /// 왼쪽 끝에서 밀어 뒤로 가는 영역. 운동 목록의 세로 스크롤이 동작을 가로채지 않도록 그 위에 따로 둔다.
    private var backEdge: some View {
        Color.clear
            .frame(width: 20)
            .contentShape(Rectangle())
            .highPriorityGesture(
                DragGesture(minimumDistance: 10, coordinateSpace: .global)
                    .updating($swipe) { drag, offset, _ in offset = max(0, drag.translation.width) }
                    .onEnded { drag in
                        if drag.predictedEndTranslation.width > 150 { goBack() }
                    }
            )
            .accessibilityHidden(true)
    }

    private func goBack() {
        motion.stop()
        withAnimation(.easeOut(duration: 0.25)) { store.goBack() }
    }

    /// 작아지면 그림만 남는다. 작아진 채로도 바로 다른 메뉴로 갈 수 있다.
    private func tabs(_ isSmall: Bool, height: CGFloat) -> some View {
        HStack(spacing: 0) {
            ForEach(WorkoutStore.Tab.allCases, id: \.self) { tab in
                Button {
                    BarShrink.shared.set(false)
                    withAnimation { menu.tab = tab }
                } label: {
                    VStack(spacing: 4) {
                        Image(systemName: tab.icon).font(.system(size: 20, weight: menu.tab == tab ? .bold : .regular))
                            .frame(height: 24)
                        if !isSmall { Text(tab.rawValue).font(.caption2.weight(menu.tab == tab ? .bold : .medium)).transition(.opacity) }
                    }
                    .foregroundStyle(menu.tab == tab ? Color.link : Color.muted)
                    .frame(maxWidth: .infinity, minHeight: height)
                    .background(menu.tab == tab ? Color.ink.opacity(0.1) : .clear, in: Capsule())
                    .contentShape(Rectangle())
                }
                .accessibilityLabel(tab.rawValue)
                .accessibilityAddTraits(menu.tab == tab ? .isSelected : [])
                .accessibilityHidden(isWorkoutVisible)
            }
        }
        .buttonStyle(.plain)
        .padding(4)
        .glass(Capsule())
        .frame(maxWidth: isSmall ? 220 : .infinity)
    }
}

/// 떠 있는 바의 높이를 잰다.
private struct BarMeasure: ViewModifier {
    @Binding var height: CGFloat
    /// 작아지는 메뉴 바인지. 큰 바의 높이만 남긴다.
    var isMenu = false

    func body(content: Content) -> some View {
        content.onGeometryChange(for: CGFloat.self) { $0.size.height } action: { new in
            if !isMenu || BarShrink.shared.isSettled { height = new }
        }
    }
}
