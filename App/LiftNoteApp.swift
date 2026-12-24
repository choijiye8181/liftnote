import SwiftUI
import WorkoutCore

@main
struct LiftNoteApp: App {
    @Environment(\.scenePhase) private var phase
    @StateObject private var store = WorkoutStore.shared
    @AppStorage("appearance") private var appearance = Appearance.system

    var body: some Scene {
        WindowGroup {
            root
                .environmentObject(store)
                .preferredColorScheme(appearance.scheme)
                .tint(.accentText)
                .onChange(of: phase) { _, new in
                    if new == .active { store.resume() }
                }
        }
    }
}

private extension LiftNoteApp {
    @ViewBuilder var root: some View {
        #if DEBUG
        if UserDefaults.standard.string(forKey: "demo") == "lock" { LockScreenDemo() } else { RootView() }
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
            box(.init(exercise: "모든 세트 완료", detail: "앱에서 운동을 종료해 주세요", finished: true,
                      clockStart: nil, pausedClock: "42:15"))
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(Color.gray)
    }

    private func box(_ state: WorkoutAttributes.ContentState) -> some View {
        VStack(spacing: 2) {
            LockScreenView(workoutName: "가슴 · 삼두", state: state, isStale: false)
                .background(Color.card, in: RoundedRectangle(cornerRadius: 24))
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
    @State private var field = UserDefaults.standard.string(forKey: "demo") == "keypad"
        ? SetField(.init(exercise: 0, set: 1), .kg) : nil
    @GestureState(resetTransaction: Transaction(animation: .easeOut(duration: 0.25))) private var swipe: CGFloat = 0
    private let ticker = Timer.publish(every: 1, on: .main, in: .common).autoconnect()

    var body: some View {
        // 메뉴 위에 운동 화면을 겹친다. 운동하는 동안에는 운동 화면만 보이고 메뉴와 좌우 넘기기가 가려진다.
        ZStack {
            // 가려진 메뉴는 VoiceOver에서도 읽거나 누를 수 없어야 한다. 바깥 묶음에 걸면 안쪽 버튼이 남아서 각각에 건다.
            menus.disabled(isWorkoutVisible)
            if store.showsWorkout, let workout = store.workout {
                VStack(spacing: 0) {
                    WorkoutScreen(workout: workout, field: $field, back: goBack)
                        .overlay(alignment: .leading) { backEdge }
                    if let field, workout.contains(field.position) {
                        KeypadView(workout: workout, field: field, move: { self.field = $0 })
                            .id("\(field.position.exercise)-\(field.position.set)-\(field.kind)")
                    } else {
                        WorkoutBar(workout: workout)
                    }
                }
                .background(Color.page.ignoresSafeArea())
                .offset(x: swipe)
                .transition(.move(edge: .trailing))
            }
        }
        .foregroundStyle(Color.ink)
        .background(Color.page.ignoresSafeArea())
        .overlay { if store.isRestOpen, let workout = store.workout { RestTimerView(workout: workout) } }
        .overlay { if store.isReminding, let workout = store.workout { ReminderView(workout: workout) } }
        // 이 화면에는 글자 입력칸이 없다. 위에 뜬 화면의 키보드 때문에 숫자 키패드가 밀려 눌리지 않는 일을 막는다.
        .ignoresSafeArea(.keyboard)
        .fullScreenCover(item: $store.summary) { SummaryView(log: $0) }
        .alert("확인해 주세요", isPresented: Binding(get: { store.problem != nil }, set: { if !$0 { store.problem = nil } })) {
            Button("확인") {}
        } message: { Text(store.problem ?? "") }
        .onReceive(ticker) { _ in store.checkIdle() }
        .onChange(of: store.isRestOpen) { _, open in if open { field = nil } }
        .onChange(of: isWorkoutVisible) { field = nil }
    }

    private var isWorkoutVisible: Bool { store.showsWorkout && store.workout != nil }

    private var menus: some View {
        VStack(spacing: 0) {
            // 좌우로 밀어 메뉴를 넘길 수 있는 페이지
            TabView(selection: $store.tab) {
                CalendarView().tag(WorkoutStore.Tab.calendar)
                RoutinesView().tag(WorkoutStore.Tab.routines)
                StatsView().tag(WorkoutStore.Tab.stats)
                SettingsView().tag(WorkoutStore.Tab.settings)
            }
            .tabViewStyle(.page(indexDisplayMode: .never))
            .frame(maxHeight: .infinity)
            .accessibilityHidden(isWorkoutVisible)
            if let workout = store.workout, !isWorkoutVisible { WorkoutBar(workout: workout, showsClock: true) }
            tabs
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
        withAnimation(.easeOut(duration: 0.25)) { store.goBack() }
    }

    private var tabs: some View {
        HStack(spacing: 0) {
            ForEach(WorkoutStore.Tab.allCases, id: \.self) { tab in
                Button { withAnimation { store.tab = tab } } label: {
                    VStack(spacing: 4) {
                        Image(systemName: tab.icon).font(.system(size: 20, weight: store.tab == tab ? .bold : .regular))
                            .frame(height: 24)
                        Text(tab.rawValue).font(.caption2.weight(store.tab == tab ? .bold : .medium))
                    }
                    .foregroundStyle(store.tab == tab ? Color.accentText : Color.muted)
                    .frame(maxWidth: .infinity, minHeight: 58)
                    .contentShape(Rectangle())
                }
                .accessibilityLabel(tab.rawValue)
                .accessibilityAddTraits(store.tab == tab ? .isSelected : [])
                .accessibilityHidden(isWorkoutVisible)
            }
        }
        .buttonStyle(.plain)
        .background(Color.card.ignoresSafeArea(edges: .bottom))
        .overlay(alignment: .top) { Color.control.frame(height: 1) }
    }
}
