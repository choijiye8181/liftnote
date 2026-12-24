import SwiftUI
import WorkoutCore

extension Measure {
    var name: String {
        switch self {
        case .weight: "무게·횟수"
        case .reps: "맨몸"
        case .hold: "버티기"
        case .cardio: "유산소"
        }
    }
}

/// 내 운동 만들기와 고치기. 저장 버튼은 아래에 떠 있고, 키보드가 뜨면 그 위로 올라온다.
struct ExerciseMaker: View {
    @EnvironmentObject private var store: WorkoutStore
    @Environment(\.dismiss) private var dismiss
    /// 고치는 종목. 새로 만들면 nil
    private let original: CatalogExercise?
    private let button: String
    private let onSave: (String) -> Void
    @State private var name: String
    @State private var part: BodyPart
    @State private var icon: String
    @State private var measure: Measure
    @State private var error: String?
    @State private var isDeleting = false
    @FocusState private var isTyping: Bool

    init(name: String, button: String = "만들고 선택하기", onSave: @escaping (String) -> Void) {
        self.init(CatalogExercise(name: name, part: .chest), original: nil, button: button, onSave: onSave)
    }

    init(editing exercise: CatalogExercise) {
        self.init(exercise, original: exercise, button: "저장") { _ in }
    }

    private init(_ exercise: CatalogExercise, original: CatalogExercise?, button: String, onSave: @escaping (String) -> Void) {
        self.button = button
        self.original = original
        self.onSave = onSave
        _name = State(initialValue: exercise.name)
        _part = State(initialValue: exercise.part)
        _icon = State(initialValue: exercise.icon ?? EquipmentIcon.standard)
        _measure = State(initialValue: exercise.measure ?? .weight)
    }

    var body: some View {
        Page {
            SheetTitle(original == nil ? "내 운동 만들기" : "내 운동 수정") { dismiss() }
            section("이름") {
                TextField("운동 이름 (예: 케이블 킥백)", text: $name)
                    .font(.headline)
                    .focused($isTyping)
                    .submitLabel(.done)
                    .padding(.horizontal, 14)
                    .frame(minHeight: 50)
                    .background(Color.card, in: RoundedRectangle(cornerRadius: 14))
                if let error { Text(error).font(.footnote).foregroundStyle(Color.dangerText) }
            }
            section("부위") {
                options(Array(BodyPart.allCases.prefix(4)), $part, \.rawValue)
                options(Array(BodyPart.allCases.dropFirst(4)), $part, \.rawValue)
            }
            section("적는 것") { options(Measure.allCases, $measure, \.name) }
            section("아이콘") { IconGrid(selection: $icon) }
            if original != nil {
                Text("이름을 바꾸면 지난 기록과 루틴에도 새 이름으로 보여요.").font(.footnote).foregroundStyle(Color.muted)
                Button("이 운동 삭제") { isDeleting = true }
                    .buttonStyle(FilledButton(background: .clear, foreground: .dangerText, height: 44))
            }
            // 아래에 뜬 버튼에 가려지지 않게 비워 둔다.
            Color.clear.frame(height: 80)
        }
        .floatingBar {
            Button(button, action: save).buttonStyle(FilledButton(height: 56))
                .padding(10)
                .glass(RoundedRectangle(cornerRadius: 28))
                .padding(.horizontal, 12)
        }
        .foregroundStyle(Color.ink)
        .presentationBackground(Color.page)
        .presentationDragIndicator(.visible)
        .scrollDismissesKeyboard(.interactively)
        .alert("이 운동을 삭제할까요?", isPresented: $isDeleting, presenting: original) { exercise in
            Button("삭제", role: .destructive) {
                dismiss()
                store.updateLibrary { $0.removeCustomExercise(exercise.name) }
            }
            Button("취소", role: .cancel) {}
        } message: { _ in Text("루틴과 계획에서도 빠집니다. 지난 기록은 남습니다.") }
        .task {
            guard original == nil else { return }
            // 화면이 다 올라온 뒤에 키보드를 연다. 늦게 올라오면 한 번에 안 열리므로 몇 번 더 해 본다.
            for _ in 0..<5 {
                try? await Task.sleep(for: .seconds(0.4))
                if isTyping || Task.isCancelled { return }
                isTyping = true
            }
        }
    }

    private func section(_ title: String, @ViewBuilder _ content: () -> some View) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            Text(title).font(.subheadline.weight(.bold)).foregroundStyle(Color.muted)
            content()
        }
    }

    /// 한 줄에 나란히 놓인 고르는 버튼
    private func options<Value: Hashable>(_ values: [Value], _ selection: Binding<Value>, _ title: @escaping (Value) -> String) -> some View {
        HStack(spacing: 8) {
            ForEach(values, id: \.self) { value in
                let isOn = selection.wrappedValue == value
                Button(title(value)) { selection.wrappedValue = value }
                    .buttonStyle(FilledButton(background: isOn ? .accentFill : .card, foreground: isOn ? .onAccent : .ink, height: 46))
                    .accessibilityAddTraits(isOn ? .isSelected : [])
            }
        }
    }

    private func save() {
        let name = name.trimmingCharacters(in: .whitespaces)
        if name.isEmpty {
            error = "운동 이름을 입력하세요."
        } else if name != original?.name, store.library.catalog.contains(where: { $0.name == name }) {
            error = original == nil ? "이미 있는 운동입니다. 목록에서 검색하세요." : "같은 이름의 운동이 이미 있습니다."
        } else {
            isTyping = false
            let exercise = CatalogExercise(name: name, part: part, icon: icon, measure: measure)
            if let original {
                store.updateLibrary { $0.updateCustomExercise(original.name, to: exercise) }
                store.edit { $0.updateCustomExercise(original.name, to: exercise) }
            } else {
                store.updateLibrary { $0.customExercises.append(exercise) }
            }
            onSave(name)
            dismiss()
        }
    }
}
