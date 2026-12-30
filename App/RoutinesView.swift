import SwiftUI
import WorkoutCore

/// 앞쪽 네 종목의 그림. 나머지 종목은 …으로 줄인다.
struct RoutineFigures: View {
    let exercises: [String]
    var size: CGFloat = 52

    var body: some View {
        HStack(spacing: 6) {
            ForEach(Array(exercises.prefix(4).enumerated()), id: \.offset) { _, exercise in
                FigureView(exercise: exercise, size: size, shrinks: true)
            }
            if exercises.count > 4 { Image(systemName: "ellipsis").font(.footnote.weight(.bold)).foregroundStyle(Color.muted) }
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(exercises.joined(separator: ", "))
    }
}

/// 루틴 이름과 종목 그림
struct RoutineLabel: View {
    let routine: Routine

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text(routine.name).font(.headline).multilineTextAlignment(.leading)
            RoutineFigures(exercises: routine.exercises)
        }
    }
}

/// 루틴 메뉴 위쪽의 내 루틴 | 운동 목록
struct RoutineSegments: View {
    @Binding var showsExercises: Bool

    var body: some View { Segments(values: [false, true], selection: $showsExercises) { $0 ? "운동 목록" : "내 루틴" } }
}

struct RoutinesView: View {
    @EnvironmentObject private var store: WorkoutStore
    @State private var deleting: Routine?
    @State private var showsExercises = UserDefaults.standard.string(forKey: "demo") == "exercises"
    /// 운동 목록을 연 횟수
    @State private var visits = 0
    @State private var editing = UserDefaults.standard.string(forKey: "demo") == "editor"
        ? Library().routines.first : nil

    var body: some View {
        Group {
            // 다시 열면 내려 둔 자리가 남아 맨 위의 내가 만든 운동으로 올라가지지 않으므로, 열 때마다 새 목록으로 만든다.
            if showsExercises { ExerciseListView(showsExercises: $showsExercises).id(visits) } else { routines }
        }
        .onChange(of: showsExercises) { _, shows in if shows { visits += 1 } }
    }

    private var routines: some View {
        Page(hasBar: true) {
            HStack {
                Text("루틴").font(.title.weight(.black))
                Spacer()
                Button { editing = Routine(name: "", exercises: []) } label: {
                    Image(systemName: "plus").font(.title3.weight(.bold)).foregroundStyle(Color.onAccent)
                        .frame(width: 44, height: 44)
                        .background(Color.accentFill, in: RoundedRectangle(cornerRadius: 14))
                }
                .buttonStyle(.plain)
                .accessibilityLabel("새 루틴 만들기")
            }
            RoutineSegments(showsExercises: $showsExercises)
            Text("요일을 누르면 매주 그날 계획으로 들어가요.").font(.footnote).foregroundStyle(Color.muted)
            if store.library.routines.isEmpty {
                Text("오른쪽 위 +를 눌러 루틴을 만들어 보세요.").font(.subheadline).foregroundStyle(Color.muted)
            }
            ForEach(store.library.routines, content: card)
        }
        .sheet(item: $editing) { RoutineEditor(routine: $0) }
        .alert("루틴을 삭제할까요?", isPresented: Binding(get: { deleting != nil }, set: { if !$0 { deleting = nil } }),
               presenting: deleting) { routine in
            Button("삭제", role: .destructive) { store.updateLibrary { $0.routines.removeAll { $0.id == routine.id } } }
            Button("취소", role: .cancel) {}
        } message: { Text($0.name) }
    }

    private func card(_ routine: Routine) -> some View {
        let last = store.library.logs.filter { $0.name == routine.name }.map(\.date).max()
        return VStack(alignment: .leading, spacing: 10) {
            HStack(alignment: .top) {
                VStack(alignment: .leading, spacing: 2) {
                    Text(routine.name).font(.headline)
                    Text("\(routine.exercises.count)종목 · " + (last.map(daysAgo) ?? "아직 안 함")).font(.caption).foregroundStyle(Color.muted)
                }
                Spacer(minLength: 0)
                Menu {
                    Button("수정", systemImage: "pencil") { editing = routine }
                    Button("삭제", systemImage: "trash", role: .destructive) { deleting = routine }
                } label: {
                    Image(systemName: "ellipsis").font(.headline).foregroundStyle(Color.muted)
                        .frame(width: 44, height: 44, alignment: .trailing).contentShape(Rectangle())
                }
                .accessibilityLabel("\(routine.name) 더 보기")
            }
            HStack(spacing: 6) {
                RoutineFigures(exercises: routine.exercises, size: 50).frame(maxWidth: .infinity, alignment: .leading)
                Button("시작") {
                    withAnimation(.easeOut(duration: 0.25)) { store.prepare(name: routine.name, exercises: routine.exercises) }
                }
                .buttonStyle(FilledButton(background: .soft, foreground: .accentText, height: 44))
                .frame(width: 58)
                .disabled(store.workout != nil)
                .opacity(store.workout == nil ? 1 : 0.4)
                .accessibilityLabel("\(routine.name) 시작")
            }
            HStack(spacing: 5) {
                // 캘린더와 같이 일요일부터
                ForEach(1...7, id: \.self) { weekday in
                    let name = ["일", "월", "화", "수", "목", "금", "토"][weekday - 1]
                    let isOn = routine.weekdays?.contains(weekday) == true
                    Button { store.updateLibrary { $0.toggleWeekday(weekday, for: routine.id) } } label: {
                        Text(name).font(.footnote.weight(.bold)).foregroundStyle(isOn ? Color.white : Color.muted)
                            .frame(maxWidth: .infinity, minHeight: 44)
                            .background(isOn ? Color.selected : Color.page, in: RoundedRectangle(cornerRadius: 11))
                    }
                    .buttonStyle(.plain)
                    .accessibilityLabel("\(routine.name) 매주 \(name)요일")
                    .accessibilityAddTraits(isOn ? .isSelected : [])
                }
            }
        }
        .card(padding: 14)
    }
}

/// 루틴 만들기와 고치기
struct RoutineEditor: View {
    @EnvironmentObject private var store: WorkoutStore
    @Environment(\.dismiss) private var dismiss
    @State var routine: Routine
    @State private var isPicking = false
    /// 왼쪽으로 밀어 삭제 버튼이 보이는 종목
    @State private var openRow: Int?

    private var isNew: Bool { !store.library.routines.contains { $0.id == routine.id } }
    private var name: String { routine.name.trimmingCharacters(in: .whitespaces) }
    private var canSave: Bool { !name.isEmpty && !routine.exercises.isEmpty }

    var body: some View {
        VStack(spacing: 0) {
          ScrollViewReader { proxy in
          Reorderable(names: routine.exercises, onMove: { move($0, to: $1, proxy) }) { handle in
            Page {
                SheetTitle(isNew ? "새 루틴 만들기" : "루틴 수정") { dismiss() }
                TextField("루틴 이름 (예: 가슴 · 삼두)", text: $routine.name)
                    .padding(.horizontal, 14)
                    .frame(minHeight: 48)
                    .background(Color.card, in: RoundedRectangle(cornerRadius: 14))
                if routine.exercises.count > 1 {
                    Text("오른쪽 =를 끌면 순서가 바뀌고, 왼쪽으로 밀면 삭제돼요.").font(.caption).foregroundStyle(Color.muted)
                }
                ForEach(Array(routine.exercises.enumerated()), id: \.element) { index, exercise in
                    SwipeToDelete(
                        isOpen: Binding(get: { openRow == index }, set: { openRow = $0 ? index : nil }),
                        label: "\(exercise) 빼기", onDelete: { remove(index) }
                    ) {
                        HStack(spacing: 10) {
                            Text("\(index + 1)").font(.footnote).foregroundStyle(Color.muted).frame(width: 20)
                            FigureView(exercise: exercise, size: 48, isAnimated: true)
                            Text(exercise).font(.callout.weight(.bold))
                            Spacer(minLength: 0)
                            Image(systemName: "equal").font(.title3.weight(.bold)).foregroundStyle(Color.muted)
                                .frame(width: 52, height: 52)
                                .modifier(handle(index).immediate)
                                .accessibilityLabel("\(exercise) 순서 바꾸기")
                                .accessibilityAction(named: "빼기") { remove(index) }
                        }
                        .padding(.leading, 10)
                        .padding(.vertical, 8)
                    }
                    .clipShape(RoundedRectangle(cornerRadius: 18))
                }
                Button("+ 운동 추가") {
                    hideKeyboard()
                    openRow = nil
                    isPicking = true
                }
                .buttonStyle(FilledButton.secondary)
            }
          }
          }
            Button("저장", action: save)
                .buttonStyle(FilledButton.primary)
                .disabled(!canSave).opacity(canSave ? 1 : 0.4)
                .padding(20)
        }
        .foregroundStyle(Color.ink)
        .presentationBackground(Color.page)
        .interactiveDismissDisabled()
        .sheet(isPresented: $isPicking) {
            ExercisePicker { names in
                // 루틴에는 같은 종목을 한 번만 넣는다.
                routine.exercises += names.filter { !routine.exercises.contains($0) }
            }
        }
    }

    private func move(_ index: Int, to target: Int, _ proxy: ScrollViewProxy) {
        guard routine.exercises.indices.contains(index) else { return }
        let name = routine.exercises[index]
        openRow = nil
        routine.exercises.moveItem(from: index, to: target)
        Task {
            // 목록이 새 순서로 자리를 잡은 뒤에, 옮긴 종목이 보이게 한다.
            try? await Task.sleep(for: .milliseconds(50))
            proxy.scrollTo(name, anchor: .center)
        }
    }

    private func remove(_ index: Int) {
        // 빠지는 중인 줄을 또 누르면 없는 자리일 수 있다.
        guard routine.exercises.indices.contains(index) else { return }
        withAnimation(.easeOut(duration: 0.2)) {
            openRow = nil
            _ = routine.exercises.remove(at: index)
        }
    }

    private func save() {
        var saved = routine
        saved.name = name
        store.save(saved)
        dismiss()
    }
}

/// 캘린더에서 저장한 루틴을 골라 오늘 계획으로 가져온다.
struct RoutinePicker: View {
    @EnvironmentObject private var store: WorkoutStore
    @Environment(\.dismiss) private var dismiss
    var title = "루틴 불러오기"
    var note: String?
    let onPick: (Routine) -> Void

    var body: some View {
        Page {
            SheetTitle(title) { dismiss() }
            if let note { Text(note).font(.subheadline).foregroundStyle(Color.muted) }
            if store.library.routines.isEmpty {
                Text("저장한 루틴이 없습니다. 루틴 메뉴에서 만들 수 있어요.").font(.subheadline).foregroundStyle(Color.muted)
            }
            ForEach(store.library.routines) { routine in
                Button {
                    onPick(routine)
                    dismiss()
                } label: { RoutineLabel(routine: routine).card() }
                    .buttonStyle(.plain)
            }
        }
        .foregroundStyle(Color.ink)
        .presentationBackground(Color.page)
        .presentationDragIndicator(.visible)
    }
}
