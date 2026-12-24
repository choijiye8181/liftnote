import XCTest

/// 쓰는 순서대로 눌러 가며 화면마다 사진을 찍는다. 모양은 사람이 사진으로 확인하고, 잘린 글자는 iOS 검사로 찾는다.
/// 사진은 /tmp/tour에 남기고 `화면 둘러보기` 작업이 로그로 옮긴다.
final class TourTests: XCTestCase {
    private var app: XCUIApplication!
    private var count = 0
    /// 사진 이름 앞에 붙여 순서대로 놓이게 한다.
    private var prefix = ""

    private func launch(_ demo: String, prefix: String) {
        self.prefix = prefix
        continueAfterFailure = true
        app = XCUIApplication()
        // 작업에서 고른 화면 모드와 폭. TEST_RUNNER_를 붙여 넘긴 값이 여기로 온다.
        let options = ProcessInfo.processInfo.environment
        app.launchArguments = ["-demo", demo, "-appearance", options["TOUR_APPEARANCE"] ?? "어둡게", "-narrow", options["TOUR_NARROW"] ?? "NO",
                               "-darkAccent", options["TOUR_ACCENT"] ?? "blue", "-AppleLanguages", "(ko)", "-AppleLocale", "ko_KR"]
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
        try? app.performAccessibilityAudit(for: .textClipped) { issue in
            print("TOUR 잘림 \(title): \(issue.element?.label ?? "?") \(issue.element?.frame ?? .zero)")
            return true
        }
    }

    /// 이름이 같거나 이렇게 시작하는 버튼을 화면 안으로 올려서 누른다.
    private func tap(_ label: String, scrolls: Bool = true, line: UInt = #line) {
        let same = app.buttons.matching(NSPredicate(format: "label == %@", label))
        let similar = app.buttons.matching(NSPredicate(format: "label BEGINSWITH %@", label))
        _ = similar.firstMatch.waitForExistence(timeout: 5)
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
        app.swipeUp()
        shoot("home_end")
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
        tap("스쿼트")
        tap("벤치프레스")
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
        app.swipeUp()
        shoot("settings_end")
        tap("백업 · 복원")
        shoot("backup")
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
        tap("진행 중인 운동으로 돌아가기")
        tap("운동 종료", scrolls: false)
        shoot("summary")
        app.swipeUp()
        shoot("summary_end")
        tap("요약 닫기")
        shoot("home_after")
    }
}
