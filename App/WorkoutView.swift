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
                    ClockButton(workout: workout)
                    FinishButton(workout: workout) {
                        Text("종료").font(.subheadline.weight(.bold))
                            .frame(width: 60, height: 44)
                            .contentShape(Capsule())
                            .glass(Capsule())
                    }
                    .buttonStyle(.plain)
                    .accessibilityLabel("운동 종료")
                }
            }
            if workout.isStarted { progress }
        }
    }

    private var total: Int { workout.exercises.reduce(0) { $0 + $1.sets.count } }

    private var subtitle: String {
        workout.isStarted ? total == 0 ? "운동을 추가해 주세요" : "\(workout.completedSets) / \(total)세트" + (workout.volume > 0 ? " · \(formatVolume(workout.volume))" : "")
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

/// 종목 목록. 하고 있는 종목만 펼치고 나머지는 한 줄로 접어 둔다.
struct WorkoutView: View {
    @EnvironmentObject private var store: WorkoutStore
    let workout: Workout
    @Binding var field: SetField?
    let back: () -> Void
    /// 크게 보기로 돌아간다. 크게 보기를 켜지 않았으면 nil
    let showBig: (() -> Void)?

    @State private var isPicking = ["picker", "maker"].contains(UserDefaults.standard.string(forKey: "demo"))
    @State private var restSetting: Exercise?
    /// 왼쪽으로 밀어 삭제 버튼이 보이는 세트
    @State private var openRow = UserDefaults.standard.string(forKey: "demo") == "swiped"
        ? Workout.Position(exercise: 0, set: 1) : nil
    @State private var replacing: Exercise?
    @State private var isSavingRoutine = false
    @State private var routineName = ""
    @State private var isCancelling = false
    @State private var memoName: String?
    @State private var editing: Exercise?
    @State private var deleting: Exercise?
    /// 지난 기록을 보고 있는 종목
    @State private var historyOf: Exercise?
    /// 채울 지난 날짜를 고르는 중인지
    @State private var isFilling = UserDefaults.standard.string(forKey: "demo") == "fill"
    /// 펼친 종목
    @State private var opened: UUID?

    private var openIndex: Int { workout.exercises.firstIndex { $0.id == opened } ?? workout.next?.exercise ?? 0 }
    private var nextID: UUID? { workout.next.map { workout.exercises[$0.exercise].id } }

    var body: some View {
        ScrollViewReader { proxy in
          Reorderable(names: workout.exercises.map(\.name), onMove: { move($0, to: $1) }) { handle in
            Page(hasBar: true) {
                WorkoutHeader(workout: workout, back: back)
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
                    Text("종목 이름을 꾹 누른 채 끌면 순서를 바꿀 수 있어요.").font(.caption).foregroundStyle(Color.muted)
                }
                ForEach(Array(workout.exercises.enumerated()), id: \.element.id) { index, exercise in
                    if index == openIndex { exerciseCard(index, exercise, handle(index)) } else { closedRow(exercise, handle(index)) }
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
          }
            .onChange(of: field) { _, new in
                guard let new, workout.contains(new.position) else { return }
                // 키패드의 다음·이전으로 다른 종목에 넘어가면 그 종목을 펼친다.
                opened = workout.exercises[new.position.exercise].id
                withAnimation { proxy.scrollTo(rowID(new.position), anchor: .center) }
            }
            // 한 종목을 마치면 다음 종목이 펼쳐진다. 모두 마쳤으면 마지막 종목을 그대로 둔다.
            .onChange(of: nextID) { old, new in
                withAnimation(.easeOut(duration: 0.2)) { opened = new ?? old }
            }
        }
        .modifier(MemoAlert(name: $memoName))
        .sheet(isPresented: $isPicking) {
            ExercisePicker(taken: Set(workout.exercises.map(\.name)), showsRoutines: true) { add($0) }
        }
        .sheet(item: $replacing) { exercise in
            ExercisePicker(replacing: exercise.name, taken: Set(workout.exercises.map(\.name))) { names in
                guard let name = names.first else { return }
                open(store.replaceExercise(exercise.id, with: name))
            }
        }
        .sheet(item: $restSetting) { RestSettingView(name: $0.name).presentationDetents([.height(340)]) }
        .sheet(item: $editing) { ExerciseEditor(name: $0.name) }
        .sheet(isPresented: $isFilling) { PastFillView(workout: workout) }
        .sheet(item: $historyOf) { ExerciseHistoryView(name: $0.name) }
        #if DEBUG
        .onAppear {
            let demo = UserDefaults.standard.string(forKey: "demo")
            if demo == "history" { historyOf = workout.exercises.first }
            if demo == "replace" { replacing = workout.exercises.first }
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
        .alert("이 종목을 삭제할까요?", isPresented: Binding(get: { deleting != nil }, set: { if !$0 { deleting = nil } }),
               presenting: deleting) { exercise in
            Button("삭제", role: .destructive) { store.edit { $0.removeExercise(exercise.id) } }
            Button("취소", role: .cancel) {}
        } message: { Text("\($0.name)에서 완료한 \($0.sets.filter(\.done).count)세트도 사라집니다.") }
        .alert("이 운동을 취소할까요?", isPresented: $isCancelling) {
            Button("운동 취소", role: .destructive) { store.discard() }
            Button("계속하기", role: .cancel) {}
        } message: { Text("지금까지 완료한 세트가 저장되지 않습니다.") }
    }

    /// 운동을 넣고 그중 첫 종목을 펼친다.
    private func add(_ names: [String]) {
        let first = workout.exercises.count
        store.addExercises(names)
        open(store.workout?.exercises.dropFirst(first).first)
    }

    private func open(_ exercise: Exercise?) {
        guard let exercise else { return }
        field = nil
        openRow = nil
        withAnimation(.easeOut(duration: 0.2)) { opened = exercise.id }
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
        return HStack(spacing: 0) {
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

    private func exerciseCard(_ index: Int, _ exercise: Exercise, _ handle: ReorderHandle) -> some View {
        let memo = store.library.memo(for: exercise.name)
        let last = store.library.previousSets(of: exercise.name, in: workout)
        return VStack(alignment: .leading, spacing: 8) {
            HStack(spacing: 4) {
                HStack(spacing: 12) {
                    // 계획할 때만 움직이고, 운동 중에는 한 장으로 멈춰 있다.
                    FigureView(exercise: exercise.name, size: 64, isAnimated: !workout.isStarted)
                        .modifier(FlyPoint(flyer: .figure, isLarge: true, isOn: exercise.id == nextID))
                    Text(exercise.name).font(.headline.weight(.black)).lineLimit(1).minimumScaleFactor(0.7)
                        .padding(.top, 4)
                        .frame(height: 64, alignment: .top)
                    Spacer(minLength: 0)
                }
                .modifier(handle)
                .onTapGesture { showHistory(exercise) }
                .overlay(alignment: .bottomLeading) { restRow(exercise, last).padding(.leading, 76).offset(y: 6) }
                menu(exercise, memo)
            }
            if !memo.isEmpty { MemoRow(name: exercise.name, memo: memo) { editMemo(exercise.name) } }
            row(exercise.kinds, Text("세트"), Text("지난번"), Text("완료")) { Text($0.unit) }
                .font(.caption).foregroundStyle(Color.muted).lineLimit(1).minimumScaleFactor(0.6)
            VStack(spacing: 0) {
                ForEach(exercise.sets.indices, id: \.self) { set in
                    let position = Workout.Position(exercise: index, set: set)
                    SwipeToDelete(
                        isOpen: Binding(get: { openRow == position }, set: { openRow = $0 ? position : nil }),
                        label: "\(set + 1)세트 삭제", onDelete: { remove(position) }
                    ) {
                        setRow(position, exercise, last: last.flatMap { $0.indices.contains(set) ? $0[set] : nil })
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
                store.edit { $0.addSet(to: index) }
            }
            .buttonStyle(FilledButton(background: .clear, foreground: .link, height: 44))
        }
        .card(padding: 14)
    }

    private func menu(_ exercise: Exercise, _ memo: String) -> some View {
        Menu {
            Button("지난 기록", systemImage: "chart.line.uptrend.xyaxis") { showHistory(exercise) }
            if exercise.measure == .reps {
                let adds = exercise.kinds.contains(.kg)
                Button(adds ? "무게 칸 없애기" : "무게도 적기", systemImage: adds ? "minus" : "plus") {
                    field = nil
                    store.edit { w in
                        if let index = w.exercises.firstIndex(where: { $0.id == exercise.id }) { w.exercises[index].setAddsWeight(!adds) }
                    }
                }
            }
            Button(memo.isEmpty ? "메모 쓰기" : "메모 고치기", systemImage: "pencil") { editMemo(exercise.name) }
            if store.library.isCustom(exercise.name) {
                Button("내 운동 수정", systemImage: "pencil") {
                    field = nil
                    editing = exercise
                }
            }
            Button("운동 교체", systemImage: "arrow.triangle.2.circlepath") {
                field = nil
                openRow = nil
                replacing = exercise
            }
            Button("운동 삭제", systemImage: "trash", role: .destructive) {
                field = nil
                openRow = nil
                // 완료한 세트가 있으면 되돌릴 수 없으므로 먼저 묻는다.
                if exercise.sets.contains(where: \.done) { deleting = exercise } else { store.edit { $0.removeExercise(exercise.id) } }
            }
        } label: {
            Image(systemName: "ellipsis").font(.headline).foregroundStyle(Color.muted)
                .frame(width: 44, height: 64, alignment: .trailing)
                .contentShape(Rectangle())
        }
        .accessibilityLabel("\(exercise.name) 더 보기")
    }

    /// 휴식 시간과, 적어 둔 세트의 볼륨과 지난번과의 차이
    private func restRow(_ exercise: Exercise, _ last: [WorkoutSet]?) -> some View {
        let volume = exercise.sets.plannedVolume
        let change = last.map { (volume - $0.plannedVolume).rounded() } ?? 0
        return HStack(spacing: 8) {
            Button {
                field = nil
                restSetting = exercise
            } label: {
                Label(formatClock(exercise.restSeconds), systemImage: "stopwatch")
                    .foregroundStyle(Color.link)
                    .fixedSize()
                    .frame(minWidth: 60, minHeight: 44, alignment: .leading)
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
        historyOf = exercise
    }

    private func editMemo(_ name: String) {
        field = nil
        memoName = name
    }

    private func remove(_ position: Workout.Position) {
        // 키패드와 열린 줄은 위치로 세트를 가리키므로 먼저 닫는다.
        field = nil
        withAnimation(.easeOut(duration: 0.2)) {
            openRow = nil
            store.edit { $0.removeSet(position) }
        }
    }

    private func move(_ index: Int, to target: Int) {
        // 열려 있는 키패드는 위치로 칸을 가리키므로 순서를 바꾸기 전에 닫는다.
        field = nil
        openRow = nil
        store.edit { $0.exercises.moveItem(from: index, to: target) }
    }

    private func setRow(_ position: Workout.Position, _ exercise: Exercise, last: WorkoutSet?) -> some View {
        row(exercise.kinds,
            Text("\(position.set + 1)").font(.callout.weight(.bold)).foregroundStyle(Color.muted),
            Text(last?.shortText.replacingOccurrences(of: " · ", with: "\n") ?? "-").font(.footnote).foregroundStyle(Color.muted)
                .multilineTextAlignment(.center).lineLimit(2).minimumScaleFactor(0.6),
            doneButton(position, isDone: exercise.sets[position.set].done)) { kind in
                if workout.held == position, let start = workout.holdStartedAt, let end = workout.holdEndsAt {
                    HoldCell(start: start, end: end)
                } else {
                    SetCell(workout: workout, target: SetField(position, kind), field: $field)
                }
            }
            .id(rowID(position))
    }

    /// 키패드로 숫자를 고치는 동안에는 완료 대신 삭제가 나온다.
    @ViewBuilder private func doneButton(_ position: Workout.Position, isDone: Bool) -> some View {
        if field != nil {
            Button { remove(position) } label: {
                Image(systemName: "trash").font(.title3).foregroundStyle(Color.dangerText)
                    .frame(maxWidth: .infinity, minHeight: 44)
                    .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .accessibilityLabel("\(position.set + 1)세트 삭제")
        } else {
            Button { store.toggle(position) } label: {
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
    }

    private func row(_ kinds: [SetField.Kind], _ number: some View, _ last: some View, _ done: some View,
                     @ViewBuilder cell: @escaping (SetField.Kind) -> some View) -> some View {
        HStack(spacing: 7) {
            number.frame(width: 26)
            last.frame(width: 54)
            ForEach(kinds, id: \.self) { cell($0).frame(maxWidth: .infinity) }
            done.frame(width: 46)
        }
        .padding(.horizontal, 4)
    }
}
