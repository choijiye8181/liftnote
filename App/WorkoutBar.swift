import SwiftUI
import WorkoutCore

/// 흐르는 운동 시간. 누르면 멈추거나 이어 간다.
struct ClockButton: View {
    @EnvironmentObject private var store: WorkoutStore
    let workout: Workout

    var body: some View {
        Button { store.toggleClock() } label: {
            HStack(spacing: 4) {
                if !workout.isRunning { Image(systemName: "play.fill").font(.caption).foregroundStyle(Color.warmText) }
                ClockText(workout: workout).modifier(FlyPoint(flyer: .clock, isLarge: true))
            }
            .frame(minWidth: 44, minHeight: 44, alignment: .trailing)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel(workout.isRunning ? "운동 시간, 누르면 일시정지" : "운동 시간 멈춤, 누르면 계속")
    }
}

/// 흐르는 운동 시간. 멈춰 있으면 색이 다르다.
struct ClockText: View {
    let workout: Workout
    var font = Font.title3
    /// 형광 바탕 위에서는 멈춰도 같은 색이다.
    var color: Color?

    var body: some View {
        TimelineView(.periodic(from: .now, by: 1)) { context in
            Text(formatClock(Int(workout.elapsed(at: context.date)))).font(font.weight(.bold).monospacedDigit())
                .foregroundStyle(color ?? (workout.isRunning ? Color.ink : Color.warmText))
                .lineLimit(1).minimumScaleFactor(0.6)
        }
    }
}

/// 운동 종료. 완료한 세트가 없으면 저장할 것이 없다고 먼저 알린다.
struct FinishButton<Label: View>: View {
    @EnvironmentObject private var store: WorkoutStore
    let workout: Workout
    @ViewBuilder let label: Label
    @State private var isConfirmingEmpty = false

    var body: some View {
        Button {
            if workout.completedSets == 0 { isConfirmingEmpty = true } else { store.requestFinish() }
        } label: { label }
            .alert("완료한 세트가 없습니다", isPresented: $isConfirmingEmpty) {
                Button("저장하지 않고 종료", role: .destructive) { store.discard() }
                Button("계속하기", role: .cancel) {}
            }
    }
}

/// 화면 아래에 떠 있는 바. 운동 화면에서는 지금 할 세트와 큰 완료 버튼이, 쉬는 동안에는 남은 시간과 휴식 종료 버튼이 보인다.
struct WorkoutBar: View {
    @EnvironmentObject private var store: WorkoutStore
    let workout: Workout
    /// 운동 화면 밖에서는 위쪽에 운동 시간과 종료가 없어 여기에 보이고, 운동으로 돌아가는 줄도 있다.
    var showsClock = false
    /// 메뉴에서 목록을 내려 원으로 작아졌는지
    var isSmall = false
    /// 크게 보기에는 화면에 큰 완료 버튼이 있어 여기서는 뺀다.
    var completesSet = true

    var body: some View {
        let isMenu = showsClock
        let space: CoordinateSpace = isMenu ? .global : .named(Place.screenSpace)
        ZStack {
            if let day = workout.plannedFor, workout.isAhead(of: Date()) {
                Button(korean(day, "M월 d일 계획 저장")) {
                    withAnimation(.easeOut(duration: 0.25)) { store.savePlan() }
                }
                .buttonStyle(FilledButton(height: 56))
                .disabled(workout.exercises.isEmpty)
                .opacity(workout.exercises.isEmpty ? 0.4 : 1)
                .modifier(Edges())
            } else if isSmall {
                circle.transition(.opacity)
            } else {
                VStack(spacing: 0) {
                    if showsClock { returnRow }
                    controls.modifier(Edges())
                }
                // 원으로 줄어드는 동안 글자가 눌려 보이지 않게 먼저 사라진다.
                .transition(.asymmetric(insertion: .opacity, removal: .opacity.animation(.easeOut(duration: 0.12))))
            }
        }
        .frame(maxHeight: isSmall ? Self.circleSize : nil)
        .clipShape(RoundedRectangle(cornerRadius: isSmall ? Self.circleSize / 2 : 28))
        .glass(RoundedRectangle(cornerRadius: isSmall ? Self.circleSize / 2 : 28))
        .onGeometryChange(for: CGRect.self) { $0.frame(in: space) } action: {
            if isMenu { Place.menuBar = $0 } else { Place.screenBar = $0.offsetBy(dx: Place.origin.x, dy: Place.origin.y) }
        }
        // 메뉴에서는 메뉴 단추들과 함께 자리를 잡는다.
        .padding(.horizontal, isMenu ? 0 : 12)
    }

    static let circleSize: CGFloat = 60

    /// 메뉴 왼쪽에 작아진 모습. 쉬는 중이면 남은 시간과 그만큼 줄어드는 테두리가, 아니면 진행시간이 보인다. 누르면 원래 크기로 돌아온다.
    private var circle: some View {
        Button { BarShrink.shared.set(false) } label: {
            ZStack {
                LiveBackground()
                if let start = workout.restStartedAt, let end = workout.restEndsAt, start < end {
                    TimelineView(.periodic(from: end.addingTimeInterval(-7200), by: 1)) { context in
                        let left = end.timeIntervalSince(context.date) / end.timeIntervalSince(start)
                        Circle().inset(by: 2.5).stroke(Color.onLive.opacity(0.15), lineWidth: 5)
                        Circle().inset(by: 2.5).trim(from: 0, to: min(1, max(0, left)))
                            .stroke(Color.onLive, lineWidth: 5).rotationEffect(.degrees(-90))
                    }
                    time("휴식") { RestCountdown(workout: workout).font(.system(size: 16, weight: .black)) }
                } else {
                    time(workout.isRunning ? "운동" : "멈춤") { ClockText(workout: workout, font: .system(size: 16), color: .onLive) }
                }
            }
            .frame(width: Self.circleSize, height: Self.circleSize)
            .contentShape(Circle())
        }
        .buttonStyle(.plain)
        .accessibilityIdentifier("운동으로 돌아가기")
    }

    private func time(_ title: String, @ViewBuilder _ number: () -> some View) -> some View {
        VStack(spacing: 0) {
            Text(title).font(.system(size: 11, weight: .semibold))
            number()
        }
        .lineLimit(1).minimumScaleFactor(0.6)
        .foregroundStyle(Color.onLive)
        .padding(.horizontal, 7)
    }

    private struct Edges: ViewModifier {
        func body(content: Content) -> some View {
            content.padding(.leading, 18).padding(.trailing, 12).padding(.vertical, 10)
        }
    }

    private var controls: some View {
        HStack(spacing: 10) {
            if !workout.isStarted {
                rest
                Button("운동 시작") { store.start() }.buttonStyle(FilledButton(height: 56)).frame(width: 104)
            } else if showsClock {
                rest
                finish.accessibilityLabel("운동 종료").frame(width: 104)
            } else if workout.isWaiting {
                // 추가한 운동이 없어도 휴식은 셀 수 있다.
                if workout.restEndsAt != nil {
                    rest
                    stopRest
                } else {
                    restTime.accessibilityElement(children: .combine)
                    Button("휴식 시작") { store.startRest() }.buttonStyle(FilledButton(height: 56)).frame(width: 104)
                }
            } else if workout.next != nil {
                current
            } else {
                Text(workout.completedSets > 0 ? "모든 세트를 마쳤어요" : "운동을 추가해 주세요").font(.headline)
                    .lineLimit(1).minimumScaleFactor(0.7)
                    .frame(maxWidth: .infinity, minHeight: 56, alignment: .leading)
                if isDone { finish.accessibilityLabel("모두 마치고 운동 종료").frame(width: 112) }
            }
        }
    }

    /// 진행 중인 운동과 진행시간. 형광색이라 어느 메뉴에서나 눈에 띄고, 어디를 눌러도 운동 화면으로 돌아간다.
    private var returnRow: some View {
        let next = workout.next.map { (set: $0.set + 1, exercise: workout.exercises[$0.exercise]) }
        return Button {
            WorkoutMotion.shared.returnToWorkout()
        } label: {
            HStack(spacing: 10) {
                if let next { FigureView(exercise: next.exercise.name, size: 40).modifier(FlyPoint(flyer: .figure, isLarge: false)) }
                VStack(alignment: .leading, spacing: 1) {
                    HStack(spacing: 4) {
                        Text("진행중 운동").font(.headline)
                        Image(systemName: "chevron.right").font(.caption.weight(.bold))
                    }
                    Text(next.map { "\($0.exercise.name) \($0.set) / \($0.exercise.sets.count)" } ?? workout.name).font(.subheadline)
                }
                .lineLimit(1).minimumScaleFactor(0.7)
                Spacer(minLength: 0)
                VStack(alignment: .trailing, spacing: 1) {
                    Text(workout.isRunning ? "진행시간" : "멈춤").font(.caption)
                    ClockText(workout: workout, color: .onLive).modifier(FlyPoint(flyer: .clock, isLarge: false))
                }
                .fixedSize()
            }
            .foregroundStyle(Color.onLive)
            .padding(.leading, 14)
            .padding(.trailing, 18)
            .padding(.vertical, 8)
            .frame(maxWidth: .infinity, minHeight: 64)
            .background { LiveBackground() }
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityIdentifier("운동으로 돌아가기")
    }

    /// 지금 할 세트나 남은 시간, 그리고 큰 완료 버튼
    @ViewBuilder private var current: some View {
        if workout.held != nil {
            holding
        } else if workout.restEndsAt != nil || !completesSet {
            rest
        } else if let next = workout.next {
            VStack(alignment: .leading, spacing: 1) {
                Text("\(workout.exercises[next.exercise].name) \(next.set + 1) / \(workout.exercises[next.exercise].sets.count)")
                    .font(.caption).foregroundStyle(Color.muted)
                Text(workout.exercises[next.exercise].sets[next.set].longText).font(.title3.weight(.black).monospacedDigit())
            }
            .lineLimit(1).minimumScaleFactor(0.6)
            .frame(maxWidth: .infinity, minHeight: 56, alignment: .leading)
            .accessibilityElement(children: .combine)
            Button { store.startRest() } label: {
                VStack(spacing: 2) {
                    Image(systemName: "stopwatch").font(.body.weight(.semibold))
                    Text("휴식").font(.caption.weight(.bold))
                }
                .dynamicTypeSize(...DynamicTypeSize.xLarge)
                .frame(width: 52, height: 56)
                .background(Color.ink.opacity(0.13), in: RoundedRectangle(cornerRadius: 14))
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .accessibilityLabel("휴식 시작")
        }
        // 시간이 줄어드는 동안에는 옆 버튼도 그 시간을 끝내는 버튼이다.
        if workout.held != nil {
            Button("버티기 종료") { store.advance() }.buttonStyle(FilledButton(height: 56)).frame(width: 104)
        } else if workout.restEndsAt != nil {
            stopRest
        } else if completesSet {
            Button(workout.canStartHold ? "시작" : "완료") { store.advance() }
                .buttonStyle(FilledButton(height: 56, font: .title3))
                .frame(width: 96)
                .accessibilityLabel(workout.canStartHold ? "버티기 시작" : "지금 세트 완료")
        }
    }

    private var stopRest: some View {
        Button("휴식 종료") { store.skipRest() }.buttonStyle(FilledButton.stop).frame(width: 104)
    }

    private var holding: some View {
        VStack(alignment: .leading, spacing: 0) {
            Text("버티는 중 · 남은 시간").font(.caption).foregroundStyle(Color.muted)
            if let start = workout.holdStartedAt, let end = workout.holdEndsAt, start < end {
                Text(timerInterval: start...end, countsDown: true)
                    .font(.title.weight(.black).monospacedDigit()).foregroundStyle(Color.accentText)
            }
        }
        .lineLimit(1).minimumScaleFactor(0.6)
        .frame(maxWidth: .infinity, minHeight: 56, alignment: .leading)
        .accessibilityElement(children: .combine)
    }

    /// 팝업을 닫아도 여기서 계속 줄어든다. 누르면 팝업이 다시 열리고, 쉬고 있지 않으면 휴식을 시작한다.
    private var rest: some View {
        let isResting = workout.restEndsAt != nil
        return Button {
            if isResting { store.isRestOpen = true } else { store.startRest() }
        } label: { restTime.contentShape(Rectangle()) }
        .buttonStyle(.plain)
        .accessibilityElement(children: .ignore)
        .accessibilityAddTraits(.isButton)
        .accessibilityLabel(isResting ? "휴식 중, 누르면 크게 보기" : "휴식 시작")
        .accessibilityAction { if isResting { store.isRestOpen = true } else { store.startRest() } }
    }

    /// 남은 휴식 시간. 쉬고 있지 않으면 쉴 시간
    private var restTime: some View {
        VStack(alignment: .leading, spacing: 4) {
            HStack(alignment: .firstTextBaseline, spacing: 8) {
                Text("휴식").font(.footnote).foregroundStyle(Color.muted)
                if workout.restEndsAt != nil {
                    RestCountdown(workout: workout).font(.title.weight(.bold)).foregroundStyle(Color.accentText)
                } else {
                    Text(formatClock(store.restSeconds(in: workout)))
                        .font(.title2.weight(.bold).monospacedDigit()).foregroundStyle(Color.muted)
                }
            }
            .lineLimit(1).minimumScaleFactor(0.6)
            if let start = workout.restStartedAt, let end = workout.restEndsAt, start < end {
                ProgressView(timerInterval: start...end, countsDown: true, label: { EmptyView() }, currentValueLabel: { EmptyView() })
                    .tint(Color.accentText)
                    .id(end)
            }
        }
        .frame(maxWidth: .infinity, minHeight: 56, alignment: .leading)
    }

    private var isDone: Bool { workout.next == nil && workout.completedSets > 0 }

    /// 모든 세트를 마치면 강조색으로 바뀐다.
    private var finish: some View {
        FinishButton(workout: workout) { Text("운동 종료") }
            .buttonStyle(FilledButton(background: isDone ? .accentFill : .control, foreground: isDone ? .onAccent : .ink, height: 56))
    }
}
