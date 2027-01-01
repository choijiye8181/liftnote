import SwiftUI
import WorkoutCore

/// 앱을 켜지 않고 한 지난 운동을 적는 화면에 넘길 내용
private struct PastWorkout: Identifiable {
    let id = UUID()
    let day: Date
    let workout: Workout
}

/// 앱을 켜면 나오는 화면. 오늘이 든 한 주가 보이고, 여기서 운동을 계획하거나 지난 기록을 본다.
/// 위의 달력 버튼을 누르면 한 주 대신 한 달이 펼쳐진다.
struct CalendarView: View {
    @EnvironmentObject private var store: WorkoutStore
    @State private var month = Date()
    @State private var day = Date()
    @State private var showsMonth = UserDefaults.standard.string(forKey: "demo") == "month"
    @State private var deleting: WorkoutLog?
    @State private var editing: WorkoutLog?
    @State private var isPicking = false
    @State private var isLoading = false
    /// 지난날에 한 운동을 고르는 중인지, 그리고 골라서 적고 있는 운동
    @State private var isPickingPast = false
    @State private var adding: PastWorkout?
    /// 다른 루틴으로 바꾸려는 계획
    @State private var changing: ScheduledWorkout?
    /// 고르는 화면이 완전히 닫힌 뒤에 적는 화면을 열려고 잠깐 둔다.
    @State private var picked: Workout?
    /// 마지막으로 앱을 본 날. 날이 바뀌면 오늘로 돌아온다.
    @State private var seen = Date()
    @Environment(\.scenePhase) private var phase
    @Environment(\.isStartingFree) private var isStartingFree
    private let calendar = Calendar.current
    private var hasWorkout: Bool { store.workout != nil && !isStartingFree }

    var body: some View {
        let stats = Stats(store.library)
        let logs = stats.logs(on: day)
        let scheduled = store.library.scheduled(on: day, now: Date())
        let shown = showsMonth ? month : day
        let monthLogs = stats.logs(inMonthOf: shown)
        Page(hasBar: true) {
            HStack(spacing: 8) {
                VStack(alignment: .leading, spacing: 2) {
                    Text(korean(shown, isThisYear(shown) ? "M월" : "yyyy년 M월")).font(.title.weight(.black))
                    if showsMonth {
                        Text("운동 \(monthLogs.count)회 · \(formatVolume(monthLogs.reduce(0) { $0 + $1.volume }))")
                            .font(.caption).foregroundStyle(Color.muted)
                    }
                }
                .lineLimit(1)
                .minimumScaleFactor(0.7)
                Spacer(minLength: 0)
                if showsMonth {
                    iconButton("chevron.left", "이전 달") { stepMonth(-1) }
                    iconButton("chevron.right", "다음 달") { stepMonth(1) }
                }
                iconButton("calendar", showsMonth ? "한 주만 보기" : "전체 캘린더", isOn: showsMonth) {
                    month = day
                    withAnimation(.easeOut(duration: 0.2)) { showsMonth.toggle() }
                }
            }
            if showsMonth { monthGrid(stats) } else { weekStrip(stats) }
            if !isToday || hasWorkout {
                HStack {
                    Text(korean(day, "M월 d일 EEEE")).font(.headline)
                    Spacer()
                    if !isToday {
                        Button("오늘로") { showToday() }
                            .font(.subheadline.weight(.bold)).foregroundStyle(Color.link)
                            .frame(minWidth: 44, minHeight: 44).buttonStyle(.plain)
                    }
                }
            }
            if let scheduled {
                // 지금 하는 운동의 계획은 보이지 않는다. 그 운동은 아래의 원으로 돌아간다.
                if !isWorking(on: scheduled.plan) { planCard(scheduled) }
            } else if hasWorkout {
                if isAhead {
                    Text("진행 중인 운동을 끝내면 이 날의 운동을 계획할 수 있어요.").font(.subheadline).foregroundStyle(Color.muted)
                }
            } else if isToday, logs.isEmpty, let advice = stats.recommendation(at: Date()) {
                adviceCard(advice.routine, advice.reason)
            } else if isToday || isAhead {
                Button("+ 운동 계획하기") { isPicking = true }.buttonStyle(FilledButton.primary)
                Button("루틴 불러오기") { isLoading = true }.buttonStyle(FilledButton.secondary)
            }
            if isToday, !hasWorkout { FreeStartButton { WorkoutMotion.shared.startFree() }.opacity(isStartingFree ? 0 : 1) }
            if logs.isEmpty, scheduled == nil, !isToday, !isAhead {
                Text("이 날은 운동 기록이 없습니다.").font(.subheadline).foregroundStyle(Color.muted)
            }
            ForEach(logs) { logCard($0) }
            if !isToday, !isAhead {
                Button("+ 지난 운동 추가") {
                    // 하지 않은 계획이 있으면 그 계획대로 채워 둔다.
                    if let scheduled {
                        adding = PastWorkout(day: day, workout: store.library.newWorkout(from: scheduled.plan))
                    } else {
                        isPickingPast = true
                    }
                }
                .buttonStyle(FilledButton.secondary)
            }
            if isToday {
                thisWeek
                rested(stats)
                if !hasWorkout, logs.isEmpty, let last = store.library.logs.filter({ $0.date < Date() }).max(by: { $0.date < $1.date }) { lastWorkout(last) }
            }
        }
        .sheet(isPresented: $isPicking) {
            ExercisePicker(showsRoutines: true) { names in
                animate { store.prepare(name: store.library.planName(for: names), exercises: names, for: isAhead ? day : nil) }
            }
        }
        .sheet(isPresented: $isLoading) {
            RoutinePicker { routine in
                animate { store.prepare(name: routine.name, exercises: routine.exercises, for: isAhead ? day : nil) }
            }
        }
        .sheet(item: $changing) { scheduled in
            RoutinePicker(title: "루틴 변경",
                          note: "\(korean(scheduled.plan.date, "M월 d일 EEEE"))에 할 운동만 바뀝니다."
                              + (scheduled.isRepeat ? " 매주 하는 루틴은 그대로예요." : "")) { routine in
                animate { store.updateLibrary { $0.changePlan(to: routine, on: scheduled.plan.date) } }
            }
        }
        .sheet(isPresented: $isPickingPast, onDismiss: {
            adding = picked.map { PastWorkout(day: day, workout: $0) }
            picked = nil
        }) {
            ExercisePicker(showsRoutines: true) { names in
                picked = store.library.newWorkout(name: store.library.planName(for: names), exercises: names)
            }
        }
        .sheet(item: $adding) { LogEditView(adding: $0.workout, on: $0.day) }
        .sheet(item: $editing) { LogEditView(log: $0, library: store.library) }
        #if DEBUG
        .onAppear {
            let demo = UserDefaults.standard.string(forKey: "demo")
            if demo == "edit" { editing = store.library.logs.last }
            if demo == "add" { day = calendar.date(byAdding: .day, value: -2, to: Date())! }
        }
        #endif
        .onChange(of: phase) { _, new in
            guard new == .active else { return }
            if !calendar.isDateInToday(seen) { showToday() }
            seen = Date()
        }
        .onChange(of: store.summary?.id) { showToday() }
        .alert("이 기록을 삭제할까요?", isPresented: Binding(get: { deleting != nil }, set: { if !$0 { deleting = nil } }),
               presenting: deleting) { log in
            Button("삭제", role: .destructive) { store.updateLibrary { $0.logs.removeAll { $0.id == log.id } } }
            Button("취소", role: .cancel) {}
        } message: { Text("\($0.name) 기록은 되돌릴 수 없습니다.") }
    }

    private var isToday: Bool { calendar.isDateInToday(day) }

    /// 고른 날이 아직 오지 않았는지
    private var isAhead: Bool { calendar.startOfDay(for: day) > calendar.startOfDay(for: Date()) }

    private func isThisYear(_ date: Date) -> Bool { calendar.isDate(date, equalTo: Date(), toGranularity: .year) }

    /// 지금 하는 운동이 이 계획인지. 루틴 메뉴에서 시작해 날짜가 없으면 이름으로 안다.
    private func isWorking(on plan: WorkoutPlan) -> Bool {
        guard hasWorkout, let workout = store.workout else { return false }
        if let planned = workout.plannedFor { return calendar.isDate(planned, inSameDayAs: plan.date) }
        return workout.isFree != true && workout.name == plan.name && calendar.isDateInToday(plan.date)
    }

    /// 그날 할 운동. 운동하는 중에는 시작하거나 고칠 수 없고 루틴만 바꿀 수 있다.
    private func planCard(_ scheduled: ScheduledWorkout) -> some View {
        let plan = scheduled.plan
        let when = isToday ? "오늘 · " : isAhead ? "" : "하지 않은 "
        let minutes = store.library.lastSeconds(of: plan.name)
        return VStack(alignment: .leading, spacing: 12) {
            HStack(alignment: .top) {
                VStack(alignment: .leading, spacing: 2) {
                    Text(when + (scheduled.isRepeat ? "매주 \(korean(plan.date, "EEEE"))" : isToday || isAhead ? "운동 계획" : "계획"))
                        .font(.subheadline.weight(.bold)).foregroundStyle(Color.link)
                    Text(plan.name).font(.title2.weight(.black))
                }
                Spacer(minLength: 0)
                Menu {
                    if !isAhead, !hasWorkout {
                        Button("시작 전에 고치기", systemImage: "pencil") { animate { store.open(plan) } }
                    }
                    if scheduled.isRepeat {
                        Button("이 날만 쉬기", systemImage: "moon.zzz") { store.updateLibrary { $0.skipRepeat(on: plan.date, now: Date()) } }
                    } else if store.library.repeating(on: plan.date, now: Date()) != nil {
                        Button("매주 하는 루틴으로 되돌리기", systemImage: "arrow.uturn.backward") { store.updateLibrary { $0.removePlan(on: plan.date) } }
                    } else {
                        Button("계획 삭제", systemImage: "trash", role: .destructive) { store.updateLibrary { $0.removePlan(on: plan.date) } }
                    }
                } label: {
                    Image(systemName: "ellipsis").font(.headline).foregroundStyle(Color.muted)
                        .frame(width: 44, height: 44, alignment: .topTrailing).contentShape(Rectangle())
                }
                .accessibilityLabel("계획 더 보기")
            }
            RoutineFigures(exercises: plan.exercises.map(\.name), size: 66)
            Text(["\(plan.exercises.count)종목", "\(plan.exercises.reduce(0) { $0 + $1.sets.count })세트",
                  minutes.map { "지난번 \(formatDuration($0))" }].compactMap { $0 }.joined(separator: " · "))
                .font(.footnote).foregroundStyle(Color.muted)
            if !isAhead, !hasWorkout {
                Button("운동 시작") { animate { store.start(plan) } }.buttonStyle(FilledButton(height: 54))
            }
            if isToday || isAhead {
                HStack(spacing: 10) {
                    if hasWorkout {
                        EmptyView()
                    } else if isAhead {
                        Button("계획 수정") { animate { store.open(plan) } }
                    } else {
                        Button("직접 고르기") { isPicking = true }
                    }
                    Button("루틴 변경") { changing = scheduled }
                }
                .buttonStyle(FilledButton.secondary)
            }
            if hasWorkout {
                Text("진행 중인 운동을 끝내면 \(isAhead ? "고칠" : "시작할") 수 있어요.").font(.caption).foregroundStyle(Color.muted)
            }
        }
        .card()
    }

    @ViewBuilder private func rested(_ stats: Stats) -> some View {
        let parts = stats.restedParts(at: Date()).prefix(3)
        if !parts.isEmpty {
            VStack(alignment: .leading, spacing: 10) {
                Text("오래 쉰 부위").font(.subheadline.weight(.bold))
                HStack(spacing: 8) {
                    ForEach(parts) { status in
                        VStack(alignment: .leading, spacing: 2) {
                            Text(status.part.rawValue).font(.caption)
                            Text("\(status.days ?? 0)일").font(.headline.weight(.black))
                        }
                        .foregroundStyle(status.isOverdue ? Color.warmText : Color.ink)
                        .padding(.horizontal, 12).padding(.vertical, 8)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .background(status.isOverdue ? Color.warm : Color.page, in: RoundedRectangle(cornerRadius: 12))
                        .accessibilityElement(children: .combine)
                    }
                }
            }
            .card()
        }
    }

    /// 계획이 없는 날에 권하는 루틴. 바로 시작하거나, 직접 고르거나, 다른 루틴을 고른다.
    private func adviceCard(_ routine: Routine, _ reason: String) -> some View {
        let workout = store.library.newWorkout(name: routine.name, exercises: routine.exercises)
        let minutes = store.library.lastSeconds(of: routine.name)
        return VStack(alignment: .leading, spacing: 12) {
            VStack(alignment: .leading, spacing: 2) {
                Text("오늘 추천 · \(reason)").font(.subheadline.weight(.bold)).foregroundStyle(Color.link)
                Text(routine.name).font(.title2.weight(.black))
            }
            RoutineFigures(exercises: routine.exercises, size: 66)
            Text(["\(routine.exercises.count)종목", "\(workout.exercises.reduce(0) { $0 + $1.sets.count })세트",
                  minutes.map { "지난번 \(formatDuration($0))" }].compactMap { $0 }.joined(separator: " · "))
                .font(.footnote).foregroundStyle(Color.muted)
            Button("운동 시작") { animate { store.start(routine) } }.buttonStyle(FilledButton(height: 54))
            HStack(spacing: 10) {
                Button("직접 고르기") { isPicking = true }
                Button("다른 루틴") { isLoading = true }
            }
            .buttonStyle(FilledButton.secondary)
        }
        .card(padding: 18)
    }

    private var thisWeek: some View {
        let weeks = Weeks()
        let index = weeks.index(of: Date())
        let now = weeks.totals(store.library.logs, in: index), before = weeks.totals(store.library.logs, in: index - 1)
        return VStack(alignment: .leading, spacing: 8) {
            Text("이번 주").font(.subheadline.weight(.bold))
            // 긴 시간과 세트가 붙어 보이지 않게 글자 길이만큼 자리를 나눈다.
            HStack(alignment: .top, spacing: 0) {
                weekTile("운동", "\(now.workouts)회", "\(before.workouts)회")
                Spacer(minLength: 14)
                weekTile("시간", formatDuration(now.seconds), formatDuration(before.seconds))
                Spacer(minLength: 14)
                weekTile("세트", "\(now.sets)세트", "\(before.sets)세트")
                Spacer(minLength: 0)
            }
        }
        .card()
    }

    private func weekTile(_ title: String, _ value: String, _ before: String) -> some View {
        VStack(alignment: .leading, spacing: 1) {
            Text(title).font(.caption).foregroundStyle(Color.muted)
            Text(value).font(.headline.weight(.black))
            Text("지난주 \(before)").font(.caption2).foregroundStyle(Color.muted)
        }
        .lineLimit(1).minimumScaleFactor(0.6)
        .accessibilityElement(children: .combine)
    }

    /// 그날 한 운동 하나
    private func logCard(_ log: WorkoutLog) -> some View {
        let volume = log.volume > 0 ? formatVolume(log.volume) : nil
        return VStack(alignment: .leading, spacing: 12) {
            HStack(alignment: .top) {
                VStack(alignment: .leading, spacing: 2) {
                    Text(log.name).font(.title3.weight(.black))
                    Text([formatDuration(log.seconds), "\(log.setCount)세트", volume].compactMap { $0 }.joined(separator: " · "))
                        .font(.footnote).foregroundStyle(Color.muted)
                }
                Spacer(minLength: 0)
                Menu {
                    Button("기록 삭제", systemImage: "trash", role: .destructive) { deleting = log }
                } label: {
                    Image(systemName: "ellipsis").font(.headline).foregroundStyle(Color.muted)
                        .frame(width: 44, height: 44, alignment: .topTrailing).contentShape(Rectangle())
                }
                .accessibilityLabel("기록 더 보기")
            }
            HStack(spacing: 10) {
                Button("기록 고치기") { editing = log }
                Button("다시 하기") { animate { store.prepare(repeating: log) } }
                    .disabled(hasWorkout)
                    .opacity(hasWorkout ? 0.4 : 1)
            }
            .buttonStyle(FilledButton.secondary)
            ForEach(Array(log.exercises.enumerated()), id: \.offset) { _, exercise in
                HStack(spacing: 12) {
                    FigureView(exercise: exercise.name, size: 40)
                    VStack(alignment: .leading, spacing: 1) {
                        Text(exercise.name).font(.subheadline.weight(.bold))
                        Text(exercise.sets.summary).font(.footnote.monospacedDigit()).foregroundStyle(Color.muted)
                    }
                    Spacer(minLength: 0)
                }
                .accessibilityElement(children: .combine)
            }
            if hasWorkout {
                Text("진행 중인 운동을 끝내거나 취소하면 다시 할 수 있습니다.").font(.caption).foregroundStyle(Color.muted)
            }
        }
        .card()
    }

    /// 가장 최근 운동. 누르면 그 날의 기록을 본다.
    private func lastWorkout(_ log: WorkoutLog) -> some View {
        Button { day = log.date } label: {
            HStack(spacing: 12) {
                if let first = log.exercises.first { FigureView(exercise: first.name, size: 44) }
                VStack(alignment: .leading, spacing: 2) {
                    Text("\(daysAgo(log.date)) · \(log.name)").font(.subheadline.weight(.bold)).lineLimit(1)
                    Text(formatDuration(log.seconds) + (log.volume > 0 ? " · \(formatVolume(log.volume))" : "")).font(.caption).foregroundStyle(Color.muted)
                }
                Spacer(minLength: 0)
                Image(systemName: "chevron.right").font(.footnote.weight(.bold)).foregroundStyle(Color.muted)
            }
            .card(padding: 12)
        }
        .buttonStyle(.plain)
    }

    private func showToday() {
        day = Date()
        month = Date()
    }

    private func animate(_ change: () -> Void) {
        withAnimation(.easeOut(duration: 0.25), change)
    }

    /// 한 달 달력의 하루. 한 운동은 옅은 바탕에, 할 운동은 그대로 부위를 적는다.
    private func dayCell(_ date: Date, logs: [WorkoutLog]) -> some View {
        let selected = calendar.isDate(date, inSameDayAs: day), today = calendar.isDateInToday(date)
        let plan = logs.isEmpty ? store.library.scheduled(on: date, now: Date())?.plan : nil
        let names = logs.isEmpty ? plan?.exercises.map(\.name) ?? [] : logs.flatMap(\.exercises).map(\.name)
        return Button { day = date } label: {
            VStack(spacing: 1) {
                Text("\(calendar.component(.day, from: date))").font(.subheadline.weight(.bold))
                    .foregroundStyle(selected ? .white : today ? Color.link : Color.ink)
                Text(store.library.shortName(for: names)).font(.caption2.weight(.bold))
                    .foregroundStyle(selected ? .white : logs.isEmpty ? Color.muted : Color.link)
                    .lineLimit(1).minimumScaleFactor(0.7)
                    .frame(height: 14)
            }
            .frame(maxWidth: .infinity, minHeight: 50)
            .background(selected ? Color.selected : logs.isEmpty ? Color.card : Color.soft, in: RoundedRectangle(cornerRadius: 12))
            .overlay { RoundedRectangle(cornerRadius: 12).strokeBorder(today && !selected ? Color.ink : .clear, lineWidth: 2) }
        }
        .buttonStyle(.plain)
        .accessibilityLabel(dayLabel(date, hasLog: !logs.isEmpty, hasPlan: plan != nil))
        .accessibilityAddTraits(selected ? .isSelected : [])
    }

    /// 한 주의 하루. 한 운동은 ✓와 부위, 할 운동은 부위를 아래에 적는다.
    private func dayColumn(_ date: Date, logs: [WorkoutLog]) -> some View {
        let selected = calendar.isDate(date, inSameDayAs: day)
        let plan = logs.isEmpty ? store.library.scheduled(on: date, now: Date())?.plan : nil
        let names = logs.isEmpty ? plan?.exercises.map(\.name) ?? [] : logs.flatMap(\.exercises).map(\.name)
        return Button { day = date } label: {
            VStack(spacing: 5) {
                Text(korean(date, "E")).font(.caption).opacity(0.8)
                Text("\(calendar.component(.day, from: date))").font(.title3.weight(.bold))
                    .foregroundStyle(selected ? .white : calendar.isDateInToday(date) ? Color.link : Color.ink)
                HStack(spacing: 1) {
                    if !logs.isEmpty { Image(systemName: "checkmark").font(.system(size: 9, weight: .black)) }
                    Text(store.library.shortName(for: names)).font(.caption2.weight(.bold))
                }
                .foregroundStyle(selected ? .white : logs.isEmpty ? Color.muted : Color.link)
                .lineLimit(1).minimumScaleFactor(0.7)
                .frame(height: 14)
            }
            .foregroundStyle(selected ? .white : Color.ink)
            .frame(maxWidth: .infinity)
            .padding(.vertical, 10)
            .background(selected ? Color.selected : .clear, in: RoundedRectangle(cornerRadius: 14))
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel(dayLabel(date, hasLog: !logs.isEmpty, hasPlan: plan != nil))
        .accessibilityAddTraits(selected ? .isSelected : [])
    }

    private func dayLabel(_ date: Date, hasLog: Bool, hasPlan: Bool) -> String {
        korean(date, "M월 d일") + (hasLog ? ", 운동함" : "") + (hasPlan ? ", 계획 있음" : "")
    }

    private func monthGrid(_ stats: Stats) -> some View {
        LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 5), count: 7), spacing: 5) {
            ForEach(["일", "월", "화", "수", "목", "금", "토"], id: \.self) {
                Text($0).font(.caption).foregroundStyle(Color.muted)
            }
            ForEach(Array(stats.monthGrid(of: month).enumerated()), id: \.offset) { _, date in
                if let date { dayCell(date, logs: stats.logs(on: date)) } else { Color.clear }
            }
        }
    }

    /// 좌우로 밀어 7일씩 넘기는 한 주. 넘기면 같은 요일이 골라진다.
    private func weekStrip(_ stats: Stats) -> some View {
        let weeks = Weeks()
        let current = weeks.index(of: day)
        let today = weeks.index(of: Date())
        // 20년 앞뒤까지. 그보다 먼 날을 골랐으면 거기까지 늘린다.
        let range = min(today - 1040, current)...max(today + 1040, current)
        return ScrollView(.horizontal, showsIndicators: false) {
            LazyHStack(spacing: 0) {
                ForEach(range, id: \.self) { index in
                    HStack(spacing: 2) {
                        ForEach(weeks.days(in: index), id: \.self) { dayColumn($0, logs: stats.logs(on: $0)) }
                    }
                    .containerRelativeFrame(.horizontal)
                }
            }
            .scrollTargetLayout()
        }
        .scrollTargetBehavior(.paging)
        .scrollPosition(id: Binding(get: { current }, set: { if let index = $0 { day = weeks.move(day, to: index) } }))
    }

    private func stepMonth(_ step: Int) {
        month = calendar.date(byAdding: .month, value: step, to: month) ?? month
    }

    private func iconButton(_ icon: String, _ label: String, isOn: Bool = false, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Image(systemName: icon).frame(width: 44, height: 44)
                .foregroundStyle(isOn ? Color.white : Color.ink)
                .background(isOn ? Color.selected : .clear, in: Circle())
                .contentShape(Circle())
                .glass(Circle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel(label)
    }
}
