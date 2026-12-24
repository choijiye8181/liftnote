import SwiftUI
import WorkoutCore

/// 휴식 팝업. 쉬는 동안 다음 세트를 바로 고칠 수 있고, 가운데보다 조금 위에 뜬다.
struct RestTimerView: View {
    @EnvironmentObject private var store: WorkoutStore
    let workout: Workout
    @State private var isSetting = false

    var body: some View {
        let next = workout.next.map { (position: $0, exercise: workout.exercises[$0.exercise]) }
        VStack(spacing: 0) {
            VStack(alignment: .leading, spacing: 14) {
                HStack {
                    Text("휴식 타이머").font(.headline.weight(.black))
                    Spacer()
                    if next != nil {
                        Button { isSetting = true } label: {
                            HStack(spacing: 5) {
                                if let total { Text(formatClock(total)).monospacedDigit() }
                                Image(systemName: "gearshape")
                            }
                            .font(.subheadline.weight(.bold)).foregroundStyle(Color.muted)
                            .frame(minWidth: 44, minHeight: 44, alignment: .trailing)
                            .contentShape(Rectangle())
                        }
                        .buttonStyle(.plain)
                        .accessibilityLabel("휴식 시간 설정")
                    }
                }
                HStack(spacing: 8) {
                    RestCountdown(workout: workout)
                        .font(.system(size: 62, weight: .black))
                        .foregroundStyle(Color.accentText)
                        .lineLimit(1).minimumScaleFactor(0.5)
                        .frame(maxWidth: .infinity, alignment: .leading)
                    Group {
                        Button("−10초") { store.adjustRest(by: -10) }
                        Button("+10초") { store.adjustRest(by: 10) }
                    }
                    .buttonStyle(FilledButton(background: .ink.opacity(0.13), foreground: .ink, height: 56))
                    .frame(width: 66)
                }
                if let start = workout.restStartedAt, let end = workout.restEndsAt, start < end {
                    ProgressView(timerInterval: start...end, countsDown: true, label: { EmptyView() }, currentValueLabel: { EmptyView() })
                        .tint(Color.accentText)
                        .id(end)
                        .accessibilityHidden(true)
                }
                if let next {
                    HStack(spacing: 12) {
                        FigureView(exercise: next.exercise.name, size: 46)
                        VStack(alignment: .leading, spacing: 1) {
                            Text("다음 세트").font(.footnote).foregroundStyle(Color.muted)
                            Text("\(next.exercise.name) \(next.position.set + 1) / \(next.exercise.sets.count)").font(.headline)
                                .lineLimit(1).minimumScaleFactor(0.7)
                        }
                        Spacer(minLength: 0)
                    }
                    .accessibilityElement(children: .combine)
                    // 좁은 화면에서는 위아래로 놓는다.
                    ViewThatFits(in: .horizontal) {
                        HStack(spacing: 8) { steppers(next.position, next.exercise.kinds) }
                        VStack(spacing: 8) { steppers(next.position, next.exercise.kinds) }
                    }
                }
            }
            .padding(18)
            Color.control.frame(height: 1)
            HStack(spacing: 0) {
                Button("휴식 종료") { store.skipRest() }
                    .buttonStyle(FilledButton(background: .clear, foreground: .dangerText, height: 58))
                    .accessibilityIdentifier("팝업 휴식 종료")
                Color.control.frame(width: 1, height: 58)
                Button("닫기") { store.isRestOpen = false }
                    .buttonStyle(FilledButton(background: .clear, foreground: .ink, height: 58))
            }
        }
        .popup(padding: 0, raised: 50)
        .sheet(isPresented: $isSetting) {
            if let next { RestSettingView(name: next.exercise.name).presentationDetents([.height(340)]) }
        }
    }

    private func steppers(_ position: Workout.Position, _ kinds: [SetField.Kind]) -> some View {
        ForEach(kinds, id: \.self) { SetStepper(workout: workout, target: SetField(position, $0)) }
    }

    private var total: Int? {
        guard let start = workout.restStartedAt, let end = workout.restEndsAt else { return nil }
        return Int(end.timeIntervalSince(start).rounded())
    }
}

struct ReminderView: View {
    @EnvironmentObject private var store: WorkoutStore
    let workout: Workout

    var body: some View {
        VStack(spacing: 12) {
            Text("운동 중이신가요?").font(.title3.weight(.black))
            Text("마지막 세트 후 \(formatDuration(workout.idle(at: Date()) ?? 0))이 지났습니다.")
                .font(.subheadline).foregroundStyle(Color.muted)
            Button("마지막 세트 시간으로 종료 (\(formatDuration(workout.elapsedAtLastActivity)))") {
                store.finish(useLastActivity: true)
            }
            .buttonStyle(FilledButton.primary)
            Button("지금 시간으로 종료 (\(formatDuration(workout.elapsed(at: Date()))))") { store.finish() }
                .buttonStyle(FilledButton.secondary)
            Button("계속 운동하기") { store.keepGoing() }
                .buttonStyle(FilledButton(background: .clear, foreground: .ink, height: 48))
        }
        .popup()
    }
}

struct RestSettingView: View {
    @EnvironmentObject private var store: WorkoutStore
    @Environment(\.dismiss) private var dismiss
    let name: String

    var body: some View {
        let seconds = store.library.rest(for: name)
        VStack(spacing: 18) {
            VStack(spacing: 2) {
                Text("휴식 시간 설정").font(.headline)
                Text(name).font(.subheadline).foregroundStyle(Color.muted)
            }
            HStack(spacing: 10) {
                Button("−10초") { store.setRest(seconds - 10, for: name) }.buttonStyle(FilledButton.secondary)
                Text(formatClock(seconds)).font(.largeTitle.weight(.black).monospacedDigit()).frame(minWidth: 110)
                Button("+10초") { store.setRest(seconds + 10, for: name) }.buttonStyle(FilledButton.secondary)
            }
            Chips(values: [30, 60, 90, 120, 180, 300],
                  selection: Binding(get: { seconds }, set: { store.setRest($0, for: name) }), title: formatClock)
            Button("완료") { dismiss() }.buttonStyle(FilledButton.primary)
        }
        .padding(20)
        .frame(maxHeight: .infinity)
        .foregroundStyle(Color.ink)
        .presentationBackground(Color.page)
    }
}

struct SummaryView: View {
    @EnvironmentObject private var store: WorkoutStore
    @Environment(\.dismiss) private var dismiss
    @Environment(\.webAuthenticationSession) private var webSession
    @StateObject private var drive = GoogleDrive()
    @AppStorage("lastBackup") private var lastBackup = ""
    @State private var isBusy = false
    @State private var larger: Library?
    @State private var message = ""
    let log: WorkoutLog

    var body: some View {
        VStack(spacing: 0) {
            Page {
                HStack(alignment: .top) {
                    VStack(alignment: .leading, spacing: 2) {
                        Text("오늘 운동 요약").font(.title.weight(.black))
                        Text(log.name).font(.subheadline).foregroundStyle(Color.muted)
                    }
                    Spacer()
                    Button { dismiss() } label: {
                        Image(systemName: "xmark").font(.title3).frame(width: 44, height: 44, alignment: .trailing)
                            .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                    .accessibilityLabel("요약 닫기")
                }
                VStack(spacing: 4) {
                    Text("총 운동 시간").font(.footnote)
                    Text(formatDuration(log.seconds)).font(.system(size: 40, weight: .black))
                }
                .foregroundStyle(Color.onAccent)
                .frame(maxWidth: .infinity)
                .padding(20)
                .background(Color.accentFill, in: RoundedRectangle(cornerRadius: 18))
                HStack(spacing: 10) {
                    tile("종목", "\(log.exercises.count)종목")
                    tile("완료", "\(log.setCount)세트")
                    tile("총 볼륨", formatVolume(log.volume))
                }
                records
                ForEach(Array(log.exercises.enumerated()), id: \.offset) { _, exercise in
                    VStack(alignment: .leading, spacing: 4) {
                        Text(exercise.name).font(.headline)
                        Text(exercise.sets.summary).font(.subheadline).foregroundStyle(Color.muted)
                    }
                    .card(padding: 14)
                }
            }
            VStack(spacing: 10) {
                if isBusy { ProgressView("구글 드라이브에 백업 중").font(.footnote) }
                if !message.isEmpty {
                    Text(message).font(.footnote.weight(.bold)).foregroundStyle(Color.dangerText)
                        .multilineTextAlignment(.center)
                }
                HStack(spacing: 10) {
                    Button("프로그램 끝내기") { Task { await store.quit() } }
                        .buttonStyle(FilledButton(background: .control, foreground: .ink, height: 56))
                    Button("백업 후 끝내기") { backUpAndQuit(overwrite: false) }
                        .buttonStyle(FilledButton(height: 56))
                }
                .disabled(isBusy).opacity(isBusy ? 0.5 : 1)
            }
            .padding(20)
        }
        .foregroundStyle(Color.ink)
        .background(Color.page.ignoresSafeArea())
        .overwriteAlert($larger, localCount: store.library.logs.count) { backUpAndQuit(overwrite: true) }
    }

    /// 백업이 끝난 것을 확인한 뒤에만 앱을 끝낸다. 실패하면 이유를 보이고 그대로 있는다.
    private func backUpAndQuit(overwrite: Bool) {
        isBusy = true
        message = ""
        Task {
            defer { isBusy = false }
            do {
                larger = try await drive.backUp(store.library, overwrite: overwrite, using: webSession)
                guard larger == nil else { return }
                lastBackup = backupTime()
                await store.quit()
            } catch {
                message = "백업하지 못해 끝내지 않았습니다. " + GoogleDrive.message(for: error)
            }
        }
    }

    @ViewBuilder private var records: some View {
        let records = store.library.records(in: log).filter { $0.kind == .weight }
        if !records.isEmpty {
            VStack(alignment: .leading, spacing: 6) {
                Label("최고 기록을 세웠어요", systemImage: "trophy.fill")
                    .font(.headline).foregroundStyle(Color.accentText)
                RecordRows(records: records)
            }
            .card(padding: 14)
        }
    }

    private func tile(_ title: String, _ value: String) -> some View {
        VStack(spacing: 2) {
            Text(title).font(.caption).foregroundStyle(Color.muted)
            Text(value).font(.headline).lineLimit(1).minimumScaleFactor(0.6)
        }
        .frame(maxWidth: .infinity)
        .padding(12)
        .background(Color.card, in: RoundedRectangle(cornerRadius: 14))
    }
}

/// 운동 고르기와 내 운동 만들기. `replacing`이 있으면 하나만 골라 그 종목과 바꾼다.
struct ExercisePicker: View {
    @EnvironmentObject private var store: WorkoutStore
    @Environment(\.dismiss) private var dismiss
    var replacing: String?
    /// 저장한 루틴도 함께 보이고, 고르면 그 종목들이 한꺼번에 선택된다.
    var showsRoutines = false
    let onPick: ([String]) -> Void
    /// 고른 순서대로 추가한다.
    @State private var picked: [String] = []
    @State private var query = ""
    @State private var filter: BodyPart?
    @State private var isMaking = UserDefaults.standard.string(forKey: "demo") == "maker"

    private var options: [CatalogExercise] {
        let query = query.trimmingCharacters(in: .whitespaces)
        return store.library.catalog.filter {
            $0.name != replacing && (filter == nil || $0.part == filter)
                && (query.isEmpty || $0.name.localizedCaseInsensitiveContains(query))
        }
    }

    var body: some View {
        let last = store.library.lastBests()
        VStack(spacing: 0) {
            VStack(spacing: 14) {
                ZStack(alignment: .trailing) {
                    Text(replacing.map { "\(store.library.part(of: $0).rawValue) | \($0)" } ?? "운동 선택")
                        .font(.title3.weight(.black)).lineLimit(1).minimumScaleFactor(0.7)
                        .padding(.horizontal, 48)
                        .frame(maxWidth: .infinity)
                    Button { dismiss() } label: {
                        Image(systemName: "xmark").font(.title3).frame(width: 44, height: 44, alignment: .trailing)
                            .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                    .accessibilityLabel("닫기")
                }
                HStack(spacing: 10) {
                    Image(systemName: "magnifyingglass").foregroundStyle(Color.muted)
                    TextField("운동 검색", text: $query)
                    if !query.isEmpty {
                        Button { query = "" } label: { Image(systemName: "xmark.circle.fill").foregroundStyle(Color.muted) }
                            .buttonStyle(.plain).accessibilityLabel("검색어 지우기")
                    }
                }
                .padding(.horizontal, 14)
                .frame(minHeight: 50)
                .background(Color.card, in: RoundedRectangle(cornerRadius: 12))
                Chips(values: [nil] + BodyPart.allCases.map(Optional.some), selection: $filter) { $0?.rawValue ?? "전체" }
            }
            .padding([.horizontal, .top], 20)
            .padding(.bottom, 8)
            ScrollView {
                LazyVStack(alignment: .leading, spacing: 0) {
                    if isBrowsing, showsRoutines, !store.library.routines.isEmpty {
                        Text("내 루틴").font(.headline).padding(.vertical, 8)
                        ScrollView(.horizontal, showsIndicators: false) {
                            HStack(alignment: .top, spacing: 10) { ForEach(store.library.routines) { routineCard($0) } }
                                .padding(.horizontal, 20)
                        }
                        .padding(.horizontal, -20)
                        .padding(.bottom, 12)
                    }
                    let frequent = isBrowsing ? store.library.frequentExercises(at: Date()).filter { $0 != replacing } : []
                    HStack {
                        Text(!frequent.isEmpty ? "자주 하는 운동" : "운동").font(.headline)
                        Spacer()
                        Button("+ 내 운동 만들기") {
                            hideKeyboard()
                            isMaking = true
                        }
                        .font(.callout.weight(.bold)).foregroundStyle(Color.accentText)
                        .frame(minHeight: 44).buttonStyle(.plain)
                    }
                    if !frequent.isEmpty {
                        ForEach(frequent, id: \.self) { optionRow($0, last[$0]) }
                        Text("전체 운동").font(.headline).padding(.top, 20).padding(.bottom, 4)
                    }
                    if options.isEmpty {
                        Text("찾는 운동이 없습니다. ‘내 운동 만들기’로 추가하세요.")
                            .font(.subheadline).foregroundStyle(Color.muted).padding(.vertical, 12)
                    }
                    ForEach(options, id: \.name) { optionRow($0.name, last[$0.name]) }
                    Text("그림은 AI로 만든 참고용입니다 (Open Exercise Illustrations, CC0). 정확한 자세는 전문가에게 확인하세요.")
                        .font(.caption).foregroundStyle(Color.muted).padding(.vertical, 14)
                }
                .padding(.horizontal, 20)
                .padding(.bottom, picked.isEmpty ? 0 : 90)
            }
            .scrollDismissesKeyboard(.immediately)
        }
        .floatingBar { if !picked.isEmpty { pickedBar } }
        .foregroundStyle(Color.ink)
        .presentationBackground(Color.page)
        .presentationDragIndicator(.visible)
        .sheet(isPresented: $isMaking) { ExerciseMaker(name: query, onMake: pick) }
    }

    /// 찾거나 부위를 고르지 않고 훑어보는 중인지
    private var isBrowsing: Bool { filter == nil && query.isEmpty }

    /// 고른 운동과 추가 버튼
    private var pickedBar: some View {
        HStack(spacing: 8) {
            ViewThatFits(in: .horizontal) { pickedFigures(4); pickedFigures(3); pickedFigures(2) }
            Spacer(minLength: 0)
            Button(replacing != nil ? "교체" : "\(picked.count)개 추가") {
                hideKeyboard()
                onPick(picked)
                dismiss()
            }
            .buttonStyle(FilledButton(height: 56))
            .frame(width: 112)
            .accessibilityLabel(replacing != nil ? "운동 교체하기" : "운동 \(picked.count)개 추가하기")
        }
        .padding(.leading, 16)
        .padding(.trailing, 12)
        .padding(.vertical, 10)
        .glass(RoundedRectangle(cornerRadius: 28))
        .padding(.horizontal, 12)
    }

    private func pickedFigures(_ limit: Int) -> some View {
        HStack(spacing: 8) {
            ForEach(picked.prefix(limit), id: \.self) { FigureView(exercise: $0, size: 40) }
            if picked.count > limit { Text("+\(picked.count - limit)").font(.subheadline.weight(.bold)).foregroundStyle(Color.muted) }
        }
    }

    /// 방금 만든 운동이 고른 상태로 보이게 한다.
    private func pick(_ name: String) {
        if replacing != nil { picked = [] }
        picked.append(name)
        filter = nil
        query = name
    }

    private func routineCard(_ routine: Routine) -> some View {
        let isPicked = !routine.exercises.isEmpty && routine.exercises.allSatisfy(picked.contains)
        return Button {
            if isPicked {
                picked.removeAll(where: routine.exercises.contains)
            } else {
                for name in routine.exercises where !picked.contains(name) { picked.append(name) }
            }
        } label: {
            VStack(alignment: .leading, spacing: 8) {
                HStack(spacing: 5) {
                    ForEach(Array(routine.exercises.prefix(3).enumerated()), id: \.offset) { _, name in FigureView(exercise: name, size: 38) }
                }
                VStack(alignment: .leading, spacing: 1) {
                    Text(routine.name).font(.subheadline.weight(.bold)).lineLimit(1)
                    Text("\(routine.exercises.count)종목").font(.caption).foregroundStyle(Color.muted)
                }
            }
            .padding(12)
            .frame(width: 148, alignment: .leading)
            .background(isPicked ? Color.soft : Color.card, in: RoundedRectangle(cornerRadius: 16))
            .overlay { RoundedRectangle(cornerRadius: 16).strokeBorder(isPicked ? Color.accentText : .clear, lineWidth: 2) }
        }
        .buttonStyle(.plain)
        .accessibilityLabel("\(routine.name), \(routine.exercises.count)종목")
        .accessibilityAddTraits(isPicked ? .isSelected : [])
    }

    /// 운동 하나. 오른쪽에 고른 순서가, 이름 아래에 마지막으로 한 날과 그때 가장 잘한 세트가 보인다.
    private func optionRow(_ name: String, _ last: (date: Date, set: WorkoutSet)?) -> some View {
        let order = picked.firstIndex(of: name)
        let detail = last.map { "\(daysAgo($0.date)) · \($0.set.longText)" }
        return Button { toggle(name) } label: {
            HStack(spacing: 12) {
                FigureView(exercise: name, size: 56, isAnimated: true)
                VStack(alignment: .leading, spacing: 2) {
                    Text(name).font(.callout.weight(.bold)).multilineTextAlignment(.leading)
                    if let detail { Text(detail).font(.footnote).foregroundStyle(Color.muted) }
                }
                Spacer(minLength: 0)
                Text(order.map { "\($0 + 1)" } ?? "")
                    .font(.subheadline.weight(.black)).foregroundStyle(Color.onAccent)
                    .frame(width: 30, height: 30)
                    .background(order == nil ? Color.clear : Color.accentFill, in: Circle())
                    .overlay { Circle().strokeBorder(order == nil ? Color.muted : .clear, lineWidth: 2) }
            }
            .padding(.vertical, 6)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel(name)
        .accessibilityValue(detail ?? "")
        .accessibilityAddTraits(order != nil ? .isSelected : [])
    }

    private func toggle(_ name: String) {
        if picked.contains(name) {
            picked.removeAll { $0 == name }
        } else {
            picked = replacing == nil ? picked + [name] : [name]
        }
    }
}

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

/// 내 운동 만들기. 키보드가 올라와도 입력칸과 버튼이 가려지지 않도록 따로 띄우고 위쪽에 모아 둔다.
struct ExerciseMaker: View {
    @EnvironmentObject private var store: WorkoutStore
    @Environment(\.dismiss) private var dismiss
    @State var name: String
    let onMake: (String) -> Void
    @State private var part = BodyPart.chest
    @State private var icon = EquipmentIcon.standard
    @State private var measure = Measure.weight
    @State private var error: String?
    @FocusState private var isTyping: Bool

    var body: some View {
        Page {
            SheetTitle("내 운동 만들기") { dismiss() }
            TextField("운동 이름 (예: 케이블 킥백)", text: $name)
                .focused($isTyping)
                .submitLabel(.done)
                .padding(.horizontal, 14)
                .frame(minHeight: 50)
                .background(Color.card, in: RoundedRectangle(cornerRadius: 12))
            Chips(values: BodyPart.allCases, selection: $part, title: \.rawValue)
            VStack(alignment: .leading, spacing: 6) {
                Text("적는 것").font(.footnote).foregroundStyle(Color.muted)
                Chips(values: Measure.allCases, selection: $measure, title: \.name)
            }
            if let error { Text(error).font(.footnote).foregroundStyle(Color.dangerText) }
            Button("만들고 선택하기", action: create).buttonStyle(FilledButton.primary)
            Text("아이콘").font(.headline).padding(.top, 6)
            IconGrid(selection: $icon)
        }
        .foregroundStyle(Color.ink)
        .presentationBackground(Color.page)
        .presentationDragIndicator(.visible)
        .scrollDismissesKeyboard(.interactively)
        .task {
            // 화면이 다 올라온 뒤에 키보드를 연다.
            try? await Task.sleep(for: .seconds(0.4))
            isTyping = true
        }
    }

    private func create() {
        let name = name.trimmingCharacters(in: .whitespaces)
        if name.isEmpty {
            error = "운동 이름을 입력하세요."
        } else if store.library.catalog.contains(where: { $0.name == name }) {
            error = "이미 있는 운동입니다. 목록에서 검색하세요."
        } else {
            isTyping = false
            store.updateLibrary { $0.customExercises.append(CatalogExercise(name: name, part: part, icon: icon, measure: measure)) }
            onMake(name)
            dismiss()
        }
    }
}
