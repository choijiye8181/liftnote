import XCTest
@testable import WorkoutCore

final class OpenedTests: XCTestCase {
    private let start = Date(timeIntervalSince1970: 1_000_000)

    private func makeWorkout() -> Workout {
        Workout(name: "시험", exercises: [
            Exercise(name: "벤치프레스", restSeconds: 20, sets: [.init(kg: 70, reps: 10), .init(kg: 70, reps: 9)]),
            Exercise(name: "덤벨 플라이", restSeconds: 30, sets: [.init(kg: 14, reps: 12)]),
        ])
    }

    private func threeExercises() -> (Workout, [UUID]) {
        var w = makeWorkout()
        w.exercises.append(Exercise(name: "스쿼트", sets: [.init(kg: 80, reps: 5)]))
        return (w, w.exercises.map(\.id))
    }

    func testOpeningKeepsOthersOpen() {
        var (w, id) = threeExercises()
        XCTAssertEqual(w.openIDs, [id[0]])
        w.setOpen(id[2], true)
        XCTAssertEqual(w.openIDs, [id[0], id[2]])
        w.setOpen(id[0], false)
        w.setOpen(id[2], false)
        XCTAssertEqual(w.openIDs, [], "모두 접을 수 있다")
        w.complete(.init(exercise: 0, set: 0), at: start)
        XCTAssertEqual(w.openIDs, [], "종목이 남았으면 접은 채로 둔다")
    }

    func testFinishingClosesOnlyThatExerciseAndOpensNext() {
        var (w, id) = threeExercises()
        w.setOpen(id[2], true)
        w.complete(.init(exercise: 0, set: 0), at: start)
        XCTAssertEqual(w.openIDs, [id[0], id[2]])
        w.complete(.init(exercise: 0, set: 1), at: start)
        XCTAssertEqual(w.openIDs, [id[1], id[2]])
        // 순서를 건너뛰어 마쳐도 같다.
        w.complete(.init(exercise: 2, set: 0), at: start)
        XCTAssertEqual(w.openIDs, [id[1]])
        w.complete(.init(exercise: 1, set: 0), at: start)
        XCTAssertEqual(w.openIDs, [id[1]], "마지막 종목은 접지 않는다")
    }

    func testCompletingOutsideKeepsThatExerciseOpen() throws {
        var (w, id) = threeExercises()
        w.completeOutside(at: start)
        XCTAssertEqual(w.openIDs, [id[0]])
        w.completeOutside(at: start.addingTimeInterval(10))
        XCTAssertEqual(w.openIDs, [id[0], id[1]], "다 마친 종목과 다음 종목")
        XCTAssertEqual(w.completedOutside, id[0])
        // 그사이 앱이 꺼졌다 켜져도 남는다.
        w = try JSONDecoder().decode(Workout.self, from: JSONEncoder().encode(w))
        XCTAssertEqual(w.openIDs, [id[0], id[1]])
        XCTAssertEqual(w.completedOutside, id[0])
        w.completeOutside(at: start.addingTimeInterval(20))
        XCTAssertEqual(w.openIDs, [id[1], id[2]], "앞서 마친 종목은 접는다")
        XCTAssertFalse(w.completeOutside(at: start.addingTimeInterval(21)), "두 번 눌린 것")
        XCTAssertEqual(w.completedOutside, id[1])
        w.complete(.init(exercise: 2, set: 0), at: start.addingTimeInterval(30))
        XCTAssertNil(w.completedOutside)
    }

    func testOpenedFollowsRemovingReplacingAndAdding() {
        var (w, id) = threeExercises()
        w.setOpen(id[0], true)
        w.removeExercise(id[0])
        XCTAssertEqual(w.openIDs, [id[1]], "펼친 종목을 지우면 다음 종목이 펼쳐진다")
        let new = Exercise(name: "딥스", sets: [.init(kg: 0, reps: 10)])
        w.replaceExercise(id[1], with: new)
        XCTAssertEqual(w.openIDs, [new.id])
        w.complete(.init(exercise: 0, set: 0), at: start)
        w.complete(.init(exercise: 1, set: 0), at: start)
        let added = Exercise(name: "런지", sets: [.init(kg: 0, reps: 10)])
        w.exercises.append(added)
        w.openAdded(added.id)
        XCTAssertEqual(w.openIDs, [added.id], "마친 종목은 접힌다")
    }

    func testEditingGoesOnAfterRemovingSet() {
        var w = makeWorkout()
        w.addSet(to: 0)
        func field(_ exercise: Int, _ set: Int) -> SetField { SetField(.init(exercise: exercise, set: set), .reps) }
        func after(_ f: SetField, _ exercise: Int, _ set: Int) -> SetField? { f.afterRemoving(.init(exercise: exercise, set: set), from: w) }
        XCTAssertEqual(after(field(0, 1), 0, 1), field(0, 1), "그 자리에 온 다음 세트")
        XCTAssertEqual(after(field(0, 2), 0, 2), field(0, 1), "마지막을 지우면 앞 세트")
        XCTAssertEqual(after(field(0, 2), 0, 0), field(0, 1), "고치던 세트를 따라간다")
        XCTAssertEqual(after(field(0, 0), 0, 2), field(0, 0))
        XCTAssertEqual(after(field(0, 1), 1, 0), field(0, 1), "다른 종목")
        XCTAssertNil(after(field(1, 0), 1, 0), "남는 세트가 없다")
    }

    // MARK: 다음 종목

    private func name(_ w: Workout) -> String? { w.next.map { "\(w.exercises[$0.exercise].name) \($0.set + 1)" } }

    /// 위 종목을 건너뛰고 마치면 아래 종목으로 가고, 맨 아래까지 마친 뒤에 건너뛴 종목으로 간다.
    func testFinishingGoesDownBeforeSkipped() {
        var (w, id) = threeExercises()
        w.complete(.init(exercise: 1, set: 0), at: start)
        XCTAssertEqual(name(w), "스쿼트 1")
        XCTAssertTrue(w.openIDs.contains(id[2]))
        w.complete(.init(exercise: 2, set: 0), at: start)
        XCTAssertEqual(name(w), "벤치프레스 1")
        XCTAssertTrue(w.openIDs.contains(id[0]))
    }

    func testAimingContinuesWithThatExercise() {
        var (w, id) = threeExercises()
        XCTAssertFalse(w.aim(at: id[2]), "시작하기 전에 숫자를 고친 종목부터 하게 되면 안 된다")
        w.run(at: start)
        w.complete(.init(exercise: 0, set: 1), at: start)
        XCTAssertEqual(name(w), "벤치프레스 1", "가장 앞의 안 한 세트")
        XCTAssertTrue(w.aim(at: id[2]))
        XCTAssertEqual(name(w), "스쿼트 1")
        XCTAssertFalse(w.aim(at: id[2]), "그대로면 바뀐 것이 없다")
        w.complete(.init(exercise: 1, set: 0), at: start)
        XCTAssertFalse(w.aim(at: id[1]), "다 마친 종목")
        XCTAssertEqual(name(w), "스쿼트 1")
        XCTAssertTrue(w.aim(at: id[0]))
        XCTAssertEqual(name(w), "벤치프레스 1")
    }

    func testAimingWaitsWhileHolding() {
        var w = Workout(name: "시험", exercises: [
            Exercise(name: "플랭크", sets: [.init(seconds: 60)], measure: .hold), Exercise(name: "스쿼트", sets: [.init(kg: 80, reps: 5)]),
        ])
        w.run(at: start)
        w.startHold(at: start)
        XCTAssertFalse(w.aim(at: w.exercises[1].id))
        XCTAssertNotNil(w.held)
    }

    func testRemovingCurrentGoesDown() {
        var (w, id) = threeExercises()
        w.run(at: start)
        w.aim(at: id[1])
        w.removeExercise(id[1])
        XCTAssertEqual(name(w), "스쿼트 1")
        w.removeExercise(id[2])
        XCTAssertEqual(name(w), "벤치프레스 1")
    }

    /// 휴식을 늘리고 줄여도 어느 종목의 휴식인지는 그대로다.
    func testRestRemembersItsExercise() {
        var (w, id) = threeExercises()
        w.complete(.init(exercise: 0, set: 0), at: start)
        XCTAssertEqual(w.restFor, id[0])
        w.adjustRest(by: 10, at: start)
        XCTAssertEqual(w.restFor, id[0])
        XCTAssertEqual(w.exercises[0].restSeconds, 20)
        w.complete(.init(exercise: 0, set: 1), at: start)
        XCTAssertEqual(w.restFor, id[0], "종목을 마친 뒤의 휴식도 마친 종목의 휴식")
        w.skipRest()
        XCTAssertNil(w.restFor)
        w.startRest(seconds: 90, at: start)
        XCTAssertNil(w.restFor)
    }
}
