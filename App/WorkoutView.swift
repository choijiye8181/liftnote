import SwiftUI
import WorkoutCore

/// 운동 진행 화면
struct WorkoutView: View {
    @EnvironmentObject private var store: WorkoutStore
    let workout: Workout
    @Binding var field: SetField?
    let back: () -> Void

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
    @State private var memoText = ""

    var body: some View {
        ScrollViewReader { proxy in
          Reorderable(names: workout.exercises.map(\.name), onMove: { move($0, to: $1) }) { handle in
            Page {
                ZStack(alignment: .leading) {
                    VStack(spacing: 2) {
                        Text(workout.name).font(.title3.weight(.black)).lineLimit(1).minimumScaleFactor(0.7)
                        Text(workout.isStarted ? "완료 \(workout.completedSets)세트 · \(formatVolume(workout.volume))" : workout.plannedFor.map { korean($0, "M월 d일 운동 계획") } ?? "운동 계획")
                            .font(.footnote).foregroundStyle(Color.muted)
                    }
                    .padding(.horizontal, 48)
                    .frame(maxWidth: .infinity)
                    Button(action: back) {
                        Image(systemName: "chevron.left")
                            .font(.title3.weight(.bold))
                            .frame(width: 44, height: 44, alignment: .leading)
                            .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                    .accessibilityLabel("뒤로")
                }
                .padding(.vertical, -8)
                if workout.exercises.count > 1 {
                    Text("종목 이름을 꾹 누른 채 끌면 순서를 바꿀 수 있어요.").font(.caption).foregroundStyle(Color.muted)
                }
                ForEach(Array(workout.exercises.enumerated()), id: \.element.id) { index, exercise in
                    exerciseCard(index, exercise, handle(index))
                }
                Button("+ 운동 추가") {
                    field = nil
                    isPicking = true
                }
                .buttonStyle(workout.exercises.isEmpty ? FilledButton.primary : FilledButton.secondary)
                if !workout.exercises.isEmpty {
                    Button("루틴으로 저장") {
                        routineName = workout.name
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
                withAnimation { proxy.scrollTo(rowID(new.position), anchor: .center) }
            }
        }
        .alert("\(memoName ?? "") 메모", isPresented: Binding(get: { memoName != nil }, set: { if !$0 { memoName = nil } })) {
            TextField("예: 의자 높이 4칸", text: $memoText)
            Button("저장") {
                guard let name = memoName else { return }
                let text = memoText
                store.updateLibrary { $0.setMemo(text, for: name) }
            }
            Button("취소", role: .cancel) {}
        }
        .sheet(isPresented: $isPicking) { ExercisePicker(showsRoutines: true, onPick: store.addExercises) }
        .sheet(item: $replacing) { exercise in
            ExercisePicker(replacing: exercise.name) { names in
                if let name = names.first { store.replaceExercise(exercise.id, with: name) }
            }
        }
        .sheet(item: $restSetting) { RestSettingView(name: $0.name).presentationDetents([.height(340)]) }
        .alert("루틴으로 저장", isPresented: $isSavingRoutine) {
            TextField("루틴 이름", text: $routineName)
            Button("저장") {
                let name = routineName.trimmingCharacters(in: .whitespaces)
                let routine = Routine(name: name.isEmpty ? workout.name : name, exercises: workout.exercises.map(\.name))
                store.updateLibrary { $0.routines.append(routine) }
            }
            Button("취소", role: .cancel) {}
        }
        .alert("이 운동을 취소할까요?", isPresented: $isCancelling) {
            Button("운동 취소", role: .destructive) { store.discard() }
            Button("계속하기", role: .cancel) {}
        } message: { Text("지금까지 완료한 세트가 저장되지 않습니다.") }
    }

    private func rowID(_ p: Workout.Position) -> String { "\(p.exercise)-\(p.set)" }

    private func exerciseCard(_ index: Int, _ exercise: Exercise, _ handle: ReorderHandle) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack(spacing: 4) {
                HStack(spacing: 10) {
                    Text("\(index + 1)").foregroundStyle(Color.accentText)
                    // 계획할 때만 움직이고, 운동 중에는 한 장으로 멈춰 있다.
                    FigureView(exercise: exercise.name, size: 56, isAnimated: !workout.isStarted)
                    Text("\(store.library.part(of: exercise.name).rawValue) | \(exercise.name)")
                    Spacer(minLength: 0)
                }
                .font(.headline)
                .modifier(handle)
                Menu {
                    Button("운동 교체", systemImage: "arrow.triangle.2.circlepath") {
                        field = nil
                        openRow = nil
                        replacing = exercise
                    }
                    Button("운동 삭제", systemImage: "trash", role: .destructive) {
                        field = nil
                        openRow = nil
                        store.edit { $0.exercises.removeAll { $0.id == exercise.id } }
                    }
                } label: {
                    Image(systemName: "ellipsis").rotationEffect(.degrees(90))
                        .font(.headline).foregroundStyle(Color.muted)
                        .frame(width: 32, height: 44, alignment: .trailing)
                        .contentShape(Rectangle())
                }
                .accessibilityLabel("\(exercise.name) 더 보기")
            }
            volumeRow(exercise)
            memoBox(exercise)
            Text(store.library.lastSets(of: exercise.name).map { "지난번 \($0.summary)" } ?? "이전 기록 없음")
                .font(.caption).foregroundStyle(Color.muted)
            row(Text("세트"), Text("kg"), Text("회"), Text("완료"))
                .font(.caption).foregroundStyle(Color.muted)
            VStack(spacing: 0) {
                ForEach(exercise.sets.indices, id: \.self) { set in
                    let position = Workout.Position(exercise: index, set: set)
                    SwipeToDelete(
                        isOpen: Binding(get: { openRow == position }, set: { openRow = $0 ? position : nil }),
                        label: "\(set + 1)세트 삭제", onDelete: { remove(position) }
                    ) {
                        setRow(position, exercise.sets[set]).padding(.horizontal, 14).padding(.vertical, 4)
                    }
                }
            }
            // 삭제 버튼이 카드 끝까지 닿게 한다.
            .padding(.horizontal, -14)
            HStack(spacing: 8) {
                Button {
                    remove(Workout.Position(exercise: index, set: exercise.sets.count - 1))
                } label: { Label("세트 삭제", systemImage: "minus") }
                    .buttonStyle(FilledButton(background: .clear, foreground: .muted, height: 44))
                    .disabled(exercise.sets.isEmpty)
                Button {
                    openRow = nil
                    store.edit { $0.addSet(to: index) }
                } label: { Label("세트 추가", systemImage: "plus") }
                    .buttonStyle(FilledButton(background: .clear, foreground: .accentText, height: 44))
            }
        }
        .card(padding: 14)
    }

    /// 적어 둔 세트의 볼륨과 지난번과의 차이, 휴식 시간
    private func volumeRow(_ exercise: Exercise) -> some View {
        let volume = exercise.sets.plannedVolume
        let change = store.library.lastSets(of: exercise.name).map { (volume - $0.plannedVolume).rounded() } ?? 0
        return HStack(spacing: 8) {
            HStack(spacing: 0) {
                Text("종목 볼륨 \(formatVolume(volume))")
                if change != 0 {
                    Text((change > 0 ? "+" : "−") + formatVolume(abs(change)))
                        .foregroundStyle(change > 0 ? Color.accentText : Color.dangerText)
                }
            }
            .lineLimit(1).minimumScaleFactor(0.7)
            Color.muted.frame(width: 1, height: 14)
            Button {
                field = nil
                restSetting = exercise
            } label: {
                Label(formatClock(exercise.restSeconds), systemImage: "stopwatch")
                    .frame(minWidth: 64, minHeight: 44, alignment: .leading)
                    .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .accessibilityLabel("\(exercise.name) 휴식 시간 \(formatClock(exercise.restSeconds))")
        }
        .font(.subheadline.weight(.bold))
        .padding(.vertical, -8)
    }

    private func memoBox(_ exercise: Exercise) -> some View {
        let memo = store.library.memo(for: exercise.name)
        return Button {
            field = nil
            memoText = memo
            memoName = exercise.name
        } label: {
            Text(memo.isEmpty ? "메모" : memo)
                .font(.subheadline)
                .foregroundStyle(memo.isEmpty ? Color.muted : Color.ink)
                .lineLimit(3)
                .multilineTextAlignment(.leading)
                .padding(.horizontal, 12)
                .padding(.vertical, 8)
                .frame(maxWidth: .infinity, minHeight: 44, alignment: .leading)
                .background(Color.page, in: RoundedRectangle(cornerRadius: 12))
        }
        .buttonStyle(.plain)
        .accessibilityLabel("\(exercise.name) 메모 \(memo)")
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

    private func setRow(_ position: Workout.Position, _ set: WorkoutSet) -> some View {
        row(Text("\(position.set + 1)").font(.callout.weight(.bold)).foregroundStyle(Color.muted)
                .frame(maxWidth: .infinity, minHeight: 44)
                .background(Color.control, in: RoundedRectangle(cornerRadius: 12)),
            cell(SetField(position, .kg), label: "무게"),
            cell(SetField(position, .reps), label: "횟수"),
            doneButton(position, isDone: set.done))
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
                    .foregroundStyle(isDone ? .white : Color.muted)
                    .frame(maxWidth: .infinity, minHeight: 44)
                    .background(isDone ? Color.accentBlue : Color.control, in: RoundedRectangle(cornerRadius: 12))
            }
            .buttonStyle(.plain)
            .disabled(workout.isAhead(of: Date()))
            .accessibilityLabel("\(position.set + 1)세트 완료")
            .accessibilityAddTraits(isDone ? .isSelected : [])
        }
    }

    private func row(_ a: some View, _ b: some View, _ c: some View, _ d: some View) -> some View {
        HStack(spacing: 8) {
            a.frame(width: 44)
            b.frame(maxWidth: .infinity)
            c.frame(maxWidth: .infinity)
            d.frame(width: 52)
        }
    }

    private func cell(_ target: SetField, label: String) -> some View {
        Button { field = target } label: {
            Text(formatKg(workout.value(of: target)))
                .font(.callout.weight(.bold).monospacedDigit())
                .frame(maxWidth: .infinity, minHeight: 44)
                .background(Color.page, in: RoundedRectangle(cornerRadius: 12))
                .overlay {
                    RoundedRectangle(cornerRadius: 12)
                        .stroke(field == target ? Color.accentText : Color.control, lineWidth: 2)
                }
        }
        .buttonStyle(.plain)
        .accessibilityLabel("\(target.position.set + 1)세트 \(label) \(formatKg(workout.value(of: target)))")
    }
}

/// 화면 아래의 휴식 타이머 | 운동 시간 | 운동 시작·종료
struct WorkoutBar: View {
    @EnvironmentObject private var store: WorkoutStore
    let workout: Workout
    @State private var isConfirmingEmpty = false
    /// 글자를 키워도 시간이 잘리지 않도록 버튼 폭을 정해 두고 나머지를 시간에 준다.
    private static let buttonWidth: CGFloat = 104

    var body: some View {
        Group {
            if let day = workout.plannedFor, workout.isAhead(of: Date()) {
                Button(korean(day, "M월 d일 계획 저장")) {
                    withAnimation(.easeOut(duration: 0.25)) { store.savePlan() }
                }
                .buttonStyle(FilledButton(height: 60))
                .disabled(workout.exercises.isEmpty)
                .opacity(workout.exercises.isEmpty ? 0.4 : 1)
            } else {
                clocksAndButton
            }
        }
        .padding(.horizontal, 14)
        .padding(.vertical, 8)
        .overlay(alignment: .top) { Color.control.frame(height: 1) }
        .alert("완료한 세트가 없습니다", isPresented: $isConfirmingEmpty) {
            Button("저장하지 않고 종료", role: .destructive) { store.discard() }
            Button("계속하기", role: .cancel) {}
        }
    }

    private var clocksAndButton: some View {
        HStack(spacing: 8) {
          HStack(spacing: 0) {
            Button {
                if workout.restEndsAt != nil { store.isRestOpen = true } else { store.startRest() }
            } label: {
                tile("휴식 타이머", color: workout.restEndsAt != nil ? .accentText : .muted) {
                    if workout.restEndsAt != nil {
                        RestCountdown(workout: workout).multilineTextAlignment(.center)
                    } else {
                        Text(formatClock(workout.next.map { workout.exercises[$0.exercise].restSeconds } ?? 90))
                    }
                }
            }
            Color.muted.opacity(0.4).frame(width: 1, height: 34)
            Button { store.toggleClock() } label: {
                TimelineView(.periodic(from: .now, by: 1)) { context in
                    tile(!workout.isStarted ? "운동 시간" : workout.isRunning ? "운동 시간 ❙❙" : "일시정지 ▶", color: .ink) {
                        Text(formatClock(Int(workout.elapsed(at: context.date))))
                    }
                }
            }
            .disabled(!workout.isStarted)
          }
          .background(Color.control, in: RoundedRectangle(cornerRadius: 14))
            if workout.isStarted {
                Button("운동 종료") {
                    if workout.completedSets == 0 { isConfirmingEmpty = true } else { store.requestFinish() }
                }
                .buttonStyle(FilledButton(height: 60)).frame(width: Self.buttonWidth)
            } else {
                Button("운동 시작") { store.start() }
                    .buttonStyle(FilledButton(height: 60)).frame(width: Self.buttonWidth)
            }
        }
        .buttonStyle(.plain)
    }

    private func tile(_ title: String, color: Color, @ViewBuilder value: () -> some View) -> some View {
        VStack(spacing: 2) {
            value().font(.headline.monospacedDigit()).foregroundStyle(color)
            Text(title).font(.caption2).foregroundStyle(Color.muted)
        }
        .lineLimit(1)
        .minimumScaleFactor(0.6)
        .padding(.horizontal, 6)
        .frame(maxWidth: .infinity, minHeight: 60)
        .contentShape(Rectangle())
    }
}

/// 무게·횟수를 넣는 숫자 키패드. 칸이 바뀔 때마다 새로 만들어진다.
struct KeypadView: View {
    @EnvironmentObject private var store: WorkoutStore
    let workout: Workout
    let field: SetField
    let move: (SetField?) -> Void
    @State private var entry: NumberEntry

    init(workout: Workout, field: SetField, move: @escaping (SetField?) -> Void) {
        self.workout = workout
        self.field = field
        self.move = move
        _entry = State(initialValue: NumberEntry(workout.value(of: field), allowsDecimal: field.kind == .kg))
    }

    var body: some View {
        VStack(spacing: 0) {
            HStack(spacing: 10) {
                icon("arrow.up", "위 세트") { move(workout.fieldVertically(from: field, by: -1)) }
                icon("arrow.down", "아래 세트") { move(workout.fieldVertically(from: field, by: 1)) }
                Text("\(workout.exercises[field.position.exercise].name) · \(field.position.set + 1)세트 \(field.kind == .kg ? "무게" : "횟수")")
                    .font(.footnote).foregroundStyle(Color.muted)
                    .lineLimit(1).minimumScaleFactor(0.7)
                    .frame(maxWidth: .infinity)
                Button { move(nil) } label: {
                    Image(systemName: "keyboard.chevron.compact.down").font(.title2).frame(width: 52, height: 44)
                        .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .accessibilityLabel("키패드 닫기")
            }
            .padding(.horizontal, 10)
            .padding(.vertical, 6)
            .background(Color.control)
            HStack(spacing: 18) {
                Grid(horizontalSpacing: 7, verticalSpacing: 7) {
                    GridRow { digit(1); digit(2); digit(3) }
                    GridRow { digit(4); digit(5); digit(6) }
                    GridRow { digit(7); digit(8); digit(9) }
                    GridRow {
                        key(".", .dot).disabled(field.kind == .reps).opacity(field.kind == .reps ? 0.4 : 1)
                        digit(0)
                        Button { press(.delete) } label: { Image(systemName: "delete.left") }.accessibilityLabel("지우기")
                    }
                }
                .containerRelativeFrame(.horizontal) { width, _ in (width - 38) * 0.68 }
                VStack(spacing: 7) {
                    HStack(spacing: 7) { key("−1", .add(-1)); key("+1", .add(1)) }
                    HStack(spacing: 7) { key("−5", .add(-5)); key("+5", .add(5)) }
                    Button("이전") { move(workout.field(from: field, by: -1)) }
                    Button("다음") { move(workout.field(from: field, by: 1)) }
                        .buttonStyle(KeyButton(background: .accentBlue, foreground: .white))
                }
            }
            .buttonStyle(KeyButton())
            .padding(10)
        }
        .background(Color.card.ignoresSafeArea(edges: .bottom))
    }

    private func digit(_ n: Int) -> some View { key("\(n)", .digit(n)) }

    private func key(_ label: String, _ key: NumberEntry.Key) -> some View {
        Button(label) { press(key) }
    }

    private func icon(_ name: String, _ label: String, _ action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Image(systemName: name).font(.headline).frame(width: 50, height: 42)
                .background(Color.muted.opacity(0.35), in: RoundedRectangle(cornerRadius: 8))
        }
        .buttonStyle(.plain)
        .accessibilityLabel(label)
    }

    private func press(_ key: NumberEntry.Key) {
        entry.press(key)
        store.edit { $0.setValue(entry.value, of: field) }
    }
}

/// 키패드의 큰 숫자 버튼
private struct KeyButton: ButtonStyle {
    var background = Color.control
    var foreground = Color.ink

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(.title2.weight(.bold).monospacedDigit())
            .foregroundStyle(foreground)
            .lineLimit(1)
            .minimumScaleFactor(0.6)
            .frame(maxWidth: .infinity, minHeight: 54)
            .background(background, in: RoundedRectangle(cornerRadius: 8))
            .opacity(configuration.isPressed ? 0.6 : 1)
            .contentShape(Rectangle())
    }
}
