import XCTest

/// 쓰는 순서대로 눌러 가며 화면마다 사진을 찍는다. 모양은 사람이 사진으로 확인한다.
/// 사진은 /tmp/tour에 남기고 `화면 둘러보기` 작업이 로그로 옮긴다.
final class TourTests: XCTestCase {
    private var app: XCUIApplication!
    private var count = 0
    /// 사진 이름 앞에 붙여 순서대로 놓이게 한다.
    private var prefix = ""

    private func launch(_ demo: String, prefix: String, _ extra: [String] = []) {
        self.prefix = prefix
        continueAfterFailure = true
        app = XCUIApplication()
        // 작업에서 고른 화면 모드와 폭. TEST_RUNNER_를 붙여 넘긴 값이 여기로 온다.
        let options = ProcessInfo.processInfo.environment
        app.launchArguments = ["-demo", demo, "-appearance", options["TOUR_APPEARANCE"] ?? "어둡게", "-narrow", options["TOUR_NARROW"] ?? "NO",
                               "-darkAccent", options["TOUR_ACCENT"] ?? "blue", "-breathes", "NO", "-AppleLanguages", "(ko)", "-AppleLocale", "ko_KR"] + extra
        app.launch()
        _ = app.buttons.firstMatch.waitForExistence(timeout: 20)
        Thread.sleep(forTimeInterval: 7)
    }

    private func shoot(_ name: String) {
        Thread.sleep(forTimeInterval: 1.5)
        count += 1
        let folder = URL(filePath: "/tmp/tour")
        try? FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        let title = prefix + String(format: "%02d_", count) + name
        try? app.screenshot().pngRepresentation.write(to: folder.appending(path: title + ".png"))
    }

    /// 이름이 같거나 이렇게 시작하는 버튼을 화면 안으로 올려서 누른다.
    private func tap(_ label: String, scrolls: Bool = true, line: UInt = #line) {
        let same = app.buttons.matching(NSPredicate(format: "label == %@", label))
        let similar = app.buttons.matching(NSPredicate(format: "label BEGINSWITH %@", label))
        // 느린 서버에서 화면이 뜨기 전에 밀어 올리면 찾던 버튼을 지나친다.
        _ = similar.firstMatch.waitForExistence(timeout: 20)
        let found = same.allElementsBoundByIndex.isEmpty ? similar : same
        let button = found.allElementsBoundByIndex.first(where: \.isHittable) ?? found.firstMatch
        for _ in 0..<5 where scrolls && !button.isHittable { app.swipeUp() }
        guard button.exists, button.isHittable else {
            XCTFail("누를 수 없음: \(label)", line: line)
            return
        }
        button.tap()
    }

    func testMenus() {
        launch("home", prefix: "m")
        shoot("home")
        let start = app.buttons["운동 시작"].firstMatch, top = start.frame.minY
        app.swipeUp()
        shoot("home_end")
        XCTAssertLessThan(start.frame.minY, top - 20, "캘린더가 아래로 내려가지 않음")
        app.swipeDown()
        tap("전체 캘린더")
        shoot("month")
        tap("다음 달")
        shoot("next_month")
        tap("한 주만 보기")
        tap("다른 루틴")
        shoot("load_routine")
        tap("닫기")
        tap("직접 고르기")
        shoot("pick")
        app.buttons["레그 컬"].firstMatch.tap()
        app.buttons["레그프레스"].firstMatch.tap()
        shoot("picked")
        tap("닫기", scrolls: false)
        tap("루틴", scrolls: false)
        shoot("routines")
        app.swipeUp()
        shoot("routines_end")
        app.swipeDown()
        tap("새 루틴 만들기")
        shoot("new_routine")
        tap("닫기")
        tap("운동 목록")
        shoot("exercises")
        let row = app.buttons.matching(NSPredicate(format: "label BEGINSWITH %@", "하이 로우 머신")).firstMatch
        for _ in 0..<12 where !(row.exists && row.isHittable) { app.swipeUp() }
        shoot("exercises_row")
        // 다시 열어 맨 위로 간다.
        tap("내 루틴", scrolls: false)
        XCTAssertTrue(app.buttons["새 루틴 만들기"].waitForExistence(timeout: 20), "내 루틴으로 넘어가지 않음")
        tap("운동 목록", scrolls: false)
        tap("케이블 킥백 수정")
        shoot("edit_exercise")
        tap("닫기")
        tap("분석", scrolls: false)
        shoot("stats")
        tap("근력")
        shoot("strength")
        app.swipeUp()
        shoot("strength_end")
        app.swipeDown()
        tap("몸")
        shoot("body")
        app.swipeUp()
        shoot("body_end")
        app.swipeDown()
        tap("인바디 기록하기")
        shoot("record_body")
        tap("닫기")
        tap("설정", scrolls: false)
        shoot("settings")
        for _ in 0..<4 where !app.buttons["들어보기"].isHittable { app.swipeUp(velocity: .slow) }
        shoot("sound")
        app.swipeUp()
        shoot("settings_end")
        tap("백업 · 복원")
        shoot("backup")
    }

    /// 더 보기 메뉴와 확인 창처럼 한 번 더 눌러야 나오는 화면
    func testDetails() {
        launch("home", prefix: "d")
        tap("루틴", scrolls: false)
        tap("가슴 · 삼두 더 보기")
        shoot("routine_menu")
        app.buttons["삭제"].firstMatch.tap()
        shoot("delete_routine")
        app.buttons["취소"].firstMatch.tap()
        tap("가슴 · 삼두 더 보기")
        app.buttons["수정"].firstMatch.tap()
        shoot("edit_routine")
        tap("닫기", scrolls: false)
        tap("분석", scrolls: false)
        let report = app.buttons.matching(NSPredicate(format: "label CONTAINS %@", "월 리포트")).firstMatch
        for _ in 0..<4 where !(report.exists && report.isHittable) { app.swipeUp() }
        report.tap()
        shoot("report")
        app.swipeUp()
        shoot("report_end")
        for _ in 0..<5 where !app.buttons["닫기"].firstMatch.isHittable { app.swipeDown(velocity: .slow) }
        tap("닫기")
        // 리포트를 열려고 내렸던 화면을 다시 올린다.
        for _ in 0..<4 where !app.buttons["몸"].firstMatch.isHittable { app.swipeDown() }
        tap("몸", scrolls: false)
        tap("체중 변화")
        shoot("body_menu")
        app.buttons["골격근량"].firstMatch.tap()
        shoot("muscle")
        tap("다음 인바디")
        shoot("body_records")
    }

    /// 크게 보기로 운동하면서 종목 메뉴와 기록 화면까지
    func testBigWorkout() {
        launch("home", prefix: "b", ["-bigWorkout", "YES"])
        tap("운동 시작")
        shoot("big")
        tap("세트 완료")
        shoot("big_rest")
        tap("닫기", scrolls: false)
        shoot("big_resting")
        app.swipeUp()
        shoot("big_end")
        tap("다음 종목")
        app.swipeDown()
        shoot("big_memo")
        tap("전체 목록 보기")
        shoot("list")
        // 크게 보기에서 넘긴 종목이 펼쳐져 있으므로 앞 종목을 더 펼친다.
        tap("벤치프레스 펼치기")
        shoot("two_open")
        app.swipeUp()
        shoot("scrolled")
        app.swipeDown(velocity: .fast)
        tap("벤치프레스 더 보기")
        shoot("history")
        app.swipeUp()
        shoot("history_end")
        for _ in 0..<5 where !app.buttons["닫기"].firstMatch.isHittable { app.swipeDown(velocity: .slow) }
        tap("닫기")
        tap("벤치프레스 더 보기")
        app.buttons.matching(NSPredicate(format: "label BEGINSWITH %@", "메모")).firstMatch.tap()
        shoot("memo")
        app.alerts.buttons["취소"].firstMatch.tap()
        tap("닫기")
        tap("운동 취소")
        shoot("cancel")
    }

    func testFree() {
        launch("home", prefix: "f")
        tap("자유 운동 시작")
        shoot("started")
        tap("휴식 시작", scrolls: false)
        shoot("rest")
        tap("휴식 시간 설정", scrolls: false)
        shoot("rest_setting")
        tap("완료", scrolls: false)
        tap("닫기", scrolls: false)
        shoot("resting")
        tap("휴식 종료", scrolls: false)
        app.buttons.matching(NSPredicate(format: "label ENDSWITH %@", " 바로 추가")).firstMatch.tap()
        shoot("added")
        for _ in 0..<3 {
            tap("지금 세트 완료", scrolls: false)
            if app.buttons["지금 세트 완료"].exists { break }
            app.buttons["팝업 휴식 종료"].firstMatch.tap()
            Thread.sleep(forTimeInterval: 1.5)
        }
        shoot("waiting")
        tap("운동 종료", scrolls: false)
        shoot("summary")
    }

    /// 메뉴의 원과 작아진 메뉴
    func testBars() {
        launch("resting", prefix: "b")
        tap("뒤로")
        shoot("resting")
        tap("분석", scrolls: false)
        app.swipeUp()
        shoot("scrolled")
        app.buttons["운동으로 돌아가기"].tap()
        shoot("back")
        launch("main", prefix: "bm", ["-breathes", "YES"])
        shoot("working")
        launch("sink60", prefix: "bs")
        shoot("moving")
        launch("stats", prefix: "bz")
        app.swipeUp()
        shoot("small")
    }

    func testWorkout() {
        launch("home", prefix: "w")
        tap("운동 시작")
        shoot("started")
        tap("지난 기록 변경")
        shoot("past_days")
        // 두 번째 날을 고른다.
        app.buttons.matching(NSPredicate(format: "label CONTAINS %@ AND label CONTAINS %@", "kg × ", "월 ")).element(boundBy: 1).tap()
        shoot("filled")
        tap("1세트 무게")
        shoot("keypad")
        tap("키패드 닫기")
        tap("지금 세트 완료", scrolls: false)
        shoot("rest")
        tap("닫기", scrolls: false)
        shoot("resting")
        app.swipeUp()
        app.swipeUp()
        shoot("workout_end")
        app.swipeDown()
        app.swipeDown()
        tap("뒤로")
        shoot("calendar_while_working")
        app.buttons["운동으로 돌아가기"].tap()
        // 쉬는 중에 돌아오면 휴식 팝업부터 뜬다.
        // 서버가 느리면 그 전에 휴식이 끝나 있다.
        if app.buttons["팝업 휴식 종료"].waitForExistence(timeout: 10) {
            // 올라오는 도중에 누르면 빗나간다. 기다리는 사이에 휴식이 끝났으면 누를 것이 없다.
            Thread.sleep(forTimeInterval: 1.5)
            if app.buttons["팝업 휴식 종료"].exists { app.buttons["팝업 휴식 종료"].tap() }
        }
        tap("운동 종료", scrolls: false)
        shoot("summary")
        app.swipeUp()
        shoot("summary_end")
        app.buttons["요약 완료"].tap()
        shoot("home_after")
    }

    /// 매주 하는 루틴이 있는 날을 다른 루틴으로 바꾸기
    func testChangingRoutine() {
        launch("repeat", prefix: "c")
        shoot("today")
        let target = Calendar.current.date(byAdding: .day, value: 2, to: Date())!
        tap("전체 캘린더")
        if !Calendar.current.isDate(target, equalTo: Date(), toGranularity: .month) { tap("다음 달") }
        tap("\(Calendar.current.component(.month, from: target))월 \(Calendar.current.component(.day, from: target))일")
        tap("한 주만 보기")
        shoot("ahead")
        tap("루틴 변경")
        shoot("choose")
        tap("등 · 이두")
        shoot("changed")
        tap("계획 더 보기")
        shoot("menu")
    }

    /// 운동을 끝낸 요약
    func testSummary() {
        launch("summary", prefix: "s")
        shoot("summary")
        app.buttons["요약 완료"].tap()
        shoot("after")
    }
}
