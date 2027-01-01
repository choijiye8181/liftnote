import ActivityKit
import Foundation
import UIKit
import UserNotifications
import WorkoutCore

/// 지금 보고 있는 메뉴. 메뉴를 옮길 때마다 모든 화면이 기록을 다시 계산하지 않도록 따로 둔다.
@MainActor
final class MenuSelection: ObservableObject {
    @Published var tab = WorkoutStore.Tab.calendar
}

/// 앱 화면과 잠금화면 버튼이 함께 쓰는 유일한 상태. 바뀔 때마다 저장하고 잠금화면·소리·알림에 반영한다.
@MainActor
final class WorkoutStore: ObservableObject {
    enum Tab: String, CaseIterable {
        case calendar = "캘린더", routines = "루틴", stats = "분석", settings = "설정"

        var icon: String {
            switch self {
            case .calendar: "calendar"
            case .routines: "list.bullet"
            case .stats: "chart.bar"
            case .settings: "slider.horizontal.3"
            }
        }
    }

    static let shared = WorkoutStore()
    /// 이만큼 아무것도 하지 않으면 다음에 앱을 열 때 자동으로 종료한다.
    private static let autoEndAfter: TimeInterval = 3 * 3600

    @Published private(set) var workout: Workout?
    @Published private(set) var library = Library()
    let menu = MenuSelection()
    var tab: Tab {
        get { menu.tab }
        set { if menu.tab != newValue { menu.tab = newValue } }
    }
    /// 운동 화면을 메뉴 위에 전체로 보일지. 운동은 두고 캘린더로 나가 있으면 false
    @Published private(set) var showsWorkout = true
    @Published var isRestOpen = false
    @Published var isReminding = false
    @Published var summary: WorkoutLog?
    /// 방금 종료한 운동. 요약 화면에서 이어서 할 수 있다.
    private var finished: (workout: Workout, log: UUID, plan: WorkoutPlan?)?
    /// 저장·잠금화면·소리에서 생긴 문제. 화면에 알린다.
    @Published var problem: String?

    private let beeps = BeepPlayer()
    private var scheduledRestEnd: Date?
    private var restEndedAt = Date.distantPast
    private var remindedFor: Date?
    private let workoutKey = "workout"
    private let libraryURL = URL.applicationSupportDirectory.appending(path: "library.json")
    private var savesToDisk = true
    /// 기록이 몇 년 쌓이면 저장에 0.1초쯤 걸리므로 화면이 멈추지 않게 따로 저장한다. 바뀐 순서대로 하나씩 한다.
    private let saving = DispatchQueue(label: "library", qos: .userInitiated)

    private init() {
        #if DEBUG
        if let demo = UserDefaults.standard.string(forKey: "demo") {
            loadDemo(demo.hasPrefix("dock") ? "rest" : demo.hasPrefix("sink") ? "main" : demo)
            return
        }
        #endif
        loadLibrary()
        if let data = UserDefaults.standard.data(forKey: workoutKey) {
            workout = try? JSONDecoder().decode(Workout.self, from: data)
        }
    }

    // MARK: 운동 진행

    /// 운동을 준비한다. 날짜를 주면 그날의 계획으로 짠다.
    func prepare(name: String, exercises: [String], for day: Date? = nil) {
        if workout == nil {
            workout = library.newWorkout(name: name, exercises: exercises)
            workout?.plannedFor = day
        }
        tab = .calendar
        showsWorkout = true
        changed()
    }

    /// 미리 짜 둔 계획을 연다.
    func open(_ plan: WorkoutPlan) {
        if workout == nil { workout = library.newWorkout(from: plan) }
        tab = .calendar
        showsWorkout = true
        changed()
    }

    /// 계획을 열고 바로 시작한다.
    func start(_ plan: WorkoutPlan) {
        open(plan)
        start()
    }

    /// 짜고 있던 계획을 정한 날짜에 저장하고 캘린더로 돌아간다.
    func savePlan() {
        guard let workout, let day = workout.plannedFor, !workout.exercises.isEmpty else { return }
        updateLibrary { $0.setPlan(workout, on: day) }
        discard()
    }

    /// 지난 기록 그대로 운동을 준비한다.
    func prepare(repeating log: WorkoutLog) {
        if workout == nil { workout = library.newWorkout(repeating: log) }
        tab = .calendar
        showsWorkout = true
        changed()
    }

    /// 캘린더로 돌아간다. 시작했으면 운동은 그대로 둔다.
    /// 시작 전이면 묻지 않고 계획을 없앤다. 이미 저장해 둔 계획이면 고친 내용을 저장한다.
    func goBack() {
        if workout?.isStarted == true {
            showsWorkout = false
        } else {
            if let workout, let day = workout.plannedFor, library.plan(on: day) != nil {
                // 종목을 모두 뺐으면 계획도 없앤다.
                updateLibrary { workout.exercises.isEmpty ? $0.removePlan(on: day) : $0.setPlan(workout, on: day) }
            }
            discard()
        }
    }

    func returnToWorkout(movesMenu: Bool = true) {
        if movesMenu { tab = .calendar }
        showsWorkout = true
    }

    func start() {
        edit { $0.run(at: Date()) }
        Task { await askForNotifications() }
    }

    /// 루틴을 준비하고 바로 시작한다.
    func start(_ routine: Routine) {
        prepare(name: routine.name, exercises: routine.exercises)
        start()
    }

    /// 운동을 고르지 않고 바로 시작한다.
    func startFree() {
        if workout == nil { workout = .free() }
        returnToWorkout()
        start()
    }

    func toggleClock() {
        edit { w in w.isRunning ? w.pause(at: Date()) : w.run(at: Date()) }
    }

    func edit(_ change: (inout Workout) -> Void) {
        guard var w = workout else { return }
        change(&w)
        workout = w
        changed()
    }

    /// 앱 화면에서 세트의 완료 표시를 누른다.
    func toggle(_ position: Workout.Position) {
        guard let w = workout, w.contains(position) else { return }
        if w.exercises[position.exercise].sets[position.set].done {
            edit { $0.undo(position) }
        } else {
            let isFirst = !w.isStarted
            edit { $0.complete(position, at: Date()) }
            if isFirst { Task { await askForNotifications() } }
            isRestOpen = workout?.restEndsAt != nil
        }
    }

    /// 아래 바의 큰 버튼. 다음 세트를 완료하고, 버티기면 먼저 시간을 재기 시작한다.
    func advance() {
        // 휴식이 끝나며 버튼이 완료로 바뀌는 순간에 누른 것은 휴식 종료를 누르려던 것으로 본다.
        guard var w = workout, Date().timeIntervalSince(restEndedAt) > 0.8 else { return }
        if w.canStartHold {
            isRestOpen = false
            edit { $0.startHold(at: Date()) }
            return
        }
        // 시작 버튼이 두 번 눌려 바로 끝나는 일을 막는다.
        if let start = w.holdStartedAt, Date().timeIntervalSince(start) < 2 { return }
        guard w.completeNext(at: Date()) else { return }
        workout = w
        changed()
        isRestOpen = workout?.restEndsAt != nil
    }

    /// 휴식을 직접 시작하면 셀 시간. 할 세트가 없으면 자유 운동에 정해 둔 시간
    func restSeconds(in workout: Workout) -> Int {
        workout.next.map { workout.exercises[$0.exercise].restSeconds } ?? library.rest(for: Workout.freeName)
    }

    /// 휴식을 직접 시작한다. 완료한 세트나 추가한 운동이 없어도 된다.
    func startRest() {
        edit { w in w.startRest(seconds: restSeconds(in: w), for: w.next.map { w.exercises[$0.exercise].id }, at: Date()) }
        isRestOpen = true
    }

    func adjustRest(by seconds: Int) { edit { $0.adjustRest(by: seconds, at: Date()) } }
    func skipRest() {
        restEndedAt = Date()
        edit { $0.skipRest() }
    }

    func setRest(_ seconds: Int, for name: String) {
        let seconds = min(600, max(10, seconds))
        updateLibrary { $0.restSeconds[name] = seconds }
        edit { w in
            for i in w.exercises.indices where w.exercises[i].name == name { w.exercises[i].restSeconds = seconds }
        }
    }

    func addExercises(_ names: [String]) {
        let isFree = workout?.isFree == true
        let new = names.map { library.newExercise($0, inFree: isFree) }
        edit { $0.exercises += new }
    }

    func replaceExercise(_ id: UUID, with name: String) {
        let new = library.newExercise(name, inFree: workout?.isFree == true)
        edit { $0.replaceExercise(id, with: new) }
    }

    /// 직접 고른 종목을 이어서 한다. 아래 바와 잠금화면도 그 종목을 가리킨다.
    func aim(at id: UUID) {
        guard var w = workout, w.aim(at: id) else { return }
        workout = w
        changed()
    }

    // 펼치고 접는 것은 소리나 잠금화면과 상관없어 다음에 저장할 때 함께 남긴다.
    func setOpen(_ id: UUID, _ isOpen: Bool) { workout?.setOpen(id, isOpen) }
    func openAdded(_ id: UUID) { workout?.openAdded(id) }
    /// 잠금화면에서 완료한 종목을 보여 주었다.
    func showedCompleted() { workout?.completedOutside = nil }

    /// 운동 종료를 누른다. 오래 쉬었으면 먼저 언제까지로 저장할지 묻는다.
    func requestFinish() {
        if let idle = workout?.idle(at: Date()), idle >= reminderDelay {
            isReminding = true
        } else {
            finish()
        }
    }

    func finish(useLastActivity: Bool = false) {
        if let workout, var log = workout.log(at: Date(), useLastActivity: useLastActivity) {
            log.name = library.recordName(for: workout)
            let planned = workout.plannedFor
            finished = (workout.stopped(at: Date(), useLastActivity: useLastActivity), log.id, planned.flatMap { library.plan(on: $0) })
            updateLibrary {
                $0.logs.append(log)
                if let planned { $0.removePlan(on: planned) }
            }
            // 하던 운동을 지우기 전에 기록부터 확실히 남긴다.
            waitForSave()
            summary = log
            tab = .calendar
        }
        discard()
    }

    func canReopen(_ log: WorkoutLog) -> Bool { workout == nil && finished?.log == log.id }

    /// 잘못 누른 종료를 되돌린다. 저장한 기록을 빼고 그 운동을 그대로 이어 간다.
    func reopen() {
        guard workout == nil, let finished else { return }
        self.finished = nil
        updateLibrary {
            $0.logs.removeAll { $0.id == finished.log }
            if let plan = finished.plan { $0.plans = ($0.plans ?? []) + [plan] }
        }
        summary = nil
        workout = finished.workout
        workout?.run(at: Date())
        returnToWorkout()
        changed()
    }

    func discard() {
        workout = nil
        isReminding = false
        isRestOpen = false
        changed()
    }

    /// 잠금화면 표시를 지우고 홈 화면으로 나간 뒤 앱을 끝낸다.
    func quit() async {
        let task = UIApplication.shared.beginBackgroundTask()
        await syncActivity()
        UserDefaults.standard.synchronize()
        UIApplication.shared.perform(#selector(URLSessionTask.suspend))
        // 홈 화면으로 나가는 동작이 끝난 뒤에 꺼야 앱이 튕긴 것처럼 보이지 않는다.
        try? await Task.sleep(for: .seconds(0.8))
        // 자동 백업이 남았으면 마저 올린다. 그사이 앱을 다시 열었으면 끄지 않는다.
        if AutoBackup.shared.status == .running {
            await AutoBackup.shared.wait(atMost: 20)
            if UIApplication.shared.applicationState == .active {
                UIApplication.shared.endBackgroundTask(task)
                return
            }
        }
        waitForSave()
        UIApplication.shared.endBackgroundTask(task)
        exit(0)
    }

    func keepGoing() {
        isReminding = false
        edit { $0.markActive(at: Date()) }
    }

    /// 앱이 열려 있는 동안 1초마다, 그리고 다시 열릴 때 부른다.
    func checkIdle() {
        guard let w = workout, let last = w.lastActivityAt, let idle = w.idle(at: Date()) else { return }
        if idle >= Self.autoEndAfter {
            finish(useLastActivity: true)
        } else if idle >= reminderDelay, remindedFor != last {
            remindedFor = last
            isRestOpen = false
            isReminding = true
        }
    }

    func resume() {
        changed()
        checkIdle()
        scheduleBodyCheck()
        if savesToDisk { AutoBackup.shared.start() }
    }

    // MARK: 잠금화면 버튼

    func completeFromLockScreen() async {
        guard var w = workout, w.completeOutside(at: Date()) else { return }
        workout = w
        isRestOpen = false
        // 캘린더로 나가 있었어도 앱을 열면 하던 운동이 보인다.
        returnToWorkout()
        applyChange()
        await syncActivity()
    }

    func adjustRestFromLockScreen(by seconds: Int) async {
        workout?.adjustRest(by: seconds, at: Date())
        applyChange()
        await syncActivity()
    }

    func skipRestFromLockScreen() async {
        workout?.skipRest()
        applyChange()
        await syncActivity()
    }

    // MARK: 저장 데이터

    func updateLibrary(_ change: (inout Library) -> Void) {
        let old = library
        change(&library)
        saveLibrary()
        if savesToDisk { AutoBackup.shared.libraryChanged(from: old, to: library) }
        scheduleBodyCheck()
    }

    /// 루틴을 저장한다. 이름이 바뀌면 하고 있는 운동의 이름도 맞춘다.
    func save(_ routine: Routine) {
        let old = library.routines.first { $0.id == routine.id }?.name
        var isRenamed = false
        updateLibrary { isRenamed = $0.save(routine) }
        if isRenamed, workout?.name == old { edit { $0.name = routine.name } }
    }

    func replaceLibrary(with new: Library) {
        library = new
        saveLibrary()
        scheduleBodyCheck()
        changed()
    }

    private func loadLibrary() {
        guard let data = try? Data(contentsOf: libraryURL) else { return }
        do {
            library = try Library.decoded(from: data)
        } catch {
            // 읽지 못한 파일을 새 기록으로 덮어쓰지 않도록 따로 남긴다.
            let kept = libraryURL.deletingLastPathComponent()
                .appending(path: "library-\(Int(Date().timeIntervalSince1970)).broken.json")
            try? FileManager.default.moveItem(at: libraryURL, to: kept)
            problem = "저장된 기록을 읽지 못했습니다. 백업이 있으면 불러와 주세요."
        }
    }

    private func saveLibrary() {
        guard savesToDisk else { return }
        let library = library, url = libraryURL
        let task = UIApplication.shared.beginBackgroundTask()
        saving.async {
            var failure: String?
            do {
                try FileManager.default.createDirectory(at: url.deletingLastPathComponent(), withIntermediateDirectories: true)
                try library.encoded().write(to: url, options: .atomic)
            } catch { failure = error.localizedDescription }
            Task { @MainActor [failure] in
                if let failure { self.problem = "기록을 저장하지 못했습니다: \(failure)" }
                UIApplication.shared.endBackgroundTask(task)
            }
        }
    }

    /// 맡겨 둔 저장이 끝날 때까지 기다린다.
    private func waitForSave() { saving.sync {} }

    // MARK: 반영

    private var reminderDelay: TimeInterval { TimeInterval(library.reminderMinutes * 60) }

    private func changed() {
        applyChange()
        Task { await syncActivity() }
    }

    /// 잠금화면을 뺀 나머지(저장, 소리, 알림, 화면 꺼짐)를 상태에 맞춘다.
    private func applyChange() {
        workout?.finishHold(at: Date())
        if let end = workout?.restEndsAt, end <= Date() { workout?.skipRest() }
        if workout?.restEndsAt == nil { isRestOpen = false }
        if savesToDisk {
            UserDefaults.standard.set(workout.flatMap { try? JSONEncoder().encode($0) }, forKey: workoutKey)
        }
        // 운동하는 동안에는 앱을 보고 있을 때 화면이 저절로 잠기지 않게 한다.
        UIApplication.shared.isIdleTimerDisabled = workout?.isStarted ?? false
        syncBeeps()
        scheduleReminder()
    }

    /// 설정에서 고른 크기로 들어 본다.
    func previewBeeps() {
        do { try beeps.preview(isBusy: scheduledRestEnd != nil) } catch { problem = "소리를 켜지 못했습니다: \(error.localizedDescription)" }
    }

    private func syncBeeps() {
        guard let end = workout?.holdEndsAt ?? workout?.restEndsAt else {
            scheduledRestEnd = nil
            beeps.stop()
            return
        }
        guard end != scheduledRestEnd || !beeps.isRunning else { return }
        scheduledRestEnd = end
        do { try beeps.start() } catch { problem = "비프음을 켜지 못했습니다: \(error.localizedDescription)" }
        beeps.scheduleBeeps(until: end) { [weak self] in
            Task { await self?.timerEnding(at: end) }
        }
    }

    /// 0초에 끝난 소리가 울리기 시작할 때 불린다.
    /// iOS는 소리를 재생 중인 앱의 잠금화면 갱신을 거절하고, 소리가 꺼진 것을 몇 초 늦게 알아차린다.
    /// 그래서 앱 화면은 바로 바꾸고, 잠금화면에는 소리가 다 울려 꺼진 뒤 받아들여질 때까지 같은 내용을 여러 번 보낸다.
    private func timerEnding(at end: Date) async {
        let task = UIApplication.shared.beginBackgroundTask()
        defer { UIApplication.shared.endBackgroundTask(task) }
        try? await Task.sleep(for: .seconds(max(0, end.timeIntervalSinceNow)))
        if workout?.holdEndsAt == end {
            await holdEnded()
            return
        }
        guard workout?.restEndsAt == end else { return }
        restEndedAt = Date()
        workout?.skipRest()
        applyChange()
        await beeps.waitForFinishSound()
        for _ in 0..<20 {
            await syncActivity()
            try? await Task.sleep(for: .seconds(0.5))
            guard workout != nil, workout?.restEndsAt == nil else { return }
        }
    }

    /// 버티기를 마쳐 세트를 완료하고 휴식으로 넘어간다.
    /// 휴식의 소리를 켜면 잠금화면 갱신이 다시 막히므로, 화면이 꺼져 있을 때는 갱신을 먼저 보낸다.
    private func holdEnded() async {
        let held = workout?.held.flatMap { workout?.exercises[$0.exercise].id }
        workout?.finishHold(at: Date())
        if UIApplication.shared.applicationState == .active {
            isRestOpen = workout?.restEndsAt != nil
        } else {
            if let held { workout?.showCompleted(held) }
            beeps.stop()
            await beeps.waitForFinishSound()
            for _ in 0..<8 {
                await syncActivity()
                try? await Task.sleep(for: .seconds(0.5))
            }
        }
        changed()
    }

    private func syncActivity() async {
        guard let w = workout, w.isStarted else {
            for activity in Activity<WorkoutAttributes>.activities {
                await activity.end(nil, dismissalPolicy: .immediate)
            }
            return
        }
        let content = ActivityContent(state: w.activityState, staleDate: w.holdEndsAt ?? w.restEndsAt)
        let current = Activity<WorkoutAttributes>.activities.filter { $0.activityState == .active || $0.activityState == .stale }
        if current.isEmpty {
            guard ActivityAuthorizationInfo().areActivitiesEnabled,
                  UIApplication.shared.applicationState != .background else { return }
            do {
                _ = try Activity.request(attributes: WorkoutAttributes(workoutName: w.name), content: content)
            } catch {
                problem = "잠금화면 표시를 켜지 못했습니다: \(error.localizedDescription)"
            }
        } else {
            for activity in current { await activity.update(content) }
        }
    }

    // MARK: 알림

    func askForNotifications() async {
        guard savesToDisk else { return }
        _ = try? await UNUserNotificationCenter.current().requestAuthorization(options: [.alert, .sound])
        scheduleReminder()
        scheduleBodyCheck()
    }

    /// 인바디를 다시 잴 날 아침에 알린다. 앱을 열 때마다 다음 날짜로 다시 맞춘다.
    private func scheduleBodyCheck() {
        guard savesToDisk else { return }
        let center = UNUserNotificationCenter.current()
        center.removePendingNotificationRequests(withIdentifiers: ["body"])
        guard let date = library.nextBodyAlert(after: Date()) else { return }
        let content = UNMutableNotificationContent()
        content.title = "인바디 잴 때가 됐어요"
        content.body = "분석 메뉴에서 골격근량과 체지방률을 기록해 보세요."
        content.sound = .default
        let parts = Calendar.current.dateComponents([.year, .month, .day, .hour, .minute], from: date)
        let trigger = UNCalendarNotificationTrigger(dateMatching: parts, repeats: false)
        center.add(UNNotificationRequest(identifier: "body", content: content, trigger: trigger))
    }

    /// 앱이 완전히 종료돼도 오도록 iOS에 예약한다.
    private func scheduleReminder() {
        let center = UNUserNotificationCenter.current()
        center.removePendingNotificationRequests(withIdentifiers: ["reminder"])
        guard let idle = workout?.idle(at: Date()), idle < reminderDelay else { return }
        let content = UNMutableNotificationContent()
        content.title = "운동 중이신가요?"
        content.body = "마지막 세트 후 \(formatDuration(reminderDelay))이 지났어요. 눌러서 운동을 종료하세요."
        content.sound = .default
        let trigger = UNTimeIntervalNotificationTrigger(timeInterval: max(1, reminderDelay - idle), repeats: false)
        center.add(UNNotificationRequest(identifier: "reminder", content: content, trigger: trigger))
    }
}

extension Workout {
    func detail(_ p: Position) -> String {
        let set = exercises[p.exercise].sets[p.set]
        return "\(p.set + 1) / \(exercises[p.exercise].sets.count)세트 · \(set.longText)"
    }

    var activityState: WorkoutAttributes.ContentState {
        let clock = formatClock(Int(elapsed(at: Date())))
        if isWaiting {
            return .init(exercise: exercises.isEmpty ? "운동을 추가해 주세요" : "다음 운동을 추가해 주세요",
                         detail: completedSets > 0 ? "\(completedSets)세트 완료" : "앱에서 운동을 고를 수 있어요",
                         restStartedAt: restStartedAt, restEndsAt: restEndsAt, finished: true,
                         clockStart: clockStart, pausedClock: clock, accent: DarkAccent.current.rawValue, isWaiting: true)
        }
        guard let next else {
            return .init(exercise: exercises.isEmpty ? "운동을 추가해 주세요" : "모든 세트 완료",
                         detail: exercises.isEmpty ? "" : "앱에서 운동을 종료해 주세요",
                         finished: true, clockStart: clockStart, pausedClock: clock, accent: DarkAccent.current.rawValue)
        }
        return .init(exercise: exercises[next.exercise].name, detail: detail(next),
                     restStartedAt: holdStartedAt ?? restStartedAt, restEndsAt: holdEndsAt ?? restEndsAt, finished: false,
                     clockStart: clockStart, pausedClock: clock, accent: DarkAccent.current.rawValue, isHolding: held != nil)
    }
}

#if DEBUG
/// 시뮬레이터에서 화면 모양을 확인하기 위한 예시 데이터. 저장하지 않는다.
extension WorkoutStore {
    private func loadDemo(_ screen: String) {
        savesToDisk = false
        let base = ["벤치프레스": 60.0, "데드리프트": 90, "스쿼트": 80, "레그프레스": 140]
        for (i, days) in [34, 31, 29, 27, 24, 22, 20, 17, 15, 13, 10, 8, 6, 3, 1].enumerated() {
            let routine = library.routines[i % 3]
            library.logs.append(WorkoutLog(
                date: Calendar.current.date(byAdding: .day, value: -days, to: Date())!, name: routine.name,
                seconds: Double(48 + i % 4 * 6) * 60,
                exercises: routine.exercises.map { name in
                    LoggedExercise(name: name, sets: [10, 9, 8].map {
                        WorkoutSet(kg: base[name, default: 35] + Double(i / 3) * 2.5, reps: $0, done: true)
                    })
                }))
        }
        // 몇 년 쓴 뒤의 속도를 본다.
        for i in 0..<UserDefaults.standard.integer(forKey: "oldLogs") {
            let routine = library.routines[i % 3]
            library.logs.append(WorkoutLog(
                date: Calendar.current.date(byAdding: .day, value: -36 - i * 2, to: Date())!, name: routine.name, seconds: 3000,
                exercises: routine.exercises.map { LoggedExercise(name: $0, sets: [10, 9, 8].map { WorkoutSet(kg: 40, reps: $0, done: true) }) }))
        }
        for (i, kg) in [74.2, 73.8, 73.9, 73.1, 72.6].enumerated() {
            library.setBody(BodyRecord(date: Calendar.current.date(byAdding: .day, value: -40 + i * 8, to: Date())!, kg: kg,
                                       muscle: [32.8, 33.1, 33.4, 33.7, 34][i], fatPercent: [21.4, 20.7, 20, 19.3, 18.6][i], visceralFat: i < 3 ? 8 : 7))
        }
        library.height = 175
        // 종목이 넷보다 많은 루틴
        library.routines.append(Routine(name: "전신", exercises: ["스쿼트", "벤치프레스", "바벨 로우", "딥스", "푸시업", "바벨 컬"]))
        library.setMemo("발 어깨너비, 벨트 4번째 칸", for: "스쿼트")
        library.setMemo("의자 3번", for: "인클라인 벤치프레스")
        library.customExercises = [CatalogExercise(name: "케이블 킥백", part: .legs, icon: "cable")]
        if ["repeat", "routines", "stats"].contains(screen) {
            let today = Calendar.current.component(.weekday, from: Date())
            library.toggleWeekday(today, for: library.routines[2].id)
            library.toggleWeekday((today + 1) % 7 + 1, for: library.routines[0].id)
        }
        if screen == "big" {
            UserDefaults.standard.register(defaults: ["bigWorkout": true])
            workout = library.newWorkout(name: "하체 · 어깨", exercises: library.routines[2].exercises)
            workout?.run(at: Date(timeIntervalSinceNow: -504))
            for set in 0..<2 { workout?.complete(.init(exercise: 0, set: set), at: Date()) }
        }
        if screen == "cardio" {
            workout = library.newWorkout(name: "복근 · 유산소", exercises: ["플랭크", "러닝머신", "푸시업"])
            workout?.run(at: Date(timeIntervalSinceNow: -604))
            for _ in 0..<2 { workout?.addSet(to: 0) }
            workout?.complete(.init(exercise: 0, set: 0), at: Date(timeIntervalSinceNow: -60))
            workout?.skipRest()
        }
        // 오늘 계획이 있는데 자유 운동을 하다가 메뉴로 나온 모습
        if screen == "freemain" { library.toggleWeekday(Calendar.current.component(.weekday, from: Date()), for: library.routines[2].id) }
        if ["free", "freerest", "freework", "freemain"].contains(screen) {
            workout = .free()
            workout?.run(at: Date(timeIntervalSinceNow: ["freework", "freemain"].contains(screen) ? -1120 : -12))
            if screen == "freerest" { workout?.startRest(seconds: 90, at: Date()) }
            showsWorkout = screen != "freemain"
            if ["freework", "freemain"].contains(screen) {
                workout?.exercises = ["벤치프레스", "랫풀다운"].map(library.newExercise)
                for _ in 0..<4 { if let next = workout?.next { workout?.complete(next, at: Date()) } }
                workout?.skipRest()
            }
        }
        if screen == "done" {
            workout = library.newWorkout(name: "등", exercises: ["데드리프트", "케이블 킥백"])
            workout?.run(at: Date(timeIntervalSinceNow: -1504))
            while let next = workout?.next { workout?.complete(next, at: Date()) }
        }
        if ["workout", "keypad", "slid", "rest", "remind", "main", "picker", "maker", "swiped", "resting", "history", "fill", "replace"].contains(screen) {
            showsWorkout = screen != "main"
            var w = library.newWorkout(name: "가슴 · 삼두", exercises: library.routines[0].exercises)
            w.run(at: Date(timeIntervalSinceNow: -2535))
            w.complete(.init(exercise: 0, set: 0), at: Date())
            if !["rest", "resting"].contains(screen) { w.skipRest() }
            workout = w
        }
        // 한 화면에 다 들어오지 않는 긴 목록
        if ["long", "reorder"].contains(screen) {
            var w = library.newWorkout(name: "전신", exercises: ["벤치프레스", "인클라인 벤치프레스", "덤벨 플라이", "스쿼트", "레그프레스", "레그 컬", "랫풀다운",
                                                               "바벨 로우", "데드리프트", "딥스", "푸시업", "바벨 컬", "해머 컬", "플랭크"])
            w.run(at: Date(timeIntervalSinceNow: -4535))
            // 오래 쉬었냐고 묻는 창이 뜨지 않게 한다.
            w.markActive(at: Date())
            workout = w
        }
        if ["home", "ahead"].contains(screen) {
            let day = Calendar.current.date(byAdding: .day, value: 2, to: Date())!
            library.setPlan(library.newWorkout(name: "등 · 이두", exercises: library.routines[1].exercises), on: day)
            if screen == "ahead" { workout = library.newWorkout(from: library.plan(on: day)!) }
        }
        if screen == "plan" { workout = library.newWorkout(name: "가슴 · 삼두", exercises: library.routines[0].exercises) }
        isRestOpen = ["rest", "freerest"].contains(screen)
        isReminding = screen == "remind"
        if screen == "summary", let log = library.logs.last {
            summary = log
            finished = (library.newWorkout(repeating: log), log.id, nil)
        }
        tab = ["backup": .settings, "settings": .settings, "stats": .stats, "strength": .stats, "body": .stats, "record": .stats, "report": .stats, "routines": .routines, "editor": .routines, "exercises": .routines][screen] ?? .calendar
    }
}
#endif
