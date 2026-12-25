import SwiftUI
import WorkoutCore

struct SearchField: View {
    @Binding var text: String

    var body: some View {
        HStack(spacing: 10) {
            Image(systemName: "magnifyingglass").foregroundStyle(Color.muted)
            TextField("운동 검색", text: $text)
            if !text.isEmpty {
                Button { text = "" } label: { Image(systemName: "xmark.circle.fill").foregroundStyle(Color.muted) }
                    .buttonStyle(.plain).accessibilityLabel("검색어 지우기")
            }
        }
        .padding(.horizontal, 14)
        .frame(minHeight: 50)
        .background(Color.card, in: RoundedRectangle(cornerRadius: 12))
    }
}

/// 운동 목록의 한 줄: 그림, 이름, 마지막 기록, 그리고 오른쪽 표시
struct ExerciseRow<Trailing: View>: View {
    let name: String
    let detail: String?
    @ViewBuilder let trailing: Trailing

    static func detail(_ last: (date: Date, set: WorkoutSet)) -> String { "\(daysAgo(last.date)) · \(last.set.longText)" }

    var body: some View {
        HStack(spacing: 12) {
            FigureView(exercise: name, size: 56, isAnimated: true)
            VStack(alignment: .leading, spacing: 2) {
                Text(name).font(.callout.weight(.bold)).multilineTextAlignment(.leading)
                if let detail { Text(detail).font(.footnote).foregroundStyle(Color.muted).lineLimit(1).minimumScaleFactor(0.7) }
            }
            Spacer(minLength: 0)
            trailing
        }
        .padding(.vertical, 6)
        .contentShape(Rectangle())
    }
}

/// 루틴 메뉴의 운동 목록. 누르면 지난 기록이 열리고, 직접 만든 운동은 수정을 눌러 고친다.
struct ExerciseListView: View {
    private struct Named: Identifiable { let id: String }

    @EnvironmentObject private var store: WorkoutStore
    @Environment(\.barHeight) private var barHeight
    @Binding var showsExercises: Bool
    @State private var query = ""
    @State private var filter: BodyPart?
    @State private var isMaking = false
    @State private var editing: Named?
    @State private var opened: Named?

    var body: some View {
        let last = store.library.lastBests()
        let query = query.trimmingCharacters(in: .whitespaces)
        let shown = store.library.catalog.filter {
            (filter == nil || $0.part == filter) && (query.isEmpty || $0.name.localizedCaseInsensitiveContains(query))
        }
        let own = shown.filter { store.library.isCustom($0.name) }, others = shown.filter { !store.library.isCustom($0.name) }
        VStack(spacing: 0) {
            VStack(alignment: .leading, spacing: 14) {
                HStack {
                    Text("루틴").font(.title.weight(.black))
                    Spacer()
                    Button("+ 운동 만들기") {
                        hideKeyboard()
                        isMaking = true
                    }
                    .buttonStyle(FilledButton(height: 44)).frame(width: 128)
                }
                RoutineSegments(showsExercises: $showsExercises)
                SearchField(text: $query)
                Chips(values: [nil] + BodyPart.allCases.map(Optional.some), selection: $filter) { $0?.rawValue ?? "전체" }
            }
            .padding([.horizontal, .top], 20)
            .padding(.bottom, 8)
            ScrollView {
                VStack(alignment: .leading, spacing: 10) {
                    if !own.isEmpty || store.library.customExercises.isEmpty {
                        Text("내가 만든 운동").font(.headline)
                    }
                    if store.library.customExercises.isEmpty {
                        Text("아직 없습니다. 목록에 없는 운동은 ‘운동 만들기’로 추가하세요.").font(.footnote).foregroundStyle(Color.muted)
                    }
                    if !own.isEmpty { rows(own, last, isOwn: true) }
                    if !others.isEmpty {
                        Text("기본 운동").font(.headline).padding(.top, 8)
                        rows(others, last, isOwn: false)
                    }
                    if shown.isEmpty { Text("찾는 운동이 없습니다.").font(.subheadline).foregroundStyle(Color.muted) }
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding(.horizontal, 20)
                .padding(.top, 6)
                .padding(.bottom, barHeight + 20)
            }
            .modifier(StartsAtTop(filter: filter, query: query))
            .scrollDismissesKeyboard(.immediately)
        }
        .sheet(isPresented: $isMaking) { ExerciseMaker(name: query, button: "만들기") { _ in } }
        .sheet(item: $editing) { ExerciseEditor(name: $0.id) }
        .sheet(item: $opened) { ExerciseHistoryView(name: $0.id) }
    }

    /// 종목이 많아 보이는 줄만 그린다.
    private func rows(_ exercises: [CatalogExercise], _ last: [String: (date: Date, set: WorkoutSet)], isOwn: Bool) -> some View {
        LazyVStack(spacing: 0) { ForEach(exercises, id: \.name) { row($0, last[$0.name], isOwn: isOwn) } }
            .padding(.vertical, 4)
            .card(padding: 12)
    }

    private func row(_ exercise: CatalogExercise, _ last: (date: Date, set: WorkoutSet)?, isOwn: Bool) -> some View {
        let name = exercise.name
        let detail = "\(exercise.part.rawValue) · " + (last.map(ExerciseRow<EmptyView>.detail) ?? "아직 안 함")
        return HStack(spacing: 8) {
            Button {
                hideKeyboard()
                opened = Named(id: name)
            } label: {
                ExerciseRow(name: name, detail: detail) {
                    if !isOwn { Image(systemName: "chevron.right").font(.footnote.weight(.bold)).foregroundStyle(Color.muted) }
                }
            }
            .buttonStyle(.plain)
            .accessibilityLabel(name)
            .accessibilityValue(detail)
            if isOwn {
                Button {
                    hideKeyboard()
                    editing = Named(id: name)
                } label: { Label("수정", systemImage: "pencil").labelStyle(.titleAndIcon) }
                    .buttonStyle(FilledButton(background: .control, foreground: .ink, height: 44, font: .subheadline))
                    .frame(width: 76)
                    .accessibilityLabel("\(name) 수정")
            }
        }
    }
}

/// 이름으로 찾은 내 운동 고치기
struct ExerciseEditor: View {
    @EnvironmentObject private var store: WorkoutStore
    let name: String

    var body: some View {
        // 저장하면서 이름이 바뀌어도 닫힐 때까지 화면이 비지 않게 처음 값을 쓴다.
        ExerciseMaker(editing: store.library.customExercises.first { $0.name == name } ?? CatalogExercise(name: name, part: .other))
    }
}
