import SwiftUI
import WorkoutCore

struct RestTimerView: View {
    @EnvironmentObject private var store: WorkoutStore
    let workout: Workout
    @State private var isSetting = false

    var body: some View {
        let next = workout.next.map { (position: $0, exercise: workout.exercises[$0.exercise]) }
        VStack(spacing: 0) {
            VStack(spacing: 16) {
                ZStack(alignment: .trailing) {
                    Text("휴식 타이머").font(.title3.weight(.black)).frame(maxWidth: .infinity)
                    if next != nil {
                        Button { isSetting = true } label: {
                            Image(systemName: "gearshape").font(.title3).foregroundStyle(Color.muted)
                                .frame(width: 44, height: 44, alignment: .trailing)
                                .contentShape(Rectangle())
                        }
                        .buttonStyle(.plain)
                        .accessibilityLabel("휴식 시간 설정")
                    }
                }
                Text("수고했어요. 숨을 고르세요.").font(.subheadline).foregroundStyle(Color.muted)
                VStack(spacing: 0) {
                    RestCountdown(workout: workout)
                        .font(.system(size: 72, weight: .black))
                        .foregroundStyle(Color.accentText)
                        .multilineTextAlignment(.center)
                    if let start = workout.restStartedAt, let end = workout.restEndsAt {
                        Text(formatClock(Int(end.timeIntervalSince(start).rounded())))
                            .font(.title.weight(.bold).monospacedDigit()).foregroundStyle(Color.muted)
                            .accessibilityLabel("전체 휴식 시간 \(formatClock(Int(end.timeIntervalSince(start).rounded())))")
                    }
                }
                if let next {
                    VStack(alignment: .leading, spacing: 4) {
                        Text("다음 세트").font(.subheadline).foregroundStyle(Color.muted)
                        Text("\(store.library.part(of: next.exercise.name).rawValue) | \(next.exercise.name)").font(.headline)
                        Text(workout.detail(next.position)).font(.subheadline.weight(.bold))
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .padding(16)
                    .background(Color.ink.opacity(0.07), in: RoundedRectangle(cornerRadius: 12))
                }
                HStack(spacing: 14) {
                    Button("−10초") { store.adjustRest(by: -10) }
                    Button("+10초") { store.adjustRest(by: 10) }
                }
                .buttonStyle(FilledButton(background: .ink.opacity(0.13), foreground: .ink, height: 52))
            }
            .padding(20)
            Color.control.frame(height: 1)
            HStack(spacing: 0) {
                Button("건너뛰기") { store.skipRest() }
                    .buttonStyle(FilledButton(background: .clear, foreground: .dangerText, height: 60))
                Color.control.frame(width: 1, height: 60)
                Button("닫기") { store.isRestOpen = false }
                    .buttonStyle(FilledButton(background: .clear, foreground: .ink, height: 60))
            }
        }
        .popup(padding: 0)
        .sheet(isPresented: $isSetting) {
            if let next { RestSettingView(name: next.exercise.name).presentationDetents([.height(340)]) }
        }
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
                    Button("+ 내 운동 만들기") {
                        hideKeyboard()
                        isMaking = true
                    }
                    .font(.callout.weight(.bold)).foregroundStyle(Color.accentText)
                    .frame(minHeight: 44).buttonStyle(.plain)
                    if options.isEmpty {
                        Text("찾는 운동이 없습니다. ‘내 운동 만들기’로 추가하세요.")
                            .font(.subheadline).foregroundStyle(Color.muted).padding(.vertical, 12)
                    }
                    if showsRoutines, filter == nil, query.isEmpty, !store.library.routines.isEmpty {
                        Text("내 루틴").font(.headline).padding(.top, 8)
                        ForEach(store.library.routines) { routineRow($0) }
                        Text("전체 운동").font(.headline).padding(.top, 20)
                    }
                    ForEach(options, id: \.name) { optionRow($0) }
                    Text("그림은 AI로 만든 참고용입니다 (Open Exercise Illustrations, CC0). 정확한 자세는 전문가에게 확인하세요.")
                        .font(.caption).foregroundStyle(Color.muted).padding(.vertical, 14)
                }
                .padding(.horizontal, 20)
            }
            .scrollDismissesKeyboard(.immediately)
            Button(replacing != nil ? "운동 교체하기" : picked.isEmpty ? "운동을 선택하세요" : "운동 \(picked.count)개 추가하기") {
                hideKeyboard()
                onPick(picked)
                dismiss()
            }
            .buttonStyle(FilledButton(background: picked.isEmpty ? .control : .accentFill,
                                      foreground: picked.isEmpty ? .muted : .onAccent, height: 56))
            .disabled(picked.isEmpty)
            .padding(.horizontal, 20)
            .padding(.vertical, 12)
        }
        .foregroundStyle(Color.ink)
        .presentationBackground(Color.page)
        .presentationDragIndicator(.visible)
        .sheet(isPresented: $isMaking) { ExerciseMaker(name: query, onMake: pick) }
    }

    /// 방금 만든 운동이 고른 상태로 보이게 한다.
    private func pick(_ name: String) {
        if replacing != nil { picked = [] }
        picked.append(name)
        filter = nil
        query = name
    }

    private func routineRow(_ routine: Routine) -> some View {
        let isPicked = !routine.exercises.isEmpty && routine.exercises.allSatisfy(picked.contains)
        return Button {
            if isPicked {
                picked.removeAll(where: routine.exercises.contains)
            } else {
                for name in routine.exercises where !picked.contains(name) { picked.append(name) }
            }
        } label: {
            HStack(spacing: 14) {
                Image(systemName: isPicked ? "checkmark.circle.fill" : "circle")
                    .font(.title2).foregroundStyle(isPicked ? Color.accentText : Color.muted)
                RoutineLabel(routine: routine)
                Spacer(minLength: 0)
            }
            .padding(.vertical, 12)
            .contentShape(Rectangle())
            .overlay(alignment: .bottom) { Color.control.frame(height: 1) }
        }
        .buttonStyle(.plain)
        .accessibilityAddTraits(isPicked ? .isSelected : [])
    }

    private func optionRow(_ option: CatalogExercise) -> some View {
        let isPicked = picked.contains(option.name)
        return Button { toggle(option.name) } label: {
            HStack(spacing: 14) {
                Image(systemName: isPicked ? "checkmark.circle.fill" : "circle")
                    .font(.title2).foregroundStyle(isPicked ? Color.accentText : Color.muted)
                FigureView(exercise: option.name, isAnimated: true)
                Text(option.name).font(.callout.weight(.bold)).multilineTextAlignment(.leading)
                Spacer(minLength: 0)
            }
            .padding(.vertical, 8)
            .contentShape(Rectangle())
            .overlay(alignment: .bottom) { Color.control.frame(height: 1) }
        }
        .buttonStyle(.plain)
        .accessibilityAddTraits(isPicked ? .isSelected : [])
    }

    private func toggle(_ name: String) {
        if picked.contains(name) {
            picked.removeAll { $0 == name }
        } else {
            picked = replacing == nil ? picked + [name] : [name]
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
            store.updateLibrary { $0.customExercises.append(CatalogExercise(name: name, part: part, icon: icon)) }
            onMake(name)
            dismiss()
        }
    }
}
