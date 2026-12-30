import XCTest
@testable import WorkoutCore

final class WorkoutTests: XCTestCase {
    let start = Date(timeIntervalSince1970: 1_000_000)

    func makeWorkout() -> Workout {
        Workout(name: "시험", exercises: [
            Exercise(name: "벤치프레스", restSeconds: 20, sets: [.init(kg: 70, reps: 10), .init(kg: 70, reps: 9)]),
            Exercise(name: "덤벨 플라이", restSeconds: 30, sets: [.init(kg: 14, reps: 12)]),
        ])
    }

    func testCompleteStartsRestOfThatExercise() {
        var w = makeWorkout()
        XCTAssertTrue(w.completeNext(at: start))
        XCTAssertEqual(w.restEndsAt, start.addingTimeInterval(20))
        XCTAssertEqual(w.next, .init(exercise: 0, set: 1))
    }

    func testDoubleTapIsIgnoredButEarlyCompleteWorks() {
        var w = makeWorkout()
        w.completeNext(at: start)
        XCTAssertFalse(w.completeNext(at: start.addingTimeInterval(1)))
        XCTAssertEqual(w.completedSets, 1)
        XCTAssertTrue(w.completeNext(at: start.addingTimeInterval(5)))
        XCTAssertEqual(w.completedSets, 2)
        XCTAssertEqual(w.restEndsAt, start.addingTimeInterval(25))
    }

    func testMovesToNextExerciseThenFinishesWithoutRest() {
        var w = makeWorkout()
        w.completeNext(at: start)
        w.completeNext(at: start.addingTimeInterval(20))
        XCTAssertEqual(w.next, .init(exercise: 1, set: 0))
        w.completeNext(at: start.addingTimeInterval(41))
        XCTAssertNil(w.next)
        XCTAssertNil(w.restEndsAt)
        XCTAssertEqual(w.completedSets, 3)
    }

    /// 자유 운동은 운동이 없어도 시작하고 쉴 수 있으며, 마지막 세트 뒤에도 쉰다.
    func testFreeWorkoutRestsWithoutExercisesAndAfterLastSet() throws {
        var w = Workout.free()
        XCTAssertFalse(w.isWaiting)
        w.run(at: start)
        XCTAssertTrue(w.isWaiting)
        w.startRest(seconds: 90, at: start)
        XCTAssertTrue(w.isResting(at: start.addingTimeInterval(60)))
        XCTAssertNil(w.log(at: start))
        w.exercises.append(Exercise(name: "벤치프레스", restSeconds: 20, sets: [.init(kg: 70, reps: 10)]))
        XCTAssertFalse(w.isWaiting)
        w = try JSONDecoder().decode(Workout.self, from: JSONEncoder().encode(w))
        XCTAssertTrue(w.completeNext(at: start.addingTimeInterval(100)))
        XCTAssertEqual(w.restEndsAt, start.addingTimeInterval(120))
        XCTAssertTrue(w.isWaiting)
        w.removeExercise(w.exercises[0].id)
        XCTAssertEqual(w.restEndsAt, start.addingTimeInterval(120))

        var planned = makeWorkout()
        planned.run(at: start)
        while planned.next != nil { planned.complete(planned.next!, at: start) }
        XCTAssertFalse(planned.isWaiting)
    }

    /// 기록 이름은 완료한 종목의 부위로 짓고, 자유 운동이 아니면 그대로 둔다.
    func testFreeWorkoutIsNamedAfterCompletedParts() {
        let library = Library()
        var w = Workout.free()
        w.run(at: start)
        XCTAssertEqual(library.recordName(for: w), "자유 운동")
        w.exercises = ["벤치프레스", "랫풀다운", "스쿼트"].map(library.newExercise)
        w.complete(.init(exercise: 0, set: 0), at: start)
        w.complete(.init(exercise: 1, set: 0), at: start)
        XCTAssertEqual(library.recordName(for: w), "가슴 · 등")
        w.isFree = nil
        XCTAssertEqual(library.recordName(for: w), "자유 운동")
    }

    func testStaysOnExerciseBeingWorkedOn() {
        var w = makeWorkout()
        w.exercises[1].sets.append(.init(kg: 14, reps: 10))
        w.complete(.init(exercise: 1, set: 0), at: start)
        XCTAssertEqual(w.next, .init(exercise: 1, set: 1))
    }

    func testAdjustAndSkipRest() {
        var w = makeWorkout()
        w.completeNext(at: start)
        w.adjustRest(by: 10, at: start)
        XCTAssertEqual(w.restEndsAt, start.addingTimeInterval(30))
        w.adjustRest(by: -10, at: start.addingTimeInterval(25))
        XCTAssertNil(w.restEndsAt)
    }

    func testBeepDelays() {
        let all = RestBeeps.delays(until: start.addingTimeInterval(20), from: start)
        XCTAssertEqual(all.map(\.mark), [10, 3, 2, 1])
        XCTAssertEqual(all.map(\.delay), [10, 17, 18, 19])
        XCTAssertEqual(RestBeeps.delays(until: start.addingTimeInterval(5), from: start).map(\.mark), [3, 2, 1])
    }

    func testSurvivesSaveAndLoad() throws {
        var w = makeWorkout()
        w.completeNext(at: start)
        XCTAssertEqual(try JSONDecoder().decode(Workout.self, from: JSONEncoder().encode(w)), w)
    }

    func testClockPausesAndResumes() {
        var w = makeWorkout()
        w.run(at: start)
        w.pause(at: start.addingTimeInterval(60))
        XCTAssertEqual(w.elapsed(at: start.addingTimeInterval(500)), 60)
        XCTAssertNil(w.idle(at: start.addingTimeInterval(500)))
        w.run(at: start.addingTimeInterval(500))
        XCTAssertEqual(w.elapsed(at: start.addingTimeInterval(530)), 90)
        XCTAssertEqual(w.clockStart, start.addingTimeInterval(440))
        XCTAssertEqual(w.startedAt, start)
    }

    func testLogKeepsOnlyDoneSetsAndCanEndAtLastSet() throws {
        var w = makeWorkout()
        w.run(at: start)
        XCTAssertNil(w.log(at: start))
        w.complete(.init(exercise: 0, set: 0), at: start.addingTimeInterval(120))
        let late = start.addingTimeInterval(4000)
        XCTAssertEqual(w.idle(at: late), 3880)
        let log = try XCTUnwrap(w.log(at: late, useLastActivity: true))
        XCTAssertEqual(log.seconds, 120)
        XCTAssertEqual(log.date, start)
        XCTAssertEqual(log.setCount, 1)
        XCTAssertEqual(log.volume, 700)
        XCTAssertEqual(w.log(at: late)?.seconds, 4000)
    }

    func testRemovingExerciseKeepsCurrentOne() {
        var w = makeWorkout()
        w.exercises[1].sets.append(.init(kg: 14, reps: 10))
        w.complete(.init(exercise: 1, set: 0), at: start)
        w.exercises.remove(at: 0)
        XCTAssertEqual(w.next, .init(exercise: 0, set: 1))
    }
}

final class KeypadTests: XCTestCase {
    func type(_ keys: [NumberEntry.Key], from value: Double = 70, decimal: Bool = true) -> String {
        var entry = NumberEntry(value, allowsDecimal: decimal)
        keys.forEach { entry.press($0) }
        return entry.text
    }

    func testTyping() {
        XCTAssertEqual(type([.digit(8), .digit(5)]), "85")
        XCTAssertEqual(type([.digit(7), .digit(2), .dot, .digit(5), .dot]), "72.5")
        XCTAssertEqual(type([.dot, .digit(5)]), "0.5")
        XCTAssertEqual(type([.dot], decimal: false), "70")
        XCTAssertEqual(type([.delete]), "7")
        XCTAssertEqual(type([.delete, .delete, .delete, .digit(0), .digit(9)]), "9")
        XCTAssertEqual(type([.add(5), .add(-1)], from: 72.5), "76.5")
        XCTAssertEqual(type([.add(-5)], from: 3), "0")
        XCTAssertEqual(type(Array(repeating: .digit(9), count: 9)), "999999")
    }

    func testMoving() {
        var w = Workout(name: "", exercises: [
            Exercise(name: "A", sets: [.init(kg: 1, reps: 1)]), Exercise(name: "B", sets: [.init(kg: 2, reps: 2)]),
        ])
        let first = SetField(.init(exercise: 0, set: 0), .kg)
        XCTAssertNil(w.field(from: first, by: -1))
        XCTAssertEqual(w.field(from: first, by: 2), SetField(.init(exercise: 1, set: 0), .kg))
        XCTAssertNil(w.field(from: first, by: 4))
        XCTAssertEqual(w.fieldVertically(from: first, by: 1), SetField(.init(exercise: 1, set: 0), .kg))
        XCTAssertEqual(w.fieldVertically(from: first, by: -1), first)
        w.setValue(72.5, of: first)
        XCTAssertEqual(w.value(of: first), 72.5)
    }
}

final class LibraryTests: XCTestCase {
    var calendar: Calendar {
        var c = Calendar(identifier: .gregorian)
        c.timeZone = TimeZone(identifier: "Asia/Seoul")!
        return c
    }

    func day(_ d: Int, month: Int = 12) -> Date {
        calendar.date(from: DateComponents(year: 2026, month: month, day: d, hour: 20))!
    }

    func log(_ date: Date, _ name: String, kg: Double) -> WorkoutLog {
        WorkoutLog(date: date, name: "시험", seconds: 3600,
                   exercises: [.init(name: name, sets: [.init(kg: kg, reps: 10, done: true)])])
    }

    func testNewExerciseUsesMostRecentRecord() {
        var library = Library()
        library.logs = [log(day(20), "벤치프레스", kg: 80), log(day(10), "벤치프레스", kg: 60)]
        library.restSeconds["벤치프레스"] = 120
        let exercise = library.newExercise("벤치프레스")
        XCTAssertEqual(exercise.sets, [.init(kg: 80, reps: 10)])
        XCTAssertEqual(exercise.restSeconds, 120)
        XCTAssertEqual(library.newExercise("스쿼트").sets.count, 1)
    }

    func testBackupRoundTrip() throws {
        var library = Library()
        library.logs = [log(day(20), "벤치프레스", kg: 72.5)]
        library.customExercises = [.init(name: "케이블 킥백", part: .legs)]
        XCTAssertEqual(try Library.decoded(from: library.encoded()), library)
        XCTAssertThrowsError(try Library.decoded(from: Data("{}".utf8)))
    }

    func testMonthAndParts() {
        var library = Library()
        library.logs = [log(day(1), "스쿼트", kg: 90), log(day(30, month: 11), "스쿼트", kg: 60), log(day(2), "없는 운동", kg: 1)]
        let stats = Stats(library, calendar: calendar)
        XCTAssertEqual(stats.logs(inMonthOf: day(15)).count, 2)
        XCTAssertEqual(stats.setsByPart(inMonthOf: day(15)).map(\.part), [.legs, .other])
        XCTAssertEqual(stats.oneRepMaxes(of: "스쿼트").map(\.oneRepMax), [80, 120])
        // 2026-12-01은 화요일이라 앞에 두 칸이 빈다
        XCTAssertEqual(stats.monthGrid(of: day(15)).prefix(3).map { $0 == nil }, [true, true, false])
        XCTAssertEqual(stats.monthGrid(of: day(15)).count, 33)
    }

    func testFormats() {
        XCTAssertEqual(formatVolume(8910), "8,910kg")
        XCTAssertEqual(formatVolume(1234567), "1,234,567kg")
        XCTAssertEqual(formatVolume(0), "0kg")
        XCTAssertEqual(formatClock(90), "1:30")
        XCTAssertEqual(formatClock(3661), "1:01:01")
        XCTAssertEqual(formatDuration(3900), "1시간 5분")
    }
}

final class GoogleOAuthTests: XCTestCase {
    let oauth = GoogleOAuth(clientID: "123-abc.apps.googleusercontent.com")!

    func testRejectsWrongClientID() {
        XCTAssertNil(GoogleOAuth(clientID: ""))
        XCTAssertNil(GoogleOAuth(clientID: ".apps.googleusercontent.com"))
        XCTAssertNil(GoogleOAuth(clientID: "AIzaSomething"))
    }

    func testSignInURL() throws {
        let url = oauth.signInURL(challenge: "ch-al_1", state: "st")
        let items = try XCTUnwrap(URLComponents(url: url, resolvingAgainstBaseURL: false)?.queryItems)
        let values = Dictionary(uniqueKeysWithValues: items.map { ($0.name, $0.value) })
        XCTAssertEqual(values["redirect_uri"], "com.googleusercontent.apps.123-abc:/oauth2redirect")
        XCTAssertEqual(values["scope"], GoogleOAuth.scope)
        XCTAssertEqual(values["code_challenge"], "ch-al_1")
    }

    func testCallbackChecksState() {
        let url = URL(string: "com.googleusercontent.apps.123-abc:/oauth2redirect?state=st&code=4%2F0Ab")!
        XCTAssertEqual(oauth.code(from: url, state: "st"), "4/0Ab")
        XCTAssertNil(oauth.code(from: url, state: "other"))
    }

    func testFormEscapes() {
        XCTAssertEqual(GoogleOAuth.form([("a", "4/0+b&c=d"), ("k", "가")]), "a=4%2F0%2Bb%26c%3Dd&k=%EA%B0%80")
    }
}

final class FeatureTests: XCTestCase {
    let day = Date(timeIntervalSince1970: 1_800_000_000)

    func log(_ offset: Double, _ kg: Double, _ reps: Int) -> WorkoutLog {
        WorkoutLog(date: day.addingTimeInterval(offset * 86400), name: "가슴", seconds: 60,
                   exercises: [LoggedExercise(name: "벤치프레스", sets: [WorkoutSet(kg: kg, reps: reps, done: true)])])
    }

    func testMemoSurvivesBackupAndOldFilesStillOpen() throws {
        var library = Library()
        XCTAssertNil(library.memos)
        let old = try library.encoded()
        XCTAssertNoThrow(try Library.decoded(from: old))
        library.setMemo("  의자 4칸 ", for: "벤치프레스")
        XCTAssertEqual(try Library.decoded(from: library.encoded()).memo(for: "벤치프레스"), "의자 4칸")
        library.setMemo(" ", for: "벤치프레스")
        XCTAssertEqual(library.memo(for: "벤치프레스"), "")
    }

    func testRepeatingKeepsWeightsUnchecked() {
        let workout = Library().newWorkout(repeating: log(0, 70, 8))
        XCTAssertEqual(workout.exercises.map(\.name), ["벤치프레스"])
        XCTAssertEqual(workout.exercises[0].sets, [WorkoutSet(kg: 70, reps: 8)])
        XCTAssertFalse(workout.isStarted)
    }

    func testRecordsCompareOnlyWithEarlierLogs() {
        var library = Library()
        let first = log(0, 60, 10), better = log(1, 65, 10), later = log(2, 100, 10)
        library.logs = [first, better, later]
        XCTAssertEqual(library.records(in: first), [])
        XCTAssertEqual(library.records(in: better).map(\.kind), [.weight, .oneRepMax])
    }

    func testRemoveSetKeepsOthersAndIgnoresMissing() {
        var workout = Workout(name: "a", exercises: [
            Exercise(name: "스쿼트", restSeconds: 60, sets: [.init(kg: 60, reps: 10), .init(kg: 70, reps: 8), .init(kg: 80, reps: 5)])
        ])
        XCTAssertEqual(workout.exercises[0].sets.plannedVolume, 1560)
        XCTAssertEqual(workout.exercises[0].sets.volume, 0)
        workout.removeSet(.init(exercise: 0, set: 1))
        workout.removeSet(.init(exercise: 0, set: 2))
        workout.removeSet(.init(exercise: 0, set: -1))
        XCTAssertEqual(workout.exercises[0].sets.map(\.kg), [60, 80])
    }

    func testReplacingExerciseKeepsCompletedSets() {
        var workout = Library().newWorkout(name: "a", exercises: ["스쿼트", "런지"])
        workout.replaceExercise(workout.exercises[0].id, with: Library().newExercise("레그프레스"))
        XCTAssertEqual(workout.exercises.map(\.name), ["레그프레스", "런지"])
        workout.exercises[0].sets = [.init(kg: 100, reps: 10, done: true), .init(kg: 100, reps: 8)]
        workout.replaceExercise(workout.exercises[0].id, with: Library().newExercise("핵 스쿼트"))
        XCTAssertEqual(workout.exercises.map(\.name), ["레그프레스", "핵 스쿼트", "런지"])
        XCTAssertEqual(workout.exercises[0].sets.map(\.done), [true])
    }

    func testReplacingCurrentExerciseContinuesWithNewOne() {
        // 첫 종목을 건너뛰고 둘째 종목을 하다가 바꾸면, 다음 세트는 건너뛴 종목이 아니라 새 종목이다.
        for done in [1, 0] {
            var workout = Library().newWorkout(name: "a", exercises: ["스쿼트", "런지", "레그 컬"])
            workout.exercises[1].sets = [.init(kg: 20, reps: 10), .init(kg: 20, reps: 10)]
            workout.complete(.init(exercise: 1, set: 0), at: Date())
            if done == 0 { workout.undo(.init(exercise: 1, set: 0)) }
            XCTAssertEqual(workout.next, .init(exercise: 1, set: done))
            workout.replaceExercise(workout.exercises[1].id, with: Library().newExercise("레그프레스"))
            XCTAssertEqual(workout.next.map { workout.exercises[$0.exercise].name }, "레그프레스")
        }
    }

    func testPlanNameUsesBodyParts() {
        let library = Library()
        XCTAssertEqual(library.planName(for: ["벤치프레스", "덤벨 플라이", "바벨 컬"]), "가슴 · 팔")
        XCTAssertEqual(library.planName(for: ["벤치프레스", "스쿼트", "바벨 컬", "크런치"]), "전신")
        XCTAssertEqual(library.planName(for: library.routines[1].exercises), "등 · 이두")
    }

    func testMoveExercise() {
        var workout = Library().newWorkout(name: "a", exercises: ["스쿼트", "런지"])
        workout.exercises.moveItem(from: 0, to: 1)
        XCTAssertEqual(workout.exercises.map(\.name), ["런지", "스쿼트"])
        workout.exercises.moveItem(from: 0, to: 2)
        XCTAssertEqual(workout.exercises.map(\.name), ["런지", "스쿼트"])
    }
}

final class CatalogTests: XCTestCase {
    func testEveryBuiltInExerciseHasAPicture() {
        XCTAssertEqual(CatalogExercise.builtInNames.count, CatalogExercise.builtIn.count)
        XCTAssertGreaterThan(CatalogExercise.builtIn.count, 80)
        for exercise in CatalogExercise.builtIn {
            XCTAssertNotNil(CatalogExercise.pictureNames(for: exercise.name), exercise.name)
        }
        XCTAssertNil(CatalogExercise.pictureNames(for: "내가 만든 운동"))
        XCTAssertNotNil(CatalogExercise.pictureNames(for: "스쿼트")?.start)
        XCTAssertNil(CatalogExercise.pictureNames(for: "플랭크")!.start)
    }

    func testCustomExerciseWithBuiltInNameAppearsOnce() {
        var library = Library()
        library.customExercises = [CatalogExercise(name: "고블릿 스쿼트", part: .other), CatalogExercise(name: "내 운동", part: .arms)]
        XCTAssertEqual(library.catalog.filter { $0.name == "고블릿 스쿼트" }.count, 1)
        XCTAssertEqual(library.part(of: "내 운동"), .arms)
    }
}

final class ReorderTests: XCTestCase {
    func testMovingShiftsOthers() {
        var items = ["가", "나", "다", "라"]
        items.moveItem(from: 0, to: 2)
        XCTAssertEqual(items, ["나", "다", "가", "라"])
        items.moveItem(from: 3, to: 0)
        XCTAssertEqual(items, ["라", "나", "다", "가"])
    }

    func testLayoutFollowsFingerAndMatchesMove() {
        let layout = ReorderLayout(count: 4, from: 1, touch: 300, height: 600)
        XCTAssertEqual(layout.target(at: 300), 1)
        XCTAssertEqual(layout.target(at: 360), 2)
        XCTAssertEqual(layout.target(at: -50), 0)
        XCTAssertEqual(layout.target(at: 9999), 3)
        for from in 0..<4 {
            for to in 0..<4 {
                var items = [0, 1, 2, 3]
                items.moveItem(from: from, to: to)
                XCTAssertEqual((0..<4).map { ReorderLayout.slot(of: $0, moving: from, to: to) }, (0..<4).map { items.firstIndex(of: $0)! })
            }
        }
    }

    /// 어디를 눌러도 누른 줄이 손가락 아래에 있어, 그대로 놓으면 순서가 바뀌지 않는다.
    func testLayoutStartsUnderFinger() {
        for count in [2, 4, 14] {
            for from in 0..<count {
                for touch in [5.0, 300, 590] {
                    XCTAssertEqual(ReorderLayout(count: count, from: from, touch: touch, height: 600).target(at: touch), from)
                }
            }
        }
    }

    /// 14개 중 7번째를 잡고 끝에 대고 있으면 목록이 움직여 어느 자리에나 놓을 수 있다.
    func testLayoutScrollsAtEdges() {
        var layout = ReorderLayout(count: 14, from: 6, touch: 300, height: 500)
        XCTAssertTrue(layout.hidesTop && layout.hidesBottom)
        let start = layout
        layout.scroll(touch: 300, seconds: 1)
        XCTAssertEqual(layout, start, "가운데에서는 움직이지 않는다")
        layout.scroll(touch: 430, seconds: 0.1)
        let slow = layout.offset - start.offset
        layout = start
        layout.scroll(touch: 490, seconds: 0.1)
        XCTAssertGreaterThan(layout.offset - start.offset, slow)
        for _ in 0..<200 { layout.scroll(touch: 490, seconds: 1.0 / 60) }
        XCTAssertFalse(layout.hidesBottom)
        XCTAssertEqual(layout.offset, 14 * 60 - 500)
        XCTAssertEqual(layout.target(at: 490), 13)
        XCTAssertEqual(layout.target(at: 410), 12)
        for _ in 0..<200 { layout.scroll(touch: -20, seconds: 1.0 / 60) }
        XCTAssertEqual(layout.offset, 0)
        XCTAssertEqual(layout.target(at: 10), 0)
    }

    func testLayoutOfShortListShowsAllRows() {
        var layout = ReorderLayout(count: 4, from: 0, touch: 590, height: 600)
        for _ in 0..<200 { layout.scroll(touch: 590, seconds: 1.0 / 60) }
        XCTAssertEqual(layout.offset, 0)
        XCTAssertEqual(layout.target(at: 590), 3)
        // 화면 크기를 아직 모르면 높이가 0일 수 있다.
        layout = ReorderLayout(count: 4, from: 0, touch: 130, height: 0)
        layout.scroll(touch: 130, seconds: 1)
        XCTAssertEqual(layout.target(at: 130), 0)
    }
}

final class MonthReportTests: XCTestCase {
    private var calendar: Calendar = {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(identifier: "Asia/Seoul")!
        return calendar
    }()

    private func day(_ month: Int, _ day: Int, hour: Int = 10) -> Date {
        calendar.date(from: DateComponents(year: 2026, month: month, day: day, hour: hour))!
    }

    private func log(_ date: Date, _ name: String, kg: Double, sets: Int = 1) -> WorkoutLog {
        WorkoutLog(date: date, name: "운동", seconds: 600, exercises: [
            LoggedExercise(name: name, sets: Array(repeating: WorkoutSet(kg: kg, reps: 10, done: true), count: sets))
        ])
    }

    func testReportComparesWithPreviousMonthAndKeepsBestRecord() {
        var library = Library()
        library.logs = [log(day(12, 20), "스쿼트", kg: 110), log(day(11, 5), "스쿼트", kg: 90),
                        log(day(12, 3), "스쿼트", kg: 100, sets: 2), log(day(12, 4), "벤치프레스", kg: 50)]
        let report = Stats(library, calendar: calendar).report(forMonthOf: day(12, 15))
        XCTAssertEqual(report.totals.workouts, 3)
        XCTAssertEqual(report.totals.sets, 4)
        XCTAssertEqual(report.totals.volume, 3600)
        XCTAssertEqual(report.totals.seconds, 1800)
        XCTAssertEqual(report.previous.workouts, 1)
        XCTAssertEqual(report.topExercises.map(\.name), ["스쿼트", "벤치프레스"])
        XCTAssertEqual(report.records.filter { $0.kind == .weight }.map(\.value), [110])
        XCTAssertNil(report.weight)
    }

    func testWeightReplacesSameDayAndReportsChange() {
        var library = Library()
        library.setBody(BodyRecord(date: day(12, 10), kg: 73), calendar: calendar)
        library.setBody(BodyRecord(date: day(11, 28), kg: 74), calendar: calendar)
        library.setBody(BodyRecord(date: day(12, 10, hour: 20), kg: 72), calendar: calendar)
        XCTAssertEqual(library.bodies.map(\.kg), [74, 72])
        let stats = Stats(library, calendar: calendar)
        XCTAssertEqual(stats.report(forMonthOf: day(12, 1)).weight?.start, 74)
        XCTAssertEqual(stats.report(forMonthOf: day(12, 1)).weight?.end, 72)
        XCTAssertEqual(stats.report(forMonthOf: day(11, 1)).weight?.start, 74)
        library.removeBody(library.bodies[0])
        XCTAssertEqual(library.bodies.map(\.kg), [72])
    }

    func testWeightsSurviveBackupAndOldBackupsStillOpen() throws {
        var library = Library()
        XCTAssertEqual(try Library.decoded(from: library.encoded()).bodies, [])
        library.setBody(BodyRecord(date: day(12, 1), kg: 72.5), calendar: calendar)
        XCTAssertEqual(try Library.decoded(from: library.encoded()).bodies, library.bodies)
    }

    func testParsingWeight() {
        XCTAssertEqual(BodyMetric.weight.parse("72.5"), 72.5)
        XCTAssertEqual(BodyMetric.weight.parse(" 72,46 "), 72.5)
        for bad in ["", "abc", "0", "725", "nan"] { XCTAssertNil(BodyMetric.weight.parse(bad), bad) }
    }
}

final class PlanTests: XCTestCase {
    private let calendar = Calendar.current
    private func day(_ day: Int, hour: Int = 9) -> Date {
        calendar.date(from: DateComponents(year: 2026, month: 12, day: day, hour: hour))!
    }

    func testPlanIsKeptPerDayAndReplaced() {
        var library = Library()
        library.setPlan(library.newWorkout(name: "등", exercises: ["데드리프트"]), on: day(24))
        library.setPlan(library.newWorkout(name: "가슴", exercises: ["벤치프레스"]), on: day(24, hour: 20))
        library.setPlan(library.newWorkout(name: "하체", exercises: ["스쿼트"]), on: day(25))
        XCTAssertEqual(library.plan(on: day(24))?.name, "가슴")
        XCTAssertNil(library.plan(on: day(23)))
        library.removePlan(on: day(24))
        XCTAssertNil(library.plan(on: day(24)))
        XCTAssertEqual(library.plan(on: day(25))?.name, "하체")
    }

    func testOpeningPlanKeepsSetsAndDate() {
        var library = Library()
        var workout = library.newWorkout(name: "가슴", exercises: ["벤치프레스"])
        workout.exercises[0].sets = [WorkoutSet(kg: 62.5, reps: 8), WorkoutSet(kg: 60, reps: 10)]
        library.setPlan(workout, on: day(24))
        var opened = library.newWorkout(from: library.plan(on: day(24))!)
        XCTAssertEqual(opened.exercises[0].sets, workout.exercises[0].sets)
        XCTAssertTrue(opened.isAhead(of: day(23, hour: 23)))
        XCTAssertFalse(opened.isAhead(of: day(24, hour: 0)))
        XCTAssertFalse(opened.isAhead(of: day(26)))
        opened.run(at: day(24))
        XCTAssertFalse(opened.isAhead(of: day(23)))
        XCTAssertFalse(library.newWorkout(name: "오늘", exercises: []).isAhead(of: day(23)))
    }

    func testPlansSurviveBackupAndOldBackupsStillOpen() throws {
        var library = Library()
        XCTAssertNil(try Library.decoded(from: library.encoded()).plans)
        library.setPlan(library.newWorkout(name: "등", exercises: ["데드리프트"]), on: day(24))
        XCTAssertEqual(try Library.decoded(from: library.encoded()).plans, library.plans)
    }
}

final class BodyTests: XCTestCase {
    private let calendar = Calendar.current
    private func day(_ month: Int, _ day: Int, hour: Int = 9) -> Date {
        calendar.date(from: DateComponents(year: 2026, month: month, day: day, hour: hour))!
    }

    func testLatestValuesAndChanges() {
        var library = Library()
        XCTAssertNil(library.latest(.weight))
        library.setBody(BodyRecord(date: day(11, 1), kg: 74, muscle: 33, fatPercent: 20))
        XCTAssertNil(library.latest(.muscle)?.change)
        library.setBody(BodyRecord(date: day(11, 10), kg: 73.5))
        library.setBody(BodyRecord(date: day(12, 1), kg: 73, muscle: 33.4, fatPercent: 18.5))
        XCTAssertEqual(library.latest(.weight)?.change, -0.5)
        XCTAssertEqual(library.latest(.muscle)?.value, 33.4)
        XCTAssertEqual(library.latest(.muscle)?.change, 0.4)
        XCTAssertEqual(library.latest(.fatMass)?.value, 13.5)
        XCTAssertNil(library.latest(.visceralFat))
    }

    func testSavingWeightAgainKeepsMeasurementsOfThatDay() {
        var library = Library()
        library.setBody(BodyRecord(date: day(12, 1), kg: 73, muscle: 33, fatPercent: 18))
        library.setBody(BodyRecord(date: day(12, 1, hour: 20), kg: 73.4, fatPercent: 18.2))
        XCTAssertEqual(library.bodies, [BodyRecord(date: day(12, 1, hour: 20), kg: 73.4, muscle: 33, fatPercent: 18.2)])
    }

    func testCheckDayCountsFromLastMeasurementNotWeight() {
        var library = Library()
        library.setBody(BodyRecord(date: day(12, 1), kg: 73))
        XCTAssertNil(library.bodyCheckDay())
        library.setBody(BodyRecord(date: day(12, 2, hour: 20), kg: 73, muscle: 33))
        library.setBody(BodyRecord(date: day(12, 9), kg: 72))
        library.bodyInterval = 7
        XCTAssertEqual(library.bodyCheckDay(), day(12, 9, hour: 0))
        XCTAssertEqual(library.nextBodyAlert(after: day(12, 3)), day(12, 9))
        XCTAssertEqual(library.nextBodyAlert(after: day(12, 9)), day(12, 16))
        XCTAssertEqual(library.nextBodyAlert(after: day(12, 24)), day(12, 30))
        library.bodyInterval = 0
        XCTAssertNil(library.nextBodyAlert(after: day(12, 3)))
    }

    func testOldWeightOnlyBackupOpens() throws {
        var library = Library()
        library.setBody(BodyRecord(date: day(12, 1), kg: 73))
        let old = String(decoding: try library.encoded(), as: UTF8.self)
        XCTAssertFalse(old.contains("muscle"))
        XCTAssertEqual(try Library.decoded(from: Data(old.utf8)).bodies, library.bodies)
        library.setBody(BodyRecord(date: day(12, 1), kg: 73, muscle: 33, fatPercent: 18, visceralFat: 6))
        library.bodyInterval = 14
        XCTAssertEqual(try Library.decoded(from: library.encoded()), library)
    }

    func testParsingRejectsOutOfRange() {
        XCTAssertEqual(BodyMetric.fatPercent.parse("18,25"), 18.3)
        XCTAssertNil(BodyMetric.fatPercent.parse("182"))
        XCTAssertNil(BodyMetric.visceralFat.parse("60"))
    }

    func testHeightAndBodyMassIndex() throws {
        XCTAssertEqual(parseBodyNumber("175,5", in: heightRange), 175.5)
        XCTAssertNil(parseBodyNumber("1.75", in: heightRange))
        XCTAssertEqual(bodyMassIndex(kg: 72.6, height: 175), 23.7)
        var library = Library()
        library.height = 175.5
        XCTAssertEqual(try Library.decoded(from: library.encoded()).height, 175.5)
    }

    func testWeeksRunSundayToSaturday() {
        let weeks = Weeks()
        let index = weeks.index(of: day(12, 24))
        XCTAssertEqual(weeks.days(in: index).map { calendar.component(.day, from: $0) }, [20, 21, 22, 23, 24, 25, 26])
        XCTAssertEqual(weeks.index(of: day(12, 20, hour: 0)), index)
        XCTAssertEqual(weeks.index(of: day(12, 26, hour: 23)), index)
        XCTAssertEqual(weeks.index(of: day(12, 27, hour: 0)), index + 1)
        XCTAssertEqual(weeks.move(day(12, 24), to: index - 2), day(12, 10))
        let old = calendar.date(from: DateComponents(year: 2001, month: 1, day: 6))!
        XCTAssertEqual(weeks.index(of: old), -1)
    }

    func testRecordsAreGroupedByExercise() {
        let groups = [
            PersonalRecord(exercise: "스쿼트", kind: .oneRepMax, value: 120),
            PersonalRecord(exercise: "벤치프레스", kind: .oneRepMax, value: 90),
            PersonalRecord(exercise: "스쿼트", kind: .weight, value: 100),
        ].byExercise
        XCTAssertEqual(groups.map(\.exercise), ["스쿼트", "벤치프레스"])
        XCTAssertEqual(groups[0].records.map(\.value), [100, 120])
        XCTAssertEqual(groups[1].records.map(\.value), [90])
    }
}

final class RepeatTests: XCTestCase {
    private let calendar = Calendar.current
    /// 2026년 12월 24일은 목요일
    private func day(_ day: Int, hour: Int = 9) -> Date {
        calendar.date(from: DateComponents(year: 2026, month: 12, day: day, hour: hour))!
    }
    private func log(_ day: Int, _ exercises: [String: Int]) -> WorkoutLog {
        WorkoutLog(date: self.day(day), name: "운동", seconds: 60, exercises: exercises.sorted { $0.key < $1.key }.map {
            LoggedExercise(name: $0.key, sets: Array(repeating: WorkoutSet(kg: 50, reps: 10, done: true), count: $0.value))
        })
    }

    func testWeekdayBelongsToOneRoutine() {
        var library = Library()
        let (chest, back) = (library.routines[0].id, library.routines[1].id)
        library.toggleWeekday(5, for: chest)
        library.toggleWeekday(2, for: chest)
        XCTAssertEqual(library.routines[0].weekdays, [2, 5])
        library.toggleWeekday(5, for: back)
        XCTAssertEqual(library.routines[0].weekdays, [2])
        XCTAssertEqual(library.routines[1].weekdays, [5])
        library.toggleWeekday(5, for: back)
        XCTAssertNil(library.routines[1].weekdays)
    }

    func testRepeatShowsFromTodayWithLastWeights() {
        var library = Library()
        library.logs = [log(17, ["스쿼트": 3])]
        library.toggleWeekday(5, for: library.routines[2].id)
        let today = library.scheduled(on: day(24), now: day(24, hour: 20))
        XCTAssertEqual(today?.plan.name, "하체 · 어깨")
        XCTAssertEqual(today?.isRepeat, true)
        XCTAssertEqual(today?.plan.exercises[0].sets, Array(repeating: WorkoutSet(kg: 50, reps: 10), count: 3))
        XCTAssertNotNil(library.scheduled(on: day(31), now: day(24)))
        XCTAssertNil(library.scheduled(on: day(25), now: day(24)))
        XCTAssertNil(library.scheduled(on: day(10), now: day(24)), "지난 날에는 보이지 않는다")
    }

    func testChangingRoutineOnlyAffectsThatDay() {
        var library = Library()
        library.toggleWeekday(5, for: library.routines[2].id)
        library.changePlan(to: library.routines[1], on: day(24))
        XCTAssertEqual(library.scheduled(on: day(24), now: day(23))?.plan.name, "등 · 이두")
        XCTAssertEqual(library.scheduled(on: day(24), now: day(23))?.isRepeat, false)
        XCTAssertEqual(library.repeating(on: day(24), now: day(23))?.plan.name, "하체 · 어깨")
        XCTAssertEqual(library.scheduled(on: day(31), now: day(23))?.plan.name, "하체 · 어깨", "다음 주는 그대로다")
        XCTAssertEqual(library.routines[2].weekdays, [5])
        library.changePlan(to: library.routines[0], on: day(24))
        XCTAssertEqual(library.plans?.count, 1, "또 바꿔도 하루에 하나다")
        library.removePlan(on: day(24))
        XCTAssertEqual(library.scheduled(on: day(24), now: day(23))?.plan.name, "하체 · 어깨", "지우면 매주 하는 루틴으로 돌아온다")
        library.skipRepeat(on: day(24), now: day(23))
        library.changePlan(to: library.routines[1], on: day(24))
        XCTAssertEqual(library.scheduled(on: day(24), now: day(23))?.plan.name, "등 · 이두", "쉬기로 한 날에도 넣을 수 있다")
        XCTAssertNil(library.repeating(on: day(24), now: day(23)))
    }

    func testPlanWorkoutAndSkipComeBeforeRepeat() {
        var library = Library()
        library.toggleWeekday(5, for: library.routines[2].id)
        library.setPlan(library.newWorkout(name: "등", exercises: ["데드리프트"]), on: day(24))
        XCTAssertEqual(library.scheduled(on: day(24), now: day(24))?.plan.name, "등")
        library.removePlan(on: day(24))
        library.skipRepeat(on: day(24, hour: 15), now: day(24))
        XCTAssertNil(library.scheduled(on: day(24), now: day(24)))
        XCTAssertNotNil(library.scheduled(on: day(31), now: day(24)), "다음 주에는 다시 보인다")
        library.skipRepeat(on: day(31), now: day(27))
        XCTAssertEqual(library.skippedDays, [day(31, hour: 0)])
        library.skippedDays = nil
        library.logs = [log(24, ["스쿼트": 1])]
        XCTAssertNil(library.scheduled(on: day(24), now: day(24)), "운동한 날에는 다시 권하지 않는다")
    }

    func testShortNames() {
        let library = Library()
        XCTAssertEqual(library.shortName(for: library.routines[2].exercises), "하체")
        XCTAssertEqual(library.shortName(for: ["스쿼트", "벤치프레스", "바벨 로우", "바벨 컬"]), "전신")
        XCTAssertEqual(library.shortName(for: []), "")
    }

    func testPartStatusCountsSevenDaysIncludingToday() {
        var library = Library()
        library.logs = [log(18, ["벤치프레스": 3]), log(17, ["스쿼트": 4]), log(23, ["바벨 로우": 5]), log(24, ["벤치프레스": 1])]
        let stats = Stats(library)
        let status = stats.partStatus(at: day(24, hour: 1))
        XCTAssertEqual(status.map(\.part), [.back, .chest, .legs, .shoulders, .arms, .core])
        XCTAssertEqual(status.map(\.sets), [5, 4, 0, 0, 0, 0])
        XCTAssertEqual(status.map(\.days), [1, 0, 7, nil, nil, nil])
        XCTAssertEqual(status.filter(\.isOverdue).map(\.part), [.legs])
        XCTAssertEqual(stats.restedParts(at: day(24)).map(\.part), [.legs])
        XCTAssertEqual(stats.suggestedRoutine(at: day(24))?.name, "하체 · 어깨")
        XCTAssertNil(Stats(Library()).suggestedRoutine(at: day(24)))
    }

    func testRepeatSurvivesBackupAndOldBackupsStillOpen() throws {
        var library = Library()
        XCTAssertFalse(String(decoding: try library.encoded(), as: UTF8.self).contains("weekdays"))
        library.toggleWeekday(5, for: library.routines[0].id)
        library.skipRepeat(on: day(24), now: day(24))
        XCTAssertEqual(try Library.decoded(from: library.encoded()), library)
    }

    func testCustomExerciseIcon() throws {
        var library = Library()
        library.customExercises = [CatalogExercise(name: "킥백", part: .legs), CatalogExercise(name: "로프", part: .arms, icon: "rope")]
        XCTAssertNil(library.icon(for: "킥백"))
        XCTAssertFalse(library.isCustom("벤치프레스"))
        library.updateCustomExercise("킥백", to: CatalogExercise(name: "킥백", part: .legs, icon: "cable"))
        XCTAssertEqual(try Library.decoded(from: library.encoded()).customExercises.map(\.icon), ["cable", "rope"])
        let old = #"{"name":"킥백","part":"하체"}"#
        XCTAssertNil(try JSONDecoder().decode(CatalogExercise.self, from: Data(old.utf8)).icon)
    }

    func testStepStopsAtZero() {
        var workout = Workout(name: "", exercises: [Exercise(name: "스쿼트", sets: [WorkoutSet(kg: 2, reps: 1)])])
        let position = Workout.Position(exercise: 0, set: 0)
        workout.step(SetField(position, .kg), by: -2.5)
        workout.step(SetField(position, .reps), by: 1)
        XCTAssertEqual(workout.exercises[0].sets[0], WorkoutSet(kg: 0, reps: 2))
    }

    func testComposition() {
        var library = Library()
        library.setBody(BodyRecord(date: day(1), kg: 72.6, muscle: 34, fatPercent: 18.6))
        library.setBody(BodyRecord(date: day(2), kg: 72))
        XCTAssertEqual(library.composition?.fat, 13.5)
        XCTAssertEqual(library.composition?.rest, 25.1)
    }
}
