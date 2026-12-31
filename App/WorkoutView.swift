import SwiftUI
import WorkoutCore

/// 운동 화면. 설정에서 ‘크게 보기’를 켰으면 시작한 뒤에는 한 세트씩 크게, 아니면 목록으로 보인다.
struct WorkoutScreen: View {
    @AppStorage("bigWorkout") private var isBig = false
    let workout: Workout
    @Binding var field: SetField?
    /// 크게 보기에서 잠깐 목록으로 바꿨는지
    @Binding var showsList: Bool
    let back: () -> Void

    var body: some View {
        if isBig, workout.isStarted, !showsList {
            BigWorkoutView(workout: workout, field: $field, back: back) { showsList = true }
        } else {
            WorkoutView(workout: workout, field: $field, back: back,
                        showBig: isBig && workout.isStarted ? { showsList = false } : nil)
        }
    }
}

/// 뒤로 버튼, 운동 이름, 운동 시간
struct WorkoutHeader: View {
    let workout: Workout
    let back: () -> Void

    var body: some View {
        VStack(spacing: 10) {
            HStack(spacing: 10) {
                Button(action: back) {
                    Image(systemName: "chevron.left").font(.headline)
                        .frame(width: 44, height: 44)
                        .contentShape(Circle())
                        .glass(Circle())
                }
                .buttonStyle(.plain)
                .accessibilityLabel("뒤로")
                VStack(alignment: .leading, spacing: 0) {
                    Text(workout.name).font(.headline.weight(.black)).lineLimit(1).minimumScaleFactor(0.7)
                        .modifier(FlyPoint(flyer: .title, isLarge: true))
                    Text(subtitle).font(.caption).foregroundStyle(Color.muted).lineLimit(1).minimumScaleFactor(0.7)
                }
                Spacer(minLength: 0)
                if workout.isStarted {
                    ClockFinishButton(workout: workout)
                }
            }
            if workout.isStarted { progress }
        }
        .padding(.horizontal, 20)
        .padding(.top, 14)
        .padding(.bottom, 10)
        // 목록을 내려도 제자리에 있고, 목록은 이 밑으로 지나간다.
        .background { Color.page.ignoresSafeArea(edges: .top).shadow(color: .black.opacity(0.12), radius: 4, y: 2) }
        .zIndex(1)
    }

    private var total: Int { workout.exercises.reduce(0) { $0 + $1.sets.count } }

    private var subtitle: String {
        if workout.isStarted, !workout.isRunning { return "멈춤 · 시간을 길게 누르면 계속" }
        return workout.isStarted ? total == 0 ? "운동을 추가해 주세요" : "\(workout.completedSets) / \(total)세트" + (workout.volume > 0 ? " · \(formatVolume(workout.volume))" : "")
            : workout.plannedFor.map { korean($0, "M월 d일 운동 계획") } ?? "운동 계획"
    }

    /// 세트마다 한 칸. 세트가 많으면 한 줄로 채운다.
    private var progress: some View {
        HStack(spacing: 3) {
            if total == 0 {
                Capsule().fill(Color.control)
            } else if total <= 24 {
                ForEach(0..<total, id: \.self) { index in
                    Capsule().fill(index < workout.completedSets ? Color.accentFill : Color.control)
                }
            } else {
                ProgressView(value: Double(workout.completedSets), total: Double(total)).tint(Color.accentFill)
            }
        }
        .frame(height: 5)
        .accessibilityHidden(true)
    }
}

/// 종목에 적어 둔 메모. 누르면 고친다.
struct MemoRow: View {
    let name: String
    let memo: String
    var background = Color.page
    let edit: () -> Void

    var body: some View {
        Button(action: edit) {
            HStack(spacing: 8) {
                Image(systemName: "pencil").font(.footnote).foregroundStyle(Color.muted)
                Text(memo).font(.subheadline).lineLimit(3).multilineTextAlignment(.leading)
                Spacer(minLength: 0)
            }
            .padding(.horizontal, 12)
            .padding(.vertical, 8)
            .frame(maxWidth: .infinity, minHeight: 44)
            .background(background, in: RoundedRectangle(cornerRadius: 12))
        }
        .buttonStyle(.plain)
        .accessibilityLabel("\(name) 메모 \(memo)")
    }
}

/// 메모를 적는 창. `name`이 있으면 열린다.
struct MemoAlert: ViewModifier {
    @EnvironmentObject private var store: WorkoutStore
    @Binding var name: String?
    @State private var text = ""

    func body(content: Content) -> some View {
        content
            .onChange(of: name) { _, new in if let new { text = store.library.memo(for: new) } }
            .alert("\(name ?? "") 메모", isPresented: Binding(get: { name != nil }, set: { if !$0 { name = nil } }), presenting: name) { name in
                TextField("예: 의자 높이 4칸", text: $text)
                Button("저장") {
                    let text = text
                    store.updateLibrary { $0.setMemo(text, for: name) }
                }
                Button("취소", role: .cancel) {}
            }
    }
}

/// 목록과 ‘세트 추가’ 버튼들이 화면에서 있는 자리. 바뀔 때마다 화면을 다시 그릴 필요는 없다.
@MainActor private final class AddPlaces {
    var list = CGRect.zero
    var buttons: [UUID: CGRect] = [:]
    /// 방금 누른 버튼과, 목록에서 그 버튼이 있던 높이(0이면 맨 위, 1이면 맨 아래)
    var pressed: (id: UUID, height: CGFloat)?

    func press(_ id: UUID) {
        guard let button = buttons[id], list.height > button.height else { return }
        pressed = (id, min(1, max(0, (button.minY - list.minY) / (list.height - button.height))))
    }
}

/// 종목 목록. 하고 있는 종목을 펼쳐 두고 나머지는 한 줄로 접어 둔다. 펼친 종목은 직접 접거나 다 마칠 때까지 그대로 있다.
struct WorkoutView: View {
    @EnvironmentObject private var store: WorkoutStore
    @Environment(\.scenePhase) private var phase
    @Environment(\.barHeight) private var barHeight
    let workout: Workout
    @Binding var field: SetField?
    let back: () -> Void
    /// 크게 보기로 돌아간다. 크게 보기를 켜지 않았으면 nil
    let showBig: (() -> Void)?

    @State private var isPicking = ["picker", "maker"].contains(UserDefaults.standard.string(forKey: "demo"))
    @State private var restSetting: Exercise?
    /// 왼쪽으로 밀어 버튼이 보이는 줄
    private enum Slid: Equatable { case set(Workout.Position), exercise(UUID) }
    @State private var openRow = UserDefaults.standard.string(forKey: "demo") == "swiped"
        ? Slid.set(.init(exercise: 0, set: 1)) : nil
    @State private var replacing: Exercise?
    @State private var isSavingRoutine = false
    @State private var routineName = ""
    @State private var isCancelling = false
    @State private var memoName: String?
    @State private var editing: Exercise?
    @State private var deleting: Exercise?
    /// 하나 남은 세트를 지우려다 묻는 것인지
    @State private var isLastSet = false
    /// 이름을 눌러 연 창에서 고른 일. 창이 다 닫힌 뒤에 한다.
    @State private var afterHistory: (() -> Void)?
    /// 지난 기록을 보고 있는 종목
    @State private var historyOf: Exercise?
    @State private var addPlaces = AddPlaces()
    /// 채울 지난 날짜를 고르는 중인지
    @State private var isFilling = UserDefaults.standard.string(forKey: "demo") == "fill"

    var body: some View {
        let open = workout.openIDs
        VStack(spacing: 0) {
        WorkoutHeader(workout: workout, back: back)
        ScrollViewReader { proxy in
          Reorderable(names: workout.exercises.map(\.name), bottom: barHeight, onMove: { move($0, to: $1, proxy) }) { handle in
            Page(hasBar: true, top: 12) {
                if let showBig {
                    Button("크게 보기", action: showBig).buttonStyle(FilledButton(background: .soft, foreground: .accentText, height: 44))
                }
                PastFillRow(workout: workout) {
                    // 채우면 세트 수가 바뀔 수 있어 위치로 가리키는 것을 먼저 닫는다.
                    field = nil
                    openRow = nil
                    isFilling = true
                }
                if workout.exercises.count > 1, !workout.isStarted {
                    Text("종목을 꾹 누른 채 끌면 순서가 바뀌고, 왼쪽으로 밀면 변경·삭제가 나와요.").font(.caption).foregroundStyle(Color.muted)
                }
                ForEach(Array(workout.exercises.enumerated()), id: \.element.id) { index, exercise in
                    Group {
                        if open.contains(exercise.id) { exerciseCard(index, exercise, handle(index), proxy) } else { closedRow(exercise, handle(index)) }
                    }
                    .id(exercise.id)
                }
                if workout.isWaiting, workout.exercises.isEmpty {
                    AddExerciseCard(workout: workout, pick: { isPicking = true }) { add([$0]) }
                } else {
                    Button("+ 운동 추가") {
                        field = nil
                        isPicking = true
                    }
                    .buttonStyle(workout.exercises.isEmpty || workout.isWaiting ? FilledButton.primary : FilledButton.secondary)
                }
                if !workout.exercises.isEmpty {
                    Button("루틴으로 저장") {
                        routineName = workout.isFree == true ? store.library.planName(for: workout.exercises.map(\.name).withoutRepeats) : workout.name
                        isSavingRoutine = true
                    }
                    .buttonStyle(FilledButton.secondary)
                }
                if workout.isStarted {
                    Button("운동 취소") { isCancelling = true }
                        .buttonStyle(FilledButton(background: .clear, foreground: .dangerText, height: 44))
                }
            }
            // 한 종목을 마치면 그 종목이 접히고 다음 종목이 펼쳐진다.
            .animation(.easeOut(duration: 0.2), value: open)
            .onGeometryChange(for: CGRect.self) { $0.frame(in: .global) } action: { addPlaces.list = $0 }
          }
            .onChange(of: field) { _, new in
                guard let new, workout.contains(new.position) else { return }
                // 키패드의 다음·이전으로 다른 종목에 넘어가면 그 종목을 펼친다.
                let id = workout.exercises[new.position.exercise].id
                if !workout.openIDs.contains(id) { store.setOpen(id, true) }
                store.aim(at: id)
                withAnimation { proxy.scrollTo(rowID(new.position), anchor: .center) }
            }
            // 잠금화면에서 완료하고 앱을 열면 그 종목부터 보인다.
            .onChange(of: phase == .active ? workout.completedOutside : nil, initial: true) { _, id in
                guard let id else { return }
                Task {
                    // 화면이 자리를 잡은 뒤에 움직여야 제자리로 간다.
                    try? await Task.sleep(for: .milliseconds(100))
                    proxy.scrollTo(id, anchor: .top)
                    store.showedCompleted()
                }
            }
        }
        }
        .modifier(MemoAlert(name: $memoName))
        .sheet(isPresented: $isPicking) {
            ExercisePicker(taken: Set(workout.exercises.map(\.name)), showsRoutines: true) { add($0) }
        }
        .sheet(item: $replacing) { exercise in
            ExercisePicker(replacing: exercise.name, taken: Set(workout.exercises.map(\.name))) { names in
                guard let name = names.first else { return }
                store.replaceExercise(exercise.id, with: name)
            }
        }
        .sheet(item: $restSetting) { RestSettingView(name: $0.name).presentationDetents([.height(340)]) }
        .sheet(item: $editing) { ExerciseEditor(name: $0.name) }
        .sheet(isPresented: $isFilling) { PastFillView(workout: workout) }
        .sheet(item: $historyOf, onDismiss: {
            afterHistory?()
            afterHistory = nil
        }) { exercise in ExerciseHistoryView(name: exercise.name, actions: actions(exercise)) }
        #if DEBUG
        .onAppear {
            let demo = UserDefaults.standard.string(forKey: "demo")
            if demo == "history" { historyOf = workout.exercises.first }
            if demo == "replace" { replacing = workout.exercises.first }
            if demo == "slid", workout.exercises.count > 1 { openRow = .exercise(workout.exercises[1].id) }
        }
        #endif
        .alert("루틴으로 저장", isPresented: $isSavingRoutine) {
            TextField("루틴 이름", text: $routineName)
            Button("저장") {
                let name = routineName.trimmingCharacters(in: .whitespaces)
                let routine = Routine(name: name.isEmpty ? workout.name : name, exercises: workout.exercises.map(\.name).withoutRepeats)
                store.updateLibrary { $0.routines.append(routine) }
            }
            Button("취소", role: .cancel) {}
        }
        .alert("종목을 삭제할까요?", isPresented: Binding(get: { deleting != nil }, set: { if !$0 { deleting = nil } }),
               presenting: deleting) { exercise in
            Button("삭제", role: .destructive) {
                field = nil
                openRow = nil
                store.edit { $0.removeExercise(exercise.id) }
            }
            Button("취소", role: .cancel) {}
        } message: { Text(warning($0)) }
        .alert("이 운동을 취소할까요?", isPresented: $isCancelling) {
            Button("운동 취소", role: .destructive) { store.discard() }
            Button("계속하기", role: .cancel) {}
        } message: { Text("지금까지 완료한 세트가 저장되지 않습니다.") }
    }

    /// 운동을 넣고 그중 첫 종목을 펼친다.
    private func add(_ names: [String]) {
        let first = workout.exercises.count
        store.addExercises(names)
        guard let new = store.workout?.exercises.dropFirst(first).first else { return }
        field = nil
        openRow = nil
        store.openAdded(new.id)
    }

    private func open(_ exercise: Exercise?) {
        guard let exercise else { return }
        field = nil
        openRow = nil
        store.setOpen(exercise.id, true)
    }

    private func close(_ exercise: Exercise) {
        if let field, workout.contains(field.position), workout.exercises[field.position.exercise].id == exercise.id { self.field = nil }
        openRow = nil
        store.setOpen(exercise.id, false)
    }

    private func warning(_ exercise: Exercise) -> String {
        isLastSet ? "마지막 세트를 지우면 \(exercise.name)도 목록에서 삭제됩니다."
            : "\(exercise.name)에서 완료한 \(exercise.sets.filter(\.done).count)세트도 사라집니다."
    }

    private func rowID(_ p: Workout.Position) -> String { "\(p.exercise)-\(p.set)" }

    /// 접어 둔 종목. 누르면 펼쳐진다.
    private func closedRow(_ exercise: Exercise, _ handle: ReorderHandle) -> some View {
        let done = exercise.sets.filter(\.done).count
        let memo = store.library.memo(for: exercise.name)
        var details = [done > 0 ? "\(done) / \(exercise.sets.count)세트" : "\(exercise.sets.count)세트"]
        if let set = exercise.sets.first(where: { !$0.done }) ?? exercise.sets.last, set.kg + Double(set.reps) + Double(set.seconds ?? 0) > 0 {
            details.append(set.kg > 0 ? "\(formatKg(exercise.sets.map(\.kg).max() ?? 0))kg" : set.longText)
        }
        let detail = details.joined(separator: " · ")
        return slidable(exercise) { _ in
          HStack(spacing: 0) {
            HStack(spacing: 12) {
                FigureView(exercise: exercise.name, size: 48, isAnimated: !workout.isStarted)
                VStack(alignment: .leading, spacing: 2) {
                    Text(exercise.name).font(.callout.weight(.bold))
                    // 메모까지 한 줄에 안 들어가면 메모를 아랫줄로 내린다.
                    ViewThatFits(in: .horizontal) {
                        Text(memo.isEmpty ? detail : "\(detail) · 메모: \(memo)")
                        VStack(alignment: .leading, spacing: 2) {
                            Text(detail)
                            if !memo.isEmpty { Text("메모: \(memo)") }
                        }
                    }
                    .font(.caption).foregroundStyle(Color.muted).lineLimit(1)
                }
                Spacer(minLength: 0)
            }
            .modifier(handle)
            .onTapGesture { open(exercise) }
            Button { open(exercise) } label: {
                Image(systemName: !exercise.sets.isEmpty && done == exercise.sets.count ? "checkmark.circle.fill" : "chevron.down")
                    .font(.callout.weight(.bold)).foregroundStyle(done > 0 && done == exercise.sets.count ? Color.accentText : Color.muted)
                    .frame(width: 44, height: 48).contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .accessibilityLabel("\(exercise.name) 펼치기")
          }
          .card(padding: 10)
        }
    }

    /// 왼쪽으로 밀면 변경과 삭제가 나오는 종목. 펼친 종목은 세트 줄도 밀 수 있어 위쪽(`pan`을 붙인 곳)만 민다.
    private func slidable(_ exercise: Exercise, anywhere: Bool = true, @ViewBuilder _ content: @escaping (HorizontalPan) -> some View) -> some View {
        SwipeRow(
            isOpen: Binding(get: { openRow == .exercise(exercise.id) }, set: { openRow = $0 ? .exercise(exercise.id) : nil }),
            actions: [
                SwipeAction(label: "\(exercise.name) 변경", icon: "arrow.triangle.2.circlepath", title: "변경", color: .selected) {
                    field = nil
                    openRow = nil
                    replacing = exercise
                },
                SwipeAction(label: "\(exercise.name) 삭제", icon: "trash", title: "삭제") { askRemoval(exercise) },
            ],
            radius: 18, slidesAnywhere: anywhere, content: content)
    }

    /// 종목을 뺀다. 완료한 세트가 있으면 되돌릴 수 없으므로 먼저 묻는다.
    private func askRemoval(_ exercise: Exercise) {
        if exercise.sets.contains(where: \.done) {
            withAnimation(.easeOut(duration: 0.2)) { openRow = nil }
            isLastSet = false
            deleting = exercise
        } else {
            field = nil
            withAnimation(.easeOut(duration: 0.2)) {
                openRow = nil
                store.edit { $0.removeExercise(exercise.id) }
            }
        }
    }

    private func exerciseCard(_ index: Int, _ exercise: Exercise, _ handle: ReorderHandle, _ proxy: ScrollViewProxy) -> some View {
        let memo = store.library.memo(for: exercise.name)
        let last = store.library.previousSets(of: exercise.name, in: workout)
        return slidable(exercise, anywhere: false) { pan in
          VStack(alignment: .leading, spacing: 8) {
            HStack(spacing: 4) {
                HStack(spacing: 12) {
                    // 계획할 때만 움직이고, 운동 중에는 한 장으로 멈춰 있다.
                    FigureView(exercise: exercise.name, size: 64, isAnimated: !workout.isStarted)
                    Text(exercise.name).font(.headline.weight(.black)).lineLimit(1).minimumScaleFactor(0.7)
                        .padding(.top, 4)
                        .frame(height: 64, alignment: .top)
                    Spacer(minLength: 0)
                }
                .modifier(handle)
                .onTapGesture { showHistory(exercise) }
                .accessibilityLabel("\(exercise.name) 더 보기")
                .accessibilityAddTraits(.isButton)
                // 가운데는 휴식 시간 버튼이 겹쳐 있어 그림과 이름 쪽을 누르게 한다.
                .accessibilityActivationPoint(UnitPoint(x: 0.15, y: 0.25))
                Button { close(exercise) } label: {
                    Image(systemName: "chevron.up").font(.callout.weight(.bold)).foregroundStyle(Color.muted)
                        .frame(width: 44, height: 44)
                        .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .frame(height: 64, alignment: .top)
                .accessibilityLabel("\(exercise.name) 접기")
            }
            .overlay(alignment: .bottomLeading) { restRow(exercise, last).padding(.leading, 76).offset(y: 6) }
            .gesture(pan)
            if !memo.isEmpty { MemoRow(name: exercise.name, memo: memo) { editMemo(exercise.name) } }
            row(exercise.kinds, Text("세트"), Text("완료")) { Text($0.unit) }
                .font(.caption).foregroundStyle(Color.muted).lineLimit(1).minimumScaleFactor(0.6)
            VStack(spacing: 0) {
                ForEach(exercise.sets.indices, id: \.self) { set in
                    let position = Workout.Position(exercise: index, set: set)
                    SwipeToDelete(
                        isOpen: Binding(get: { openRow == .set(position) }, set: { openRow = $0 ? .set(position) : nil }),
                        label: "\(set + 1)세트 삭제", onDelete: { remove(position) }
                    ) {
                        setRow(position, exercise)
                            .padding(.vertical, 4)
                            .background(workout.isStarted && workout.next == position ? Color.soft : .clear,
                                        in: RoundedRectangle(cornerRadius: 14))
                            .padding(.horizontal, 10)
                    }
                }
            }
            // 삭제 버튼이 카드 끝까지 닿게 한다.
            .padding(.horizontal, -14)
            Button("+ 세트 추가") {
                openRow = nil
                addPlaces.press(exercise.id)
                store.edit { $0.addSet(to: index) }
            }
            .buttonStyle(FilledButton(background: .clear, foreground: .link, height: 44))
            .id("세트 추가 \(exercise.id)")
            .onGeometryChange(for: CGRect.self) { $0.frame(in: .global) } action: { addPlaces.buttons[exercise.id] = $0 }
            // 늘어난 만큼 목록을 올려 버튼을 누른 자리에 그대로 둔다. 스크롤하지 않고 이어서 누를 수 있다.
            .onChange(of: exercise.sets.count) {
                guard let pressed = addPlaces.pressed, pressed.id == exercise.id else { return }
                addPlaces.pressed = nil
                proxy.scrollTo("세트 추가 \(exercise.id)", anchor: UnitPoint(x: 0.5, y: pressed.height))
            }
          }
          .card(padding: 14)
        }
    }

    /// 이름을 눌러 연 창에 넣을 버튼. 휴식 시간과 메모는 그 창에 이미 있다.
    private func actions(_ exercise: Exercise) -> [ExerciseAction] {
        var actions = [action("운동 교체", "arrow.triangle.2.circlepath") { replacing = exercise }]
        // 맨몸 운동에만 무게를 달고 하는 칸을 켜고 끈다.
        if exercise.measure == .reps {
            let adds = exercise.kinds.contains(.kg)
            actions.append(action(adds ? "무게 빼기" : "무게 추가", adds ? "minus" : "plus") {
                store.edit { w in
                    if let index = w.exercises.firstIndex(where: { $0.id == exercise.id }) { w.exercises[index].setAddsWeight(!adds) }
                }
            })
        }
        if store.library.isCustom(exercise.name) { actions.append(action("내 운동 수정", "pencil") { editing = exercise }) }
        actions.append(action("운동 삭제", "trash", isRemoval: true) { askRemoval(exercise) })
        return actions
    }

    private func action(_ title: String, _ icon: String, isRemoval: Bool = false, run: @escaping () -> Void) -> ExerciseAction {
        ExerciseAction(title: title, icon: icon, isRemoval: isRemoval) { afterHistory = run }
    }

    /// 휴식 시간 버튼과, 적어 둔 세트의 볼륨과 지난번과의 차이
    private func restRow(_ exercise: Exercise, _ last: [WorkoutSet]?) -> some View {
        let volume = exercise.sets.plannedVolume
        let change = last.map { (volume - $0.plannedVolume).rounded() } ?? 0
        return HStack(spacing: 14) {
            Button {
                field = nil
                restSetting = exercise
            } label: {
                HStack(spacing: 5) {
                    Image(systemName: "stopwatch")
                    Text(formatClock(exercise.restSeconds)).monospacedDigit()
                }
                    .foregroundStyle(Color.ink)
                    .fixedSize()
                    .padding(.horizontal, 10)
                    .frame(height: 32)
                    .background(Color.soft, in: RoundedRectangle(cornerRadius: 11))
                    .frame(minHeight: 44)
                    .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .accessibilityLabel("\(exercise.name) 휴식 시간 \(formatClock(exercise.restSeconds))")
            HStack(spacing: 4) {
                Text(total(exercise)).foregroundStyle(Color.muted)
                if change != 0 {
                    Text((change > 0 ? "+" : "−") + formatVolume(abs(change)))
                        .foregroundStyle(change > 0 ? Color.link : Color.dangerText)
                }
            }
            .lineLimit(1).minimumScaleFactor(0.6)
            .accessibilityElement(children: .combine)
        }
        .font(.footnote.weight(.bold))
    }

    /// 적어 둔 세트의 합계. 무게가 없으면 횟수나 시간을 더한다.
    private func total(_ exercise: Exercise) -> String {
        if exercise.kinds.contains(.kg) { return formatVolume(exercise.sets.plannedVolume) }
        if exercise.kinds == [.reps] { return "총 \(exercise.sets.reduce(0) { $0 + $1.reps })회" }
        let km = (exercise.sets.reduce(0) { $0 + ($1.km ?? 0) } * 100).rounded() / 100
        return "총 " + WorkoutSet(seconds: exercise.sets.reduce(0) { $0 + ($1.seconds ?? 0) }, km: km).longText
    }

    private func showHistory(_ exercise: Exercise) {
        field = nil
        openRow = nil
        historyOf = exercise
    }

    private func editMemo(_ name: String) {
        field = nil
        memoName = name
    }

    /// 세트를 지운다. 숫자를 고치던 중이면 이어서 고친다. 하나 남은 세트면 종목을 지울지 묻는다.
    private func remove(_ position: Workout.Position) {
        guard workout.contains(position) else { return }
        if workout.exercises[position.exercise].sets.count == 1 {
            isLastSet = true
            deleting = workout.exercises[position.exercise]
            return
        }
        // 키패드는 위치로 세트를 가리키므로 옮긴 자리로 맞춘다.
        field = field?.afterRemoving(position, from: workout)
        withAnimation(.easeOut(duration: 0.2)) {
            openRow = nil
            store.edit { $0.removeSet(position) }
        }
    }

    private func move(_ index: Int, to target: Int, _ proxy: ScrollViewProxy) {
        guard workout.exercises.indices.contains(index) else { return }
        let id = workout.exercises[index].id
        // 열려 있는 키패드는 위치로 칸을 가리키므로 순서를 바꾸기 전에 닫는다.
        field = nil
        openRow = nil
        store.edit { $0.exercises.moveItem(from: index, to: target) }
        Task {
            // 목록이 새 순서로 자리를 잡은 뒤에, 멀리 옮긴 종목이 어디로 갔는지 보이게 한다.
            try? await Task.sleep(for: .milliseconds(50))
            proxy.scrollTo(id, anchor: .center)
        }
    }

    private func setRow(_ position: Workout.Position, _ exercise: Exercise) -> some View {
        row(exercise.kinds,
            // 번호를 누르면 아래 바가 이 종목의 아직 안 한 첫 세트를 가리킨다.
            Button {
                field = nil
                openRow = nil
                store.aim(at: exercise.id)
            } label: {
                Text("\(position.set + 1)").font(.callout.weight(.bold)).foregroundStyle(Color.muted)
                    .frame(maxWidth: .infinity, minHeight: 44).contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .accessibilityLabel("\(position.set + 1)세트 고르기"),
            doneButton(position, isDone: exercise.sets[position.set].done)) { kind in
                if workout.held == position, let start = workout.holdStartedAt, let end = workout.holdEndsAt {
                    HoldCell(start: start, end: end)
                } else {
                    SetCell(workout: workout, target: SetField(position, kind), field: $field)
                }
            }
            .id(rowID(position))
    }

    /// 키패드로 숫자를 고치다가도 바로 완료할 수 있다. 세트는 줄을 왼쪽으로 밀어 지운다.
    private func doneButton(_ position: Workout.Position, isDone: Bool) -> some View {
        Button {
            if !isDone { field = nil }
            store.toggle(position)
        } label: {
            Image(systemName: isDone ? "checkmark" : "circle")
                .font(.callout.weight(.bold))
                .foregroundStyle(isDone ? .onAccent : Color.muted)
                .frame(maxWidth: .infinity, minHeight: 44)
                .background(isDone ? Color.accentFill : Color.control, in: RoundedRectangle(cornerRadius: 12))
        }
        .buttonStyle(.plain)
        .disabled(workout.isAhead(of: Date()))
        .accessibilityLabel("\(position.set + 1)세트 완료")
        .accessibilityAddTraits(isDone ? .isSelected : [])
    }

    private func row(_ kinds: [SetField.Kind], _ number: some View, _ done: some View,
                     @ViewBuilder cell: @escaping (SetField.Kind) -> some View) -> some View {
        HStack(spacing: 7) {
            number.frame(width: 26)
            ForEach(kinds, id: \.self) { cell($0).frame(maxWidth: .infinity) }
            done.frame(width: 46)
        }
        .padding(.horizontal, 4)
    }
}
