import XCTest
@testable import WorkoutCore

final class MeasureTests: XCTestCase {
    private let now = Date(timeIntervalSince1970: 1_798_000_000)

    private func log(_ daysAgo: Double, _ name: String, _ sets: [WorkoutSet], title: String = "운동") -> WorkoutLog {
        WorkoutLog(date: now.addingTimeInterval(-daysAgo * 86400), name: title, seconds: 1800,
                   exercises: [LoggedExercise(name: name, sets: sets)])
    }

    func testMeasuresNameRealExercises() {
        for name in CatalogExercise.measures.keys { XCTAssertTrue(CatalogExercise.builtInNames.contains(name), name) }
        let library = Library()
        XCTAssertEqual(library.measure(of: "벤치프레스"), .weight)
        XCTAssertEqual(library.measure(of: "푸시업"), .reps)
        XCTAssertEqual(library.measure(of: "플랭크"), .hold)
        XCTAssertEqual(library.measure(of: "러닝머신"), .cardio)
        XCTAssertEqual(library.measure(of: "없는 운동"), .weight)
    }

    func testCustomExerciseMeasureSurvivesBackup() throws {
        var library = Library()
        library.customExercises = [CatalogExercise(name: "L싯", part: .core, measure: .hold), CatalogExercise(name: "옛 운동", part: .core)]
        let back = try Library.decoded(from: library.encoded())
        XCTAssertEqual(back.measure(of: "L싯"), .hold)
        XCTAssertEqual(back.measure(of: "옛 운동"), .weight)
    }

    /// 예전 파일에는 시간과 거리가 없고, 무게만 적은 세트는 예전과 똑같이 저장된다.
    func testOldLogsStillOpenAndWeightSetsStayTheSame() throws {
        let old = Data(#"{"kg":80,"reps":8,"done":true}"#.utf8)
        let set = try JSONDecoder().decode(WorkoutSet.self, from: old)
        XCTAssertEqual(set, WorkoutSet(kg: 80, reps: 8, done: true))
        let keys = try JSONSerialization.jsonObject(with: JSONEncoder().encode(set)) as? [String: Any]
        XCTAssertEqual(Set(keys!.keys), ["kg", "reps", "done"])
        XCTAssertNoThrow(try JSONDecoder().decode(Exercise.self, from: Data(
            #"{"id":"6E4C2B53-7E63-4B4E-9D1A-0B8B7C3C5D11","name":"플랭크","restSeconds":90,"sets":[{"kg":0,"reps":60,"done":false}]}"#.utf8)))
    }

    func testTexts() {
        XCTAssertEqual(WorkoutSet(kg: 82.5, reps: 8).shortText, "82.5×8")
        XCTAssertEqual(WorkoutSet(kg: 82.5, reps: 8).longText, "82.5kg × 8회")
        XCTAssertEqual(WorkoutSet(kg: 0, reps: 12).longText, "12회")
        XCTAssertEqual(WorkoutSet(seconds: 75).shortText, "1:15")
        XCTAssertEqual(WorkoutSet(seconds: 1200, km: 3.2).longText, "20:00 · 3.2km")
        XCTAssertEqual(WorkoutSet(seconds: 1200, km: 0).longText, "20:00")
    }

    func testColumnsPerExercise() {
        let library = Library()
        XCTAssertEqual(library.newExercise("벤치프레스").kinds, [.kg, .reps])
        XCTAssertEqual(library.newExercise("플랭크").kinds, [.seconds])
        XCTAssertEqual(library.newExercise("러닝머신").kinds, [.seconds, .km])
        var pullUp = library.newExercise("풀업")
        XCTAssertEqual(pullUp.kinds, [.reps])
        pullUp.setAddsWeight(true)
        XCTAssertEqual(pullUp.kinds, [.kg, .reps])
        pullUp.sets[0].kg = 10
        pullUp.setAddsWeight(false)
        XCTAssertEqual(pullUp.kinds, [.reps])
        XCTAssertEqual(pullUp.sets[0].kg, 0)
    }

    /// 무게를 더해 한 기록이 있으면 다음에도 무게 칸이 보인다.
    func testAddedWeightComesBackNextTime() {
        var library = Library()
        library.logs = [log(3, "풀업", [WorkoutSet(kg: 10, reps: 5, done: true)])]
        XCTAssertEqual(library.newExercise("풀업").kinds, [.kg, .reps])
    }

    /// 플랭크를 횟수로 적어 둔 예전 기록이 있어도 시간 칸이 비지 않는다.
    func testOldPlankRecordStartsWithDefaultTime() {
        var library = Library()
        library.logs = [log(3, "플랭크", [WorkoutSet(kg: 0, reps: 60, done: true)])]
        XCTAssertEqual(library.newExercise("플랭크").sets, [WorkoutSet(seconds: 60)])
        let plan = library.newWorkout(from: WorkoutPlan(date: now, name: "코어", exercises: library.logs[0].exercises))
        XCTAssertEqual(plan.exercises[0].sets, [WorkoutSet(seconds: 60)])
    }

    func testAddedSetAndPlanKeepTime() {
        var library = Library()
        var workout = library.newWorkout(name: "유산소", exercises: ["러닝머신"])
        workout.exercises[0].sets[0].km = 3.2
        workout.addSet(to: 0)
        XCTAssertEqual(workout.exercises[0].sets, [WorkoutSet(seconds: 1200, km: 3.2), WorkoutSet(seconds: 1200, km: 3.2)])
        library.setPlan(workout, on: now)
        XCTAssertEqual(library.newWorkout(from: library.plan(on: now)!).exercises[0].sets, workout.exercises[0].sets)
    }

    // MARK: 키패드

    private func type(_ keys: [NumberEntry.Key], from seconds: Double = 60) -> Double {
        var entry = NumberEntry(seconds, allowsDecimal: false, isTime: true)
        keys.forEach { entry.press($0) }
        return entry.value
    }

    func testTypingTime() {
        XCTAssertEqual(type([]), 60)
        XCTAssertEqual(type([.digit(4), .digit(5)]), 45)
        XCTAssertEqual(type([.digit(1), .digit(3), .digit(0)]), 90)
        XCTAssertEqual(type([.digit(2), .digit(0), .digit(0), .digit(0)]), 1200)
        XCTAssertEqual(type([.add(5)], from: 58), 63)
        XCTAssertEqual(type([.add(-300)], from: 60), 0)
        XCTAssertEqual(type([], from: 3725), 3725)
        XCTAssertEqual(type([.dot, .digit(9)]), 9)
        XCTAssertEqual(type([.delete], from: 90), 13)
    }

    func testMovingThroughDifferentColumns() {
        let workout = Library().newWorkout(name: "", exercises: ["플랭크", "러닝머신", "벤치프레스"])
        let plank = SetField(.init(exercise: 0, set: 0), .seconds)
        XCTAssertEqual(workout.field(from: plank, by: 1), SetField(.init(exercise: 1, set: 0), .seconds))
        XCTAssertEqual(workout.field(from: plank, by: 2), SetField(.init(exercise: 1, set: 0), .km))
        XCTAssertEqual(workout.fieldVertically(from: SetField(.init(exercise: 1, set: 0), .km), by: 1), SetField(.init(exercise: 2, set: 0), .kg))
    }

    func testStepsForDistanceDoNotDrift() {
        var workout = Library().newWorkout(name: "", exercises: ["러닝머신"])
        let field = SetField(.init(exercise: 0, set: 0), .km)
        for _ in 0..<3 { workout.step(field, by: 0.1) }
        XCTAssertEqual(workout.exercises[0].sets[0].km, 0.3)
    }

    // MARK: 버티기

    private func planks() -> Workout {
        var workout = Library().newWorkout(name: "", exercises: ["플랭크", "벤치프레스"])
        workout.addSet(to: 0)
        workout.run(at: now)
        return workout
    }

    func testHoldCompletesItselfAndRests() {
        var workout = planks()
        XCTAssertTrue(workout.canStartHold)
        workout.startHold(at: now)
        XCTAssertFalse(workout.canStartHold)
        XCTAssertEqual(workout.holdEndsAt, now + 60)
        workout.finishHold(at: now + 59)
        XCTAssertEqual(workout.completedSets, 0)
        workout.finishHold(at: now + 75)
        XCTAssertEqual(workout.exercises[0].sets[0], WorkoutSet(seconds: 60, done: true))
        XCTAssertNil(workout.holdEndsAt)
        XCTAssertEqual(workout.restEndsAt, now + 150, "휴식은 다 버틴 때부터 센다")
    }

    func testStoppingHoldEarlyRecordsHeldTime() {
        var workout = planks()
        workout.startHold(at: now)
        workout.completeNext(at: now + 38)
        XCTAssertEqual(workout.exercises[0].sets[0], WorkoutSet(seconds: 38, done: true))
        XCTAssertNil(workout.holdEndsAt)
    }

    func testCheckingWithoutTimerKeepsWrittenTime() {
        var workout = planks()
        workout.complete(.init(exercise: 0, set: 0), at: now)
        XCTAssertEqual(workout.exercises[0].sets[0].seconds, 60)
    }

    func testHoldSkipsRestAndIsNotOfferedForOthers() {
        var workout = planks()
        workout.complete(.init(exercise: 0, set: 0), at: now)
        workout.startHold(at: now + 10)
        XCTAssertNil(workout.restEndsAt)
        XCTAssertNotNil(workout.held)
        workout.finishHold(at: now + 100)
        XCTAssertEqual(workout.next?.exercise, 1)
        XCTAssertFalse(workout.canStartHold)
    }

    /// 재는 동안 그 종목을 지우면 다른 종목이 대신 완료되지 않는다.
    func testRemovingHeldExerciseCompletesNothing() {
        var workout = Library().newWorkout(name: "", exercises: ["플랭크", "사이드 플랭크"])
        workout.startHold(at: now)
        workout.exercises.remove(at: 0)
        workout.finishHold(at: now + 60)
        XCTAssertEqual(workout.completedSets, 0)
        XCTAssertNil(workout.holdEndsAt)
    }

    // MARK: 종목 기록

    func testHistoryBestsAndPoints() {
        var library = Library()
        library.logs = [log(1, "스쿼트", [WorkoutSet(kg: 80, reps: 10, done: true), WorkoutSet(kg: 80, reps: 8, done: true)]),
                        log(8, "스쿼트", [WorkoutSet(kg: 75, reps: 10, done: true)]),
                        log(2, "플랭크", [WorkoutSet(kg: 0, reps: 60, done: true)]),
                        log(3, "플랭크", [WorkoutSet(seconds: 90, done: true)]),
                        log(4, "러닝머신", [WorkoutSet(seconds: 1200, km: 3.2, done: true)])]
        let squat = library.history(of: "스쿼트")
        XCTAssertEqual(squat.sessions.map(\.sets.count), [2, 1])
        XCTAssertEqual(squat.bests.map(\.value), ["80kg", "106.7kg", "+6.7kg"])
        XCTAssertEqual(squat.points.map { $0.value.rounded() }, [100, 107])
        let plank = library.history(of: "플랭크")
        XCTAssertEqual(plank.bests.map(\.value), ["1:30"])
        XCTAssertEqual(plank.points.map(\.value), [1.5], "횟수로 적은 예전 기록은 그래프에서 뺀다")
        XCTAssertEqual(library.history(of: "러닝머신").bests.map(\.value), ["20:00", "3.2km"])
        XCTAssertTrue(library.history(of: "벤치프레스").bests.isEmpty)
    }

    func testMonthChangeUsesLastMonthOnly() {
        var library = Library()
        let reps = { WorkoutSet(kg: 0, reps: $0, done: true) }
        library.logs = [log(1, "푸시업", [reps(20)]), log(25, "푸시업", [reps(23)]), log(60, "푸시업", [reps(5)])]
        XCTAssertEqual(library.history(of: "푸시업").monthChange, -3)
        XCTAssertEqual(library.history(of: "푸시업").bests.last?.value, "−3회")
        library.logs.remove(at: 1)
        XCTAssertNil(library.history(of: "푸시업").monthChange)
    }

    func testRecordsForEachMeasure() {
        var library = Library()
        library.logs = [log(2, "푸시업", [WorkoutSet(kg: 0, reps: 20, done: true)]), log(2, "플랭크", [WorkoutSet(seconds: 60, done: true)]),
                        log(2, "러닝머신", [WorkoutSet(seconds: 1200, km: 3, done: true)])]
        let records = { (name: String, set: WorkoutSet) in library.records(in: self.log(1, name, [set])) }
        XCTAssertEqual(records("푸시업", WorkoutSet(kg: 0, reps: 23)), [PersonalRecord(exercise: "푸시업", kind: .reps, value: 23)])
        XCTAssertEqual(records("푸시업", WorkoutSet(kg: 0, reps: 20)), [])
        XCTAssertEqual(records("플랭크", WorkoutSet(seconds: 75)), [PersonalRecord(exercise: "플랭크", kind: .seconds, value: 75)])
        XCTAssertEqual(records("러닝머신", WorkoutSet(seconds: 1100, km: 3.4)), [PersonalRecord(exercise: "러닝머신", kind: .km, value: 3.4)])
    }

    func testUndoingOrRemovingEndsRest() {
        let now = Date(), first = Workout.Position(exercise: 0, set: 0), second = Workout.Position(exercise: 0, set: 1)
        let sets = [WorkoutSet(kg: 60, reps: 5), WorkoutSet(kg: 60, reps: 5), WorkoutSet(kg: 60, reps: 5)]
        var workout = Workout(name: "하체", exercises: [Exercise(name: "스쿼트", sets: sets)])
        workout.complete(first, at: now)
        var undone = workout
        undone.undo(first)
        XCTAssertNil(undone.restEndsAt)
        workout.complete(second, at: now)
        undone = workout
        undone.undo(first)
        XCTAssertNotNil(undone.restEndsAt, "앞의 세트를 지우면 지금 휴식은 그대로다")
        var removed = workout
        removed.removeSet(.init(exercise: 0, set: 2))
        XCTAssertNil(removed.restEndsAt)
        workout.removeExercise(workout.exercises[0].id)
        XCTAssertNil(workout.restEndsAt)
    }

    func testAnalysisWeekMatchesCalendarWeek() {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(identifier: "Asia/Seoul")!
        let day = { calendar.date(from: DateComponents(year: 2026, month: 12, day: $0, hour: 12))! }
        var library = Library()
        library.logs = [WorkoutLog(date: day(23), name: "수요일", seconds: 60, exercises: []),
                        WorkoutLog(date: day(27), name: "일요일", seconds: 60, exercises: [])]
        XCTAssertEqual(Stats(library, calendar: calendar).logs(weeksAgo: 0, from: day(27)).map(\.name), ["일요일"])
        XCTAssertEqual(Stats(library, calendar: calendar).logs(weeksAgo: 1, from: day(27)).map(\.name), ["수요일"])
    }

    func testAddingPastWorkout() {
        var library = Library(), calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(identifier: "Asia/Seoul")!
        let day = calendar.date(from: DateComponents(year: 2026, month: 12, day: 22, hour: 23))!
        library.setPlan(library.newWorkout(name: "하체", exercises: ["스쿼트"]), on: day, calendar: calendar)
        var workout = library.newWorkout(from: library.plan(on: day, calendar: calendar)!)
        workout.setValue(80, of: SetField(.init(exercise: 0, set: 0), .kg))
        workout.setValue(5, of: SetField(.init(exercise: 0, set: 0), .reps))
        XCTAssertTrue(library.add(workout, on: day, seconds: 3600, calendar: calendar))
        XCTAssertEqual(library.logs.map(\.name), ["하체"])
        XCTAssertTrue(calendar.isDate(library.logs[0].date, inSameDayAs: day))
        XCTAssertEqual(library.logs[0].volume, 400)
        XCTAssertNil(library.plan(on: day, calendar: calendar))
        XCTAssertFalse(library.add(Workout(name: "빈 운동", exercises: []), on: day, seconds: 60, calendar: calendar))
    }

    func testStoppedWorkoutDoesNotCountTimeUntilReopened() {
        let start = Date(timeIntervalSince1970: 1_000_000)
        var workout = Workout(name: "하체", exercises: [Exercise(name: "스쿼트", sets: [.init(kg: 60, reps: 5), .init(kg: 60, reps: 5)])])
        workout.run(at: start)
        workout.complete(.init(exercise: 0, set: 0), at: start + 100)
        var stopped = workout.stopped(at: start + 150)
        XCTAssertNil(stopped.restEndsAt)
        stopped.run(at: start + 1000)
        XCTAssertEqual(stopped.elapsed(at: start + 1010), 160)
        XCTAssertEqual(stopped.completedSets, 1)
        XCTAssertEqual(workout.stopped(at: start + 9000, useLastActivity: true).elapsed(at: start + 9999), 100)
    }

    func testAutomaticBackupKeepsUnknownLogs() {
        var phone = Library(), drive = Library()
        drive.logs = [log(3, "스쿼트", []), log(2, "스쿼트", [])]
        XCTAssertEqual(phone.missingLogs(from: drive, deleted: []), 2, "새로 설치한 빈 앱이 백업을 덮어쓰면 안 된다")
        phone.logs = [drive.logs[0], log(1, "스쿼트", [])]
        XCTAssertEqual(phone.missingLogs(from: drive, deleted: []), 1)
        XCTAssertEqual(phone.missingLogs(from: drive, deleted: [drive.logs[1].id]), 0)
    }

    func testPausingStopsHoldSoClockStaysPaused() {
        let start = Date(timeIntervalSince1970: 1_000_000)
        var workout = Library().newWorkout(name: "복근", exercises: ["플랭크"])
        workout.run(at: start)
        workout.startHold(at: start + 10)
        workout.pause(at: start + 20)
        workout.finishHold(at: start + 500)
        XCTAssertFalse(workout.isRunning)
        XCTAssertEqual(workout.completedSets, 0)
        XCTAssertEqual(workout.elapsed(at: start + 500), 20)
    }

    func testAddingTwiceOnOneDayKeepsTimesApart() {
        var library = Library()
        let workout = library.newWorkout(name: "하체", exercises: ["스쿼트"])
        library.add(workout, on: now, seconds: 60)
        library.add(workout, on: now, seconds: 60)
        XCTAssertEqual(Set(library.logs.map(\.date)).count, 2)
        XCTAssertEqual(Stats(library).logs(on: now).count, 2)
    }

    // MARK: 지난 날짜로 채우기

    private func past(_ days: Int, _ name: String, _ exercises: [(String, Double, Int, Int)]) -> WorkoutLog {
        WorkoutLog(date: now.addingTimeInterval(-Double(days) * 86400), name: name, seconds: 60, exercises: exercises.map { name, kg, reps, count in
            LoggedExercise(name: name, sets: Array(repeating: WorkoutSet(kg: kg, reps: reps, done: true), count: count))
        })
    }

    private func chestLibrary() -> Library {
        var library = Library()
        library.logs = [
            past(7, "가슴", [("벤치프레스", 60, 12, 3)]),
            past(3, "가슴", [("벤치프레스", 80, 5, 5), ("덤벨 플라이", 16, 10, 3)]),
            past(9, "등", [("랫풀다운", 50, 10, 3)]),
        ]
        return library
    }

    func testRefillKeepsCompletedSets() {
        let library = chestLibrary()
        var workout = library.newWorkout(name: "가슴", exercises: ["벤치프레스", "덤벨 플라이", "푸시업"])
        XCTAssertEqual(workout.filledFrom, library.logs[1].id)
        workout.complete(.init(exercise: 0, set: 0), at: now)
        library.refill(&workout, from: library.logs[0])
        XCTAssertEqual(workout.exercises[0].sets.map(\.kg), [80, 60, 60])
        XCTAssertEqual(workout.exercises[0].sets.map(\.done), [true, false, false])
        // 그날 하지 않은 종목은 가장 최근 것, 한 적이 없는 종목은 그대로
        XCTAssertEqual(workout.exercises[1].sets.map(\.kg), [16, 16, 16])
        XCTAssertEqual(workout.exercises[2].sets.count, 1)
        XCTAssertEqual(library.previousSets(of: "벤치프레스", in: workout)?.first?.kg, 60)
        XCTAssertEqual(library.previousSets(of: "덤벨 플라이", in: workout)?.first?.kg, 16)
        // 다시 마지막 기록으로
        library.refill(&workout, from: library.logs[1])
        XCTAssertEqual(workout.exercises[0].sets.map(\.reps), [5, 5, 5, 5, 5])
    }

    func testRefillLeavesFinishedExerciseAndEndsUselessRest() {
        let library = chestLibrary()
        var workout = library.newWorkout(repeating: library.logs[0])
        XCTAssertEqual(workout.filledFrom, library.logs[0].id)
        for set in 0..<3 { workout.complete(.init(exercise: 0, set: set), at: now) }
        library.refill(&workout, from: library.logs[1])
        XCTAssertEqual(workout.exercises[0].sets.count, 3)
        // 남은 세트가 그날에는 없었으면 할 세트가 없어지고 휴식도 끝난다.
        workout = library.newWorkout(name: "가슴", exercises: ["벤치프레스"])
        for set in 0..<4 { workout.complete(.init(exercise: 0, set: set), at: now) }
        XCTAssertNotNil(workout.restEndsAt)
        library.refill(&workout, from: library.logs[0])
        XCTAssertEqual(workout.exercises[0].sets.count, 4)
        XCTAssertNil(workout.restEndsAt)
    }

    func testPastLogsAreSameNameNewestFirstUpToTwenty() {
        var library = chestLibrary()
        let workout = library.newWorkout(name: "가슴", exercises: ["벤치프레스"])
        XCTAssertEqual(library.pastLogs(for: workout).map(\.id), [library.logs[1].id, library.logs[0].id])
        library.logs += (10..<40).map { past($0, "가슴", [("벤치프레스", 50, 10, 3)]) }
        XCTAssertEqual(library.pastLogs(for: workout).count, 20)
        XCTAssertEqual(library.pastLogs(for: workout).first?.id, library.logs[1].id)
        // 다른 날 다른 이름으로 더 최근에 했으면 한 날의 기록이라고 하지 않는다.
        library.logs.append(past(1, "전신", [("벤치프레스", 70, 8, 3)]))
        XCTAssertNil(library.newWorkout(name: "가슴", exercises: ["벤치프레스"]).filledFrom)
    }

    /// 자유 운동의 기록은 루틴에 불러오지 않고, 그것밖에 없거나 자유 운동을 할 때만 쓴다.
    func testFreeWorkoutsDoNotFillRoutines() throws {
        var library = chestLibrary()
        var free = Workout.free()
        free.run(at: now.addingTimeInterval(-86400))
        free.exercises = ["벤치프레스", "케이블 크로스오버"].map { library.newExercise($0, inFree: true) }
        for index in 0..<2 {
            free.exercises[index].sets = [WorkoutSet(kg: 30, reps: 15)]
            free.complete(.init(exercise: index, set: 0), at: now.addingTimeInterval(-86000))
        }
        var log = try XCTUnwrap(free.log(at: now.addingTimeInterval(-85000)))
        XCTAssertEqual(log.isFree, true)
        log.name = library.recordName(for: free)
        XCTAssertEqual(log.name, "가슴")
        library.logs.append(log)

        var workout = library.newWorkout(name: "가슴", exercises: ["벤치프레스", "케이블 크로스오버"])
        XCTAssertEqual(workout.exercises[0].sets.map(\.kg), [80, 80, 80, 80, 80])
        XCTAssertEqual(workout.exercises[1].sets.map(\.kg), [30])
        XCTAssertEqual(library.previousSets(of: "벤치프레스", in: workout)?.first?.kg, 80)
        XCTAssertEqual(library.newWorkout(name: "가슴", exercises: ["벤치프레스"]).filledFrom, library.logs[1].id)
        XCTAssertEqual(library.pastLogs(for: workout).map(\.id), [library.logs[1].id, library.logs[0].id])
        XCTAssertEqual(library.lastSeconds(of: "가슴"), 60)
        library.refill(&workout, from: library.logs[0])
        XCTAssertEqual(workout.exercises[0].sets.map(\.kg), [60, 60, 60])

        // 자유 운동에는 가장 최근 것을 채우고, 자유 운동을 다시 하면 그대로 자유 운동이다.
        XCTAssertEqual(library.newExercise("벤치프레스", inFree: true).sets.map(\.kg), [30])
        let again = library.newWorkout(repeating: log)
        XCTAssertEqual(again.isFree, true)
        XCTAssertEqual(library.pastLogs(for: again).first?.id, log.id)
        XCTAssertEqual(library.previousSets(of: "벤치프레스", in: again)?.first?.kg, 30)

        // 최고 기록과 통계에는 그대로 들어가고, 고쳐도 표시가 남는다.
        XCTAssertEqual(library.lastBests()["벤치프레스"]?.set.kg, 30)
        XCTAssertTrue(library.replace(log.id, with: library.editable(log), seconds: 100))
        XCTAssertEqual(library.logs.last?.isFree, true)
        XCTAssertEqual(try JSONDecoder().decode(Library.self, from: JSONEncoder().encode(library)), library)
        // 표시가 없던 예전 기록은 루틴의 기록으로 본다.
        library.logs[3].isFree = nil
        XCTAssertEqual(library.newExercise("벤치프레스").sets.map(\.kg), [30])
    }

    func testPlanKnowsWhichDayItCameFrom() {
        var library = chestLibrary()
        var workout = library.newWorkout(name: "가슴", exercises: ["벤치프레스"])
        library.setPlan(workout, on: now)
        XCTAssertEqual(library.newWorkout(from: library.plan(on: now)!).filledFrom, library.logs[1].id)
        workout.exercises[0].sets[0].kg = 85
        library.setPlan(workout, on: now)
        XCTAssertNil(library.newWorkout(from: library.plan(on: now)!).filledFrom)
    }

    func testRenamingRoutineKeepsItsPastLogs() {
        var library = chestLibrary()
        var routine = Routine(name: "가슴", exercises: ["벤치프레스"])
        XCTAssertFalse(library.save(routine))
        library.setPlan(library.newWorkout(name: "가슴", exercises: ["벤치프레스"]), on: now)
        routine.name = "가슴 · 삼두근"
        XCTAssertTrue(library.save(routine))
        XCTAssertEqual(library.logs.map(\.name), ["가슴 · 삼두근", "가슴 · 삼두근", "등"])
        XCTAssertEqual(library.plans?.first?.name, "가슴 · 삼두근")
        XCTAssertEqual(library.pastLogs(for: library.newWorkout(name: routine.name, exercises: routine.exercises)).count, 2)
        // 다른 루틴이 쓰는 이름이면 기록을 섞지 않는다.
        routine.name = "등 · 이두"
        XCTAssertFalse(library.save(routine))
        XCTAssertEqual(library.logs[0].name, "가슴 · 삼두근")
        XCTAssertEqual(library.routines.last?.name, "등 · 이두")
        routine.name = "가슴"
        XCTAssertFalse(library.save(routine))
        XCTAssertEqual(library.logs[2].name, "등")
    }

    func testRoutineKeepsEachExerciseOnce() {
        XCTAssertEqual(["스쿼트", "레그 컬", "스쿼트"].withoutRepeats, ["스쿼트", "레그 컬"])
    }

    func testFrequentExercisesAndLastBests() {
        var library = Library()
        let set = { WorkoutSet(kg: $0, reps: 8, done: true) }
        library.logs = [log(1, "스쿼트", [set(70), set(80)]), log(9, "스쿼트", [set(90)]), log(2, "데드리프트", [set(100)]),
                        log(3, "벤치프레스", [set(60)]), log(120, "바벨 컬", [set(20)])]
        XCTAssertEqual(library.frequentExercises(at: now), ["스쿼트", "데드리프트", "벤치프레스"])
        XCTAssertEqual(library.frequentExercises(at: now, limit: 1), ["스쿼트"])
        XCTAssertEqual(library.lastBests()["스쿼트"]?.set.kg, 80)
    }

    // MARK: 기록 고치기

    func testEditingLogReplacesOnlyThatLog() {
        var library = Library()
        library.logs = [log(1, "스쿼트", [WorkoutSet(kg: 80, reps: 8, done: true)]), log(8, "스쿼트", [WorkoutSet(kg: 75, reps: 8, done: true)])]
        let (first, second) = (library.logs[0], library.logs[1])
        var edited = library.editable(first)
        edited.setValue(85, of: SetField(.init(exercise: 0, set: 0), .kg))
        edited.addSet(to: 0)
        edited.exercises.append(Exercise(name: "빈 종목", sets: []))
        XCTAssertTrue(library.replace(first.id, with: edited, seconds: 3000))
        XCTAssertEqual(library.logs[0].id, first.id)
        XCTAssertEqual(library.logs[0].date, first.date)
        XCTAssertEqual(library.logs[0].seconds, 3000)
        XCTAssertEqual(library.logs[0].exercises.map(\.name), ["스쿼트"])
        XCTAssertEqual(library.logs[0].volume, 85 * 8 * 2)
        XCTAssertEqual(library.logs[1], second)
        edited.exercises = []
        XCTAssertFalse(library.replace(first.id, with: edited, seconds: 0), "빈 기록으로 바꾸지 않는다")
    }

    func testEditingOldPlankRecordKeepsReps() {
        let library = Library()
        let edited = library.editable(log(1, "플랭크", [WorkoutSet(kg: 0, reps: 60, done: true)]))
        XCTAssertEqual(edited.exercises[0].kinds, [.kg, .reps])
        XCTAssertEqual(edited.exercises[0].sets[0].reps, 60)
    }

    /// 내 운동의 ‘적는 것’을 바꾼 뒤에 옛 기록을 고쳐도 시간과 거리가 사라지지 않는다.
    func testEditingRecordAfterChangingMeasureKeepsTime() {
        var library = Library()
        let held = [WorkoutSet(seconds: 45, done: true)], ran = [WorkoutSet(seconds: 1200, km: 3.2, done: true)]
        for measure in [Measure.weight, .reps] {
            library.customExercises = [CatalogExercise(name: "내 운동", part: .core, measure: measure)]
            XCTAssertEqual(library.editable(log(1, "내 운동", held)).exercises[0].kinds, [.seconds])
            XCTAssertEqual(library.editable(log(1, "내 운동", held)).exercises[0].sets, held)
            XCTAssertEqual(library.editable(log(1, "내 운동", ran)).exercises[0].kinds, [.seconds, .km])
            XCTAssertEqual(library.editable(log(1, "내 운동", ran)).exercises[0].sets, ran)
        }
        library.customExercises = [CatalogExercise(name: "내 운동", part: .core, measure: .hold)]
        XCTAssertEqual(library.editable(log(1, "내 운동", ran)).exercises[0].sets, ran)
        XCTAssertEqual(library.editable(log(1, "내 운동", held)).exercises[0].kinds, [.seconds])
    }

    // MARK: 추천과 이번 주

    func testRecommendation() {
        var library = Library()
        let stats = { Stats(library) }
        XCTAssertEqual(stats().recommendation(at: now)?.reason, "아직 안 해 본 루틴")
        let done = library.routines.map(\.name)
        library.logs = [log(8, "벤치프레스", [WorkoutSet(kg: 60, reps: 8, done: true)], title: done[0]),
                        log(1, "데드리프트", [WorkoutSet(kg: 60, reps: 8, done: true)], title: done[1]),
                        log(2, "스쿼트", [WorkoutSet(kg: 60, reps: 8, done: true)], title: done[2])]
        XCTAssertEqual(stats().recommendation(at: now)?.routine.name, done[0])
        XCTAssertEqual(stats().recommendation(at: now)?.reason, "가슴 8일 쉼")
        library.logs[0].date = now.addingTimeInterval(-3 * 86400)
        XCTAssertEqual(stats().recommendation(at: now)?.reason, "3일 전에 함")
        library.routines = []
        XCTAssertNil(stats().recommendation(at: now))
    }

    func testWeekTotals() {
        let weeks = Weeks()
        let index = weeks.index(of: now)
        let day = weeks.days(in: index)[1].addingTimeInterval(3600 * 10)
        var logs = [log(0, "스쿼트", [WorkoutSet(kg: 60, reps: 8, done: true)]), log(0, "스쿼트", [WorkoutSet(kg: 60, reps: 8, done: true)])]
        logs[0].date = day
        logs[1].date = day.addingTimeInterval(-7 * 86400)
        XCTAssertEqual(weeks.totals(logs, in: index).workouts, 1)
        XCTAssertEqual(weeks.totals(logs, in: index - 1).seconds, 1800)
        XCTAssertEqual(weeks.totals(logs, in: index - 2).sets, 0)
    }

    // MARK: 내 운동 고치기

    private func ownLibrary() -> Library {
        var library = Library()
        library.customExercises = [CatalogExercise(name: "킥백", part: .legs)]
        library.logs = [log(1, "킥백", [WorkoutSet(kg: 10, reps: 12, done: true)]), log(2, "스쿼트", [WorkoutSet(kg: 80, reps: 8, done: true)])]
        library.routines = [Routine(name: "하체", exercises: ["스쿼트", "킥백"])]
        library.restSeconds = ["킥백": 45]
        library.setMemo("왼발 먼저", for: "킥백")
        library.setPlan(library.newWorkout(name: "계획", exercises: ["킥백"]), on: now)
        return library
    }

    func testRenamingOwnExerciseFollowsEverywhere() {
        var library = ownLibrary()
        library.updateCustomExercise("킥백", to: CatalogExercise(name: "케이블 킥백", part: .legs, icon: "cable"))
        XCTAssertEqual(library.logs.map { $0.exercises[0].name }, ["케이블 킥백", "스쿼트"])
        XCTAssertEqual(library.routines[0].exercises, ["스쿼트", "케이블 킥백"])
        XCTAssertEqual(library.plans?[0].exercises[0].name, "케이블 킥백")
        XCTAssertEqual(library.memo(for: "케이블 킥백"), "왼발 먼저")
        XCTAssertEqual(library.memo(for: "킥백"), "")
        XCTAssertEqual(library.rest(for: "케이블 킥백"), 45)
        XCTAssertEqual(library.icon(for: "케이블 킥백"), "cable")
        XCTAssertFalse(library.isCustom("킥백"))
    }

    func testDeletingOwnExerciseKeepsLogs() {
        var library = ownLibrary()
        library.removeCustomExercise("킥백")
        XCTAssertFalse(library.catalog.contains { $0.name == "킥백" })
        XCTAssertEqual(library.logs[0].exercises[0].name, "킥백")
        XCTAssertEqual(library.routines[0].exercises, ["스쿼트"])
        XCTAssertEqual(library.plans, [])
        XCTAssertNil(library.restSeconds["킥백"])
    }

    func testEditingOwnExerciseDuringWorkout() {
        var workout = ownLibrary().newWorkout(name: "", exercises: ["킥백", "스쿼트"])
        workout.updateCustomExercise("킥백", to: CatalogExercise(name: "버티기", part: .legs, measure: .hold))
        XCTAssertEqual(workout.exercises[0].name, "버티기")
        XCTAssertEqual(workout.exercises[0].kinds, [.seconds])
        workout.complete(.init(exercise: 0, set: 0), at: now)
        workout.updateCustomExercise("버티기", to: CatalogExercise(name: "킥백", part: .legs))
        XCTAssertEqual(workout.exercises[0].sets, [WorkoutSet(seconds: 60, done: true)], "완료한 세트는 바꾸지 않는다")
    }
}
