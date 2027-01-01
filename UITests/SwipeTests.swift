import XCTest

/// 손가락으로 미는 동작을 시뮬레이터에서 직접 해 본다.
final class SwipeTests: XCTestCase {
    private func launch(_ demo: String, _ options: [String] = []) -> XCUIApplication {
        continueAfterFailure = false
        let app = XCUIApplication()
        app.launchArguments = ["-demo", demo] + (options.contains("-breathes") ? [] : ["-breathes", "NO"]) + options
        app.launch()
        return app
    }

    private func assertSelected(_ tab: String, in app: XCUIApplication, line: UInt = #line) {
        let button = app.buttons.matching(NSPredicate(format: "label == %@ AND selected == true", tab)).firstMatch
        XCTAssertTrue(button.waitForExistence(timeout: 5),
                      "\(tab) 메뉴가 선택되지 않음. 보이는 버튼: "
                          + app.buttons.allElementsBoundByIndex.map { $0.label + ($0.isSelected ? "*" : "") }.joined(separator: " | "),
                      line: line)
    }

    private func swipeFromLeftEdge(_ app: XCUIApplication) {
        let start = app.coordinate(withNormalizedOffset: CGVector(dx: 0.02, dy: 0.5))
        start.press(forDuration: 0.05, thenDragTo: app.coordinate(withNormalizedOffset: CGVector(dx: 0.85, dy: 0.5)))
    }

    func testSwipingMovesBetweenMenus() {
        let app = launch("home")
        assertSelected("캘린더", in: app)
        XCTAssertTrue(app.buttons["직접 고르기"].exists)
        for tab in ["루틴", "분석", "설정"] {
            app.swipeLeft()
            assertSelected(tab, in: app)
        }
        app.swipeRight()
        assertSelected("분석", in: app)
    }

    func testPickingExerciseAddsIt() {
        let app = launch("picker")
        let search = app.textFields["운동 검색"]
        XCTAssertTrue(search.waitForExistence(timeout: 5))
        search.tap()
        search.typeText("고블릿")
        app.buttons.matching(NSPredicate(format: "label CONTAINS %@", "고블릿 스쿼트")).firstMatch.tap()
        app.buttons["운동 1개 추가하기"].tap()
        XCTAssertTrue(app.buttons["고블릿 스쿼트 휴식 시간 1:30"].waitForExistence(timeout: 5))
    }

    /// 이미 있는 운동은 추가할 수 없고, 루틴을 고르면 없는 운동만 들어간다.
    func testExerciseAlreadyInListCannotBeAdded() {
        let app = launch("picker")
        func routine(_ start: String) -> XCUIElement {
            app.buttons.matching(NSPredicate(format: "label BEGINSWITH %@", start)).firstMatch
        }
        let same = routine("가슴 · 삼두, "), mixed = routine("전신, ")
        XCTAssertTrue(same.waitForExistence(timeout: 20))
        XCTAssertFalse(same.isEnabled)
        // 화면 밖 카드는 누를 수 있는지 물으면 시험이 멈추므로 위치로 본다.
        let y = same.frame.midY, width = app.frame.width
        func at(_ x: CGFloat) -> XCUICoordinate { app.coordinate(withNormalizedOffset: .zero).withOffset(CGVector(dx: x, dy: y)) }
        for _ in 0..<8 where !mixed.exists || mixed.frame.midX > width - 20 {
            at(width - 40).press(forDuration: 0.05, thenDragTo: at(60))
            Thread.sleep(forTimeInterval: 1)
        }
        mixed.tap()
        // 전신 여섯 종목 가운데 벤치프레스는 이미 있다.
        let add = app.buttons.matching(NSPredicate(format: "label MATCHES %@", "운동 [0-9]+개 추가하기")).firstMatch
        XCTAssertTrue(add.waitForExistence(timeout: 20))
        print("Test Case 확인용 루틴 추가: \(add.label)")
        XCTAssertNotEqual(add.label, "운동 6개 추가하기")
        mixed.tap()
        XCTAssertTrue(add.waitForNonExistence(timeout: 20))
        let search = app.textFields["운동 검색"]
        search.tap()
        search.typeText("덤벨 플라이")
        let taken = app.buttons["덤벨 플라이"].firstMatch
        XCTAssertTrue(taken.waitForExistence(timeout: 20))
        XCTAssertFalse(taken.isEnabled)
        XCTAssertEqual(taken.value as? String, "이미 있음")
    }

    /// 펼친 종목의 그림과 이름. 가운데에는 휴식 시간 버튼이 겹쳐 있어 이름 쪽을 누른다.
    private func nameOf(_ card: XCUIElement) -> XCUICoordinate {
        card.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.2))
    }

    /// 종목 순서를 이름의 위아래 위치로 확인한다.
    func testLongPressDragReordersExercises() {
        let app = launch("workout")
        let bench = app.buttons["벤치프레스 더 보기"], incline = app.buttons["인클라인 벤치프레스 펼치기"]
        XCTAssertTrue(bench.waitForExistence(timeout: 5))
        XCTAssertLessThan(bench.frame.minY, incline.frame.minY)
        let name = nameOf(bench)
        name.press(forDuration: 1, thenDragTo: name.withOffset(CGVector(dx: 0, dy: 80)))
        XCTAssertLessThan(incline.frame.minY, bench.frame.minY)
    }

    /// 루틴 수정: 오른쪽 손잡이를 끌면 기다리지 않고 순서가 바뀌고, 왼쪽으로 밀면 삭제된다.
    func testRoutineHandleReordersAndSwipeRemoves() {
        let app = launch("editor")
        func handle(_ name: String) -> XCUIElement {
            app.descendants(matching: .any).matching(NSPredicate(format: "label == %@", name + " 순서 바꾸기")).firstMatch
        }
        let bench = handle("벤치프레스"), incline = handle("인클라인 벤치프레스")
        XCTAssertTrue(bench.waitForExistence(timeout: 5))
        XCTAssertLessThan(bench.frame.minY, incline.frame.minY)
        let grip = bench.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.5))
        grip.press(forDuration: 0.05, thenDragTo: grip.withOffset(CGVector(dx: 0, dy: 70)))
        XCTAssertLessThan(incline.frame.minY, bench.frame.minY)

        let row = bench.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.5)).withOffset(CGVector(dx: -80, dy: 0))
        row.press(forDuration: 0.05, thenDragTo: row.withOffset(CGVector(dx: -150, dy: 0)))
        let delete = app.buttons["벤치프레스 빼기"]
        XCTAssertTrue(delete.waitForExistence(timeout: 5))
        delete.tap()
        XCTAssertTrue(bench.waitForNonExistence(timeout: 5))
        XCTAssertTrue(incline.exists)
    }

    /// 기록이 600개 더 있어도 메뉴를 옮겨 다니는 시간이 거의 늘지 않는다.
    func testMenusSwitchQuicklyWithYearsOfLogs() {
        func seconds(_ options: [String]) -> TimeInterval {
            let app = launch("home", options)
            assertSelected("캘린더", in: app)
            return (0..<3).map { _ in
                let start = Date()
                for tab in ["루틴", "분석", "설정", "캘린더"] {
                    app.buttons.matching(NSPredicate(format: "label == %@", tab)).firstMatch.tap()
                    assertSelected(tab, in: app)
                }
                return Date().timeIntervalSince(start)
            }.min()!
        }
        let few = seconds([]), many = seconds(["-oldLogs", "600"])
        print("error: SPEED menus few \(few) many \(many)")
        XCTAssertLessThan(many, few + 2)
    }

    /// 루틴 이름을 바꿔도 지난 날짜로 채울 수 있다.
    func testRenamedRoutineKeepsPastDays() {
        let app = launch("routines")
        let more = app.buttons["가슴 · 삼두 더 보기"]
        XCTAssertTrue(more.waitForExistence(timeout: 5))
        more.tap()
        app.buttons["수정"].tap()
        let field = app.textFields.firstMatch
        XCTAssertTrue(field.waitForExistence(timeout: 5))
        field.coordinate(withNormalizedOffset: CGVector(dx: 0.95, dy: 0.5)).tap()
        XCTAssertTrue(app.keyboards.firstMatch.waitForExistence(timeout: 5))
        field.typeText("근")
        app.buttons["저장"].firstMatch.tap()
        let start = app.buttons["가슴 · 삼두근 시작"]
        XCTAssertTrue(start.waitForExistence(timeout: 5))
        start.tap()
        let change = app.buttons.matching(NSPredicate(format: "label BEGINSWITH %@", "지난 기록 변경")).firstMatch
        XCTAssertTrue(change.waitForExistence(timeout: 5))
    }

    /// 내 운동을 만들어 추가한 뒤 바로 숫자 키패드로 무게를 넣는다.
    func testMakingExerciseThenKeypadWorks() {
        let app = launch("picker")
        let search = app.textFields["운동 검색"]
        XCTAssertTrue(search.waitForExistence(timeout: 5))
        search.tap()
        search.typeText("테스트")
        app.buttons["+ 내 운동 만들기"].tap()
        let create = app.buttons["만들고 선택하기"]
        XCTAssertTrue(create.waitForExistence(timeout: 5))
        XCTAssertTrue(app.keyboards.firstMatch.waitForExistence(timeout: 5))
        XCTAssertTrue(create.isHittable, "키보드에 버튼이 가려지면 안 된다")
        XCTAssertLessThan(create.frame.maxY, app.keyboards.firstMatch.frame.minY)
        app.textFields.matching(NSPredicate(format: "placeholderValue BEGINSWITH %@", "운동 이름")).firstMatch.typeText("운동")
        create.tap()
        app.buttons["운동 1개 추가하기"].tap()
        let cell = app.buttons["1세트 무게 0"]
        XCTAssertTrue(cell.waitForExistence(timeout: 5))
        for _ in 0..<8 where !cell.isHittable { app.swipeUp() }
        cell.tap()
        for key in ["4", "2", ".", "5"] { app.buttons[key].firstMatch.tap() }
        XCTAssertTrue(app.buttons["1세트 무게 42.5"].waitForExistence(timeout: 5))
        XCTAssertTrue(app.buttons["테스트운동 더 보기"].exists)
    }

    func testScrollingFromExerciseNameDoesNotReorder() {
        let app = launch("workout")
        let bench = app.buttons["벤치프레스 더 보기"], incline = app.buttons["인클라인 벤치프레스 펼치기"]
        XCTAssertTrue(bench.waitForExistence(timeout: 5))
        let before = bench.frame.minY
        let name = nameOf(bench)
        name.press(forDuration: 0.01, thenDragTo: name.withOffset(CGVector(dx: 0, dy: -100)))
        XCTAssertLessThan(bench.frame.minY, before)
        XCTAssertLessThan(bench.frame.minY, incline.frame.minY)
    }

    func testSwipingSetLeftDeletesOnlyThatSet() {
        let app = launch("workout")
        let first = app.buttons["1세트 무게 70"].firstMatch
        XCTAssertTrue(first.waitForExistence(timeout: 5))
        XCTAssertTrue(app.buttons["2세트 횟수 9"].firstMatch.exists)
        let row = app.buttons["2세트 횟수 9"].firstMatch.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.5))
        row.press(forDuration: 0.05, thenDragTo: row.withOffset(CGVector(dx: -150, dy: 0)))
        let delete = app.buttons["2세트 삭제"]
        XCTAssertTrue(delete.waitForExistence(timeout: 5))
        XCTAssertFalse(app.buttons["다음"].exists, "키패드가 열리면 안 된다")
        delete.tap()
        XCTAssertTrue(delete.waitForNonExistence(timeout: 5))
        XCTAssertTrue(app.buttons["2세트 횟수 8"].firstMatch.waitForExistence(timeout: 5))
        XCTAssertTrue(first.exists)
    }

    func testReplacingExerciseSwapsIt() {
        let app = launch("workout")
        let closed = app.buttons["인클라인 벤치프레스 펼치기"]
        XCTAssertTrue(closed.waitForExistence(timeout: 5))
        // 이름을 눌러도 펼쳐진다.
        closed.coordinate(withNormalizedOffset: CGVector(dx: 0, dy: 0.5)).withOffset(CGVector(dx: -100, dy: 0)).tap()
        let menu = app.buttons["인클라인 벤치프레스 더 보기"]
        XCTAssertTrue(menu.waitForExistence(timeout: 5))
        menu.tap()
        app.buttons["운동 교체"].tap()
        let search = app.textFields["운동 검색"]
        XCTAssertTrue(search.waitForExistence(timeout: 5))
        search.tap()
        search.typeText("디클라인")
        let option = app.buttons["디클라인 벤치프레스"]
        XCTAssertTrue(option.waitForExistence(timeout: 5))
        option.tap()
        app.buttons["운동 교체하기"].tap()
        XCTAssertTrue(app.buttons["디클라인 벤치프레스 더 보기"].waitForExistence(timeout: 5))
        XCTAssertFalse(menu.exists)
    }

    /// 목록에 이미 있는 운동으로는 교체할 수 없다.
    func testExerciseAlreadyInListCannotReplace() {
        let app = launch("workout")
        let closed = app.buttons["인클라인 벤치프레스 펼치기"]
        XCTAssertTrue(closed.waitForExistence(timeout: 20))
        closed.tap()
        let menu = app.buttons["인클라인 벤치프레스 더 보기"]
        XCTAssertTrue(menu.waitForExistence(timeout: 20))
        menu.tap()
        app.buttons["운동 교체"].tap()
        let search = app.textFields["운동 검색"]
        XCTAssertTrue(search.waitForExistence(timeout: 20))
        search.tap()
        search.typeText("덤벨 플라이")
        let taken = app.buttons["덤벨 플라이"].firstMatch
        XCTAssertTrue(taken.waitForExistence(timeout: 20))
        XCTAssertFalse(taken.isEnabled)
        XCTAssertEqual(taken.value as? String, "이미 있음")
        taken.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.5)).tap()
        XCTAssertFalse(app.buttons["운동 교체하기"].waitForExistence(timeout: 3))
    }

    /// 앞 종목을 건너뛰고 하던 종목을 교체하면, 건너뛴 종목이 아니라 새 종목을 이어서 한다.
    func testReplacingCurrentExerciseContinuesWithNewOne() {
        let app = launch("workout")
        func bar(_ start: String) -> XCUIElement {
            app.descendants(matching: .any).matching(NSPredicate(format: "label BEGINSWITH %@", start)).firstMatch
        }
        let closed = app.buttons["인클라인 벤치프레스 펼치기"]
        XCTAssertTrue(closed.waitForExistence(timeout: 20))
        closed.tap()
        let menu = app.buttons["인클라인 벤치프레스 더 보기"]
        XCTAssertTrue(menu.waitForExistence(timeout: 20))
        // 앞 종목은 접어야 두 번째 종목의 1세트가 먼저 나온다.
        app.buttons["벤치프레스 접기"].tap()
        XCTAssertTrue(app.buttons["벤치프레스 접기"].waitForNonExistence(timeout: 10))
        app.buttons["1세트 완료"].firstMatch.tap()
        XCTAssertTrue(app.buttons["팝업 휴식 종료"].waitForExistence(timeout: 20))
        app.buttons["팝업 휴식 종료"].tap()
        XCTAssertTrue(bar("인클라인 벤치프레스 2 / ").waitForExistence(timeout: 20))
        menu.tap()
        app.buttons["운동 교체"].tap()
        let search = app.textFields["운동 검색"]
        XCTAssertTrue(search.waitForExistence(timeout: 20))
        search.tap()
        search.typeText("디클라인")
        app.buttons["디클라인 벤치프레스"].firstMatch.tap()
        app.buttons["운동 교체하기"].tap()
        XCTAssertTrue(bar("디클라인 벤치프레스 1 / ").waitForExistence(timeout: 20),
                      "다음 세트: " + app.staticTexts.allElementsBoundByIndex.map(\.label).filter { $0.contains(" / ") }.joined(separator: " | "))
    }

    /// 월간 리포트를 내려 닫기가 가려져도 다시 올려 닫을 수 있다.
    func testScrolledReportCanBeClosed() {
        let app = launch("report", ["-narrow", "YES"])
        let close = app.buttons["닫기"].firstMatch
        XCTAssertTrue(close.waitForExistence(timeout: 20))
        Thread.sleep(forTimeInterval: 2)
        app.swipeUp()
        print("Test Case 확인용 리포트 내림: 누를 수 있는 버튼 \(app.buttons.allElementsBoundByIndex.contains(where: \.isHittable))")
        for _ in 0..<10 where !isUsable(close) { pullDown(app) }
        XCTAssertTrue(isUsable(close))
        close.tap()
        XCTAssertTrue(close.waitForNonExistence(timeout: 20))
    }

    func testKeypadEntersNumbersAndMovesOn() {
        let app = launch("workout")
        let cell = app.buttons["2세트 무게 70"].firstMatch
        XCTAssertTrue(cell.waitForExistence(timeout: 5))
        cell.tap()
        for key in ["8", "2", ".", "5", "다음", "1", "2", "+1"] { app.buttons[key].firstMatch.tap() }
        XCTAssertTrue(app.buttons["2세트 무게 82.5"].waitForExistence(timeout: 5))
        XCTAssertTrue(app.buttons["2세트 횟수 13"].exists)
        app.buttons["키패드 닫기"].tap()
        XCTAssertTrue(app.buttons["운동 종료"].waitForExistence(timeout: 5))
    }

    func testFinishingShowsSummaryAndQuits() {
        let app = launch("workout")
        app.buttons["운동 종료"].tap()
        XCTAssertTrue(app.staticTexts["오늘 운동 요약"].waitForExistence(timeout: 5))
        XCTAssertTrue(app.buttons["백업 후 끝내기"].exists)
        app.buttons["프로그램 끝내기"].tap()
        XCTAssertTrue(app.wait(for: .notRunning, timeout: 10))
    }

    func testClosingSummaryShowsCalendar() {
        let app = launch("workout")
        app.buttons["운동 종료"].tap()
        app.buttons["요약 완료"].tap()
        assertSelected("캘린더", in: app)
        XCTAssertTrue(app.buttons["기록 더 보기"].firstMatch.waitForExistence(timeout: 10), "오늘 기록이 안 보임")
        XCTAssertFalse(app.buttons["운동으로 돌아가기"].exists)
        app.buttons["분석"].tap()
        assertSelected("분석", in: app)
    }

    /// 요약의 ✕와 ‘계속 하기’는 방금 끝낸 운동으로 돌아간다. 다시 끝내도 기록은 하나다.
    func testSummaryCloseContinuesWorkout() {
        let app = launch("workout", ["-narrow", "YES"])
        for name in ["요약 닫고 운동 계속 하기", "계속 하기"] {
            XCTAssertTrue(app.buttons["운동 종료"].waitForExistence(timeout: 30))
            app.buttons["운동 종료"].tap()
            let button = app.buttons[name]
            XCTAssertTrue(button.waitForExistence(timeout: 10))
            Thread.sleep(forTimeInterval: 1)
            for shown in ["요약 완료", "프로그램 끝내기", "백업 후 끝내기", "계속 하기"] {
                XCTAssertTrue(isUsable(app.buttons[shown]), shown)
            }
            button.tap()
            XCTAssertTrue(app.staticTexts["오늘 운동 요약"].waitForNonExistence(timeout: 10), name)
            XCTAssertTrue(app.buttons["지금 세트 완료"].waitForExistence(timeout: 10), name)
            XCTAssertTrue(app.buttons["1세트 완료"].firstMatch.isSelected, "마친 세트가 풀림")
        }
        app.buttons["운동 종료"].tap()
        app.buttons["요약 완료"].tap()
        XCTAssertTrue(app.buttons["기록 더 보기"].firstMatch.waitForExistence(timeout: 10))
        XCTAssertEqual(app.buttons.matching(identifier: "기록 더 보기").count, 1, "기록이 겹침")
    }

    func testSavingWeightShowsItInStats() {
        let app = launch("record")
        let input = app.textFields["체중"]
        XCTAssertTrue(input.waitForExistence(timeout: 5))
        input.tap()
        input.typeText("71.4")
        app.buttons["저장"].tap()
        XCTAssertTrue(app.buttons.matching(NSPredicate(format: "label CONTAINS %@", "71.4kg")).firstMatch.waitForExistence(timeout: 5))
    }

    /// 인바디 항목을 넣으면 분석에 보인다. 키보드가 떠 있어도 저장 버튼을 누를 수 있어야 한다.
    func testSavingBodyMeasurementsShowsThemInStats() {
        let app = launch("record")
        XCTAssertTrue(app.textFields["체중"].waitForExistence(timeout: 5))
        for (name, value) in [("체중", "70.8"), ("골격근량", "35.6"), ("체지방률", "16.3")] {
            app.textFields[name].tap()
            app.textFields[name].typeText(value)
        }
        XCTAssertTrue(app.buttons["저장"].isHittable)
        app.buttons["저장"].tap()
        XCTAssertTrue(app.staticTexts["BMI 23.1 · 키 175cm"].waitForExistence(timeout: 5))
        app.buttons["요약"].tap()
        let card = app.buttons.matching(NSPredicate(format: "label CONTAINS %@ AND label CONTAINS %@", "35.6kg", "16.3%")).firstMatch
        XCTAssertTrue(card.waitForExistence(timeout: 5))
    }

    private func dayLabel(_ offset: Int) -> NSPredicate {
        let formatter = DateFormatter()
        formatter.locale = Locale(identifier: "ko_KR")
        formatter.dateFormat = "M월 d일"
        let label = formatter.string(from: Calendar.current.date(byAdding: .day, value: offset, to: Date())!)
        return NSPredicate(format: "label == %@ OR label BEGINSWITH %@", label, label + ",")
    }

    /// 첫 화면의 한 주를 밀면 메뉴는 그대로이고 7일씩 넘어간다.
    func testSwipingWeekMovesSevenDays() {
        let app = launch("home")
        func day(_ offset: Int) -> XCUIElement { app.buttons.matching(dayLabel(offset)).firstMatch }
        XCTAssertTrue(day(0).waitForExistence(timeout: 5))
        XCTAssertTrue(day(0).isHittable)
        day(0).swipeLeft()
        XCTAssertTrue(day(7).waitForExistence(timeout: 5))
        XCTAssertTrue(day(7).isHittable)
        assertSelected("캘린더", in: app)
        XCTAssertTrue(app.buttons["오늘로"].exists)
        app.buttons["오늘로"].tap()
        XCTAssertTrue(app.buttons["오늘로"].waitForNonExistence(timeout: 5))
        XCTAssertTrue(day(0).isHittable)
        day(0).swipeRight()
        XCTAssertTrue(day(-7).waitForExistence(timeout: 5))
        XCTAssertTrue(day(-7).isHittable)
        assertSelected("캘린더", in: app)
    }

    /// 전체 캘린더를 펼쳐 다른 날을 고르고 접으면 그 날이 든 주가 보인다.
    func testFullCalendarOpensAndClosesOnPickedWeek() {
        let app = launch("home")
        XCTAssertFalse(app.buttons["다음 달"].exists)
        app.buttons["전체 캘린더"].tap()
        app.buttons["다음 달"].tap()
        let picked = app.buttons.matching(NSPredicate(format: "label ENDSWITH %@", "월 15일")).firstMatch
        picked.tap()
        XCTAssertTrue(app.buttons["+ 운동 계획하기"].exists)
        app.buttons["한 주만 보기"].tap()
        XCTAssertTrue(app.buttons["다음 달"].waitForNonExistence(timeout: 5))
        XCTAssertTrue(picked.waitForExistence(timeout: 5))
        XCTAssertTrue(picked.isHittable)
    }

    func testEdgeSwipeKeepsStartedWorkout() {
        let app = launch("workout")
        XCTAssertTrue(app.buttons["뒤로"].waitForExistence(timeout: 5))
        swipeFromLeftEdge(app)
        let resume = app.buttons["운동으로 돌아가기"]
        XCTAssertTrue(resume.waitForExistence(timeout: 5),
                      "보이는 버튼: " + app.buttons.allElementsBoundByIndex.map(\.label).joined(separator: " | "))
        XCTAssertTrue(app.buttons["뒤로"].waitForNonExistence(timeout: 5))
        resume.tap()
        XCTAssertTrue(app.buttons["뒤로"].waitForExistence(timeout: 5))
        // 다른 메뉴에 있어도 아래 바에서 바로 돌아간다.
        app.buttons["뒤로"].tap()
        XCTAssertTrue(app.buttons["뒤로"].waitForNonExistence(timeout: 10))
        app.buttons["분석"].tap()
        XCTAssertTrue(resume.waitForExistence(timeout: 10))
        resume.tap()
        XCTAssertTrue(app.buttons["뒤로"].waitForExistence(timeout: 10))
        XCTAssertTrue(app.buttons["지금 세트 완료"].exists)
    }

    /// 운동 화면이 바로 내려갔다가 올라오는 동안 잃는 것이 없고, 기록이 많아도 화면이 멈추지 않는다.
    func testWorkoutSinksAndRisesQuicklyWithYearsOfLogs() throws {
        let file = NSTemporaryDirectory() + "motion.txt"
        /// 누르고 화면이 바뀌기까지, 움직임이 끝나기까지, 그동안 가장 오래 멈춘 시간
        func measure(_ options: [String]) throws -> (taps: Double, motion: [Double], longest: [Double]) {
            try "".write(toFile: file, atomically: true, encoding: .utf8)
            let app = launch("workout", options + ["-motionFile", file])
            let back = app.buttons["뒤로"], resume = app.buttons["운동으로 돌아가기"]
            XCTAssertTrue(back.waitForExistence(timeout: 10))
            let taps = (0..<3).map { _ in
                let start = Date()
                back.tap()
                XCTAssertTrue(resume.waitForExistence(timeout: 10))
                XCTAssertTrue(back.waitForNonExistence(timeout: 10))
                resume.tap()
                XCTAssertTrue(back.waitForExistence(timeout: 10))
                XCTAssertTrue(resume.waitForNonExistence(timeout: 10))
                XCTAssertTrue(app.buttons["지금 세트 완료"].isHittable)
                return Date().timeIntervalSince(start)
            }
            let lines = try String(contentsOfFile: file, encoding: .utf8).split(separator: "\n").map { $0.split(separator: " ").compactMap { Double($0) } }
            return (taps.min()!, lines.map { $0[0] }, lines.map { $0[1] })
        }
        func show(_ values: [Double]) -> String { values.map { String(format: "%.2f", $0) }.joined(separator: " ") }
        // 서버가 잠깐 느려진 것과 헷갈리지 않게 번갈아 두 번씩 잰다.
        var few: [Double] = [], many: [Double] = []
        for round in 0..<2 {
            for (name, options) in [("few", []), ("many", ["-oldLogs", "600"])] {
                let result = try measure(options)
                print("error: SPEED workout \(name) \(round) taps \(show([result.taps])) motion \(show(result.motion)) longest \(show(result.longest))")
                XCTAssertGreaterThanOrEqual(result.longest.count, 5, "움직임을 재지 못함")
                if name == "few" { few += result.longest } else { many += result.longest }
            }
        }
        let still = try measure(["-oldLogs", "600", "-motionEffects", "NO"])
        print("error: SPEED workout many without motion taps \(show([still.taps]))")
        XCTAssertLessThan(many.sorted()[many.count / 2], few.sorted()[few.count / 2] + 0.2)
    }

    /// 운동하다 메뉴로 나오면 메뉴 왼쪽에 원만 있고, 내려도 그대로다. 누르면 운동으로 돌아간다.
    func testMenusShowCircleWhileWorking() {
        let app = launch("workout", ["-narrow", "YES"])
        let back = app.buttons["뒤로"], circle = app.buttons["운동으로 돌아가기"], tab = app.buttons["설정"]
        XCTAssertTrue(back.waitForExistence(timeout: 30))
        back.tap()
        XCTAssertTrue(circle.waitForExistence(timeout: 10))
        XCTAssertTrue(back.waitForNonExistence(timeout: 10))
        Thread.sleep(forTimeInterval: 1)
        let place = circle.frame, menu = tab.frame
        print("Test Case 확인용 원 \(place), 캘린더 \(app.buttons["캘린더"].frame), 설정 \(menu)")
        XCTAssertEqual(place.width, 60, accuracy: 1)
        XCTAssertEqual(place.height, 60, accuracy: 1)
        XCTAssertEqual(place.midY, menu.midY, accuracy: 1)
        XCTAssertLessThan(place.maxX, app.buttons["캘린더"].frame.minX)
        XCTAssertLessThanOrEqual(menu.maxX, 320)
        for name in ["분석", "루틴", "설정"] {
            app.buttons[name].tap()
            assertSelected(name, in: app)
            app.swipeUp()
            Thread.sleep(forTimeInterval: 1)
            XCTAssertEqual(circle.frame, place, name)
            XCTAssertEqual(tab.frame, menu, name)
        }
        circle.tap()
        XCTAssertTrue(app.buttons["지금 세트 완료"].waitForExistence(timeout: 10))
        XCTAssertTrue(circle.waitForNonExistence(timeout: 10))
        XCTAssertTrue(app.buttons["운동 종료"].exists)
    }

    /// 운동하지 않을 때는 목록을 내리면 메뉴가 작아지고, 올리거나 누르면 커진다. 끝까지 내려도 커졌다 작아졌다 하지 않는다.
    func testMenuShrinksAndGrowsBack() {
        for effects in ["YES", "NO"] {
            let app = launch("stats", ["-narrow", "YES", "-motionEffects", effects])
            let tab = app.buttons["분석"]
            XCTAssertTrue(tab.waitForExistence(timeout: 30))
            Thread.sleep(forTimeInterval: 2)
            let big = tab.frame.height
            func waits(small: Bool) -> Bool {
                for _ in 0..<20 {
                    if small == (tab.frame.height < big - 10) { return true }
                    Thread.sleep(forTimeInterval: 0.3)
                }
                return false
            }
            let title = app.staticTexts["부위별 세트"].firstMatch, top = title.frame.minY
            app.swipeUp()
            XCTAssertTrue(waits(small: true), "내려도 작아지지 않음. 목록이 움직인 거리 \(top - title.frame.minY)")
            print("Test Case 확인용 메뉴 \(effects): \(big) → \(tab.frame.height)")
            for _ in 0..<6 { app.swipeUp(velocity: .fast) }
            for _ in 0..<5 {
                Thread.sleep(forTimeInterval: 0.7)
                XCTAssertLessThan(tab.frame.height, big - 10, "목록 끝에서 저절로 커짐")
            }
            pullDown(app)
            XCTAssertTrue(waits(small: false), "올려도 커지지 않음")
            // 짧은 목록을 빠르게 밀어도 놓치지 않는다.
            for _ in 0..<3 {
                app.swipeUp(velocity: .fast)
                XCTAssertTrue(waits(small: true), "빠르게 내리면 작아지지 않음")
                pullDown(app)
                XCTAssertTrue(waits(small: false), "올려도 커지지 않음")
            }
            app.swipeUp()
            XCTAssertTrue(waits(small: true))
            // 작아진 메뉴도 바로 눌리고, 누르면 커진다.
            app.buttons["설정"].tap()
            assertSelected("설정", in: app)
            XCTAssertTrue(waits(small: false), "눌러도 커지지 않음")
            app.terminate()
        }
    }

    /// 메뉴의 원의 형광색이 옅어졌다 돌아오고, 움직임 효과를 끄면 가만히 있는다.
    func testCircleBreathes() {
        /// 원 위쪽 빈 곳의 파란색 값(0~255)을 여러 번 잰다. 라임색은 50, 옅을 때는 190쯤이다.
        func blues(_ effects: String) -> [Int] {
            let app = launch("main", ["-breathes", "YES", "-motionEffects", effects])
            let row = app.buttons["운동으로 돌아가기"]
            XCTAssertTrue(row.waitForExistence(timeout: 60))
            Thread.sleep(forTimeInterval: 2)
            let frame = row.frame
            let values = (0..<20).map { _ -> Int in
                Thread.sleep(forTimeInterval: 0.13)
                let picture = XCUIScreen.main.screenshot().image
                let scale = CGFloat(picture.cgImage!.width) / app.frame.width
                let spot = picture.cgImage!.cropping(to: CGRect(x: frame.midX * scale, y: (frame.minY + 7) * scale, width: 4, height: 4))!
                var pixel = [UInt8](repeating: 0, count: 4)
                CGContext(data: &pixel, width: 1, height: 1, bitsPerComponent: 8, bytesPerRow: 4, space: CGColorSpace(name: CGColorSpace.sRGB)!,
                          bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)!.draw(spot, in: CGRect(x: 0, y: 0, width: 1, height: 1))
                return Int(pixel[2])
            }
            app.terminate()
            return values
        }
        let moving = blues("YES"), still = blues("NO")
        print("Test Case 확인용 숨쉬기 켬 \(moving) 끔 \(still)")
        XCTAssertGreaterThan(moving.max()! - moving.min()!, 60)
        XCTAssertLessThan(still.max()! - still.min()!, 5)
    }

    /// 운동 화면의 완료 바는 내려도 작아지지 않는다.
    func testWorkoutBarKeepsItsSize() {
        let app = launch("workout", ["-narrow", "YES"])
        let done = app.buttons["지금 세트 완료"]
        XCTAssertTrue(done.waitForExistence(timeout: 30))
        Thread.sleep(forTimeInterval: 1)
        let before = done.frame
        app.swipeUp()
        app.swipeUp()
        Thread.sleep(forTimeInterval: 1)
        XCTAssertEqual(done.frame, before)
    }

    /// 급하게 여러 번 눌러도 운동이 사라지거나 화면이 겹쳐 남지 않는다.
    func testQuickTapsWhileWorkoutMoves() {
        let app = launch("workout")
        let back = app.buttons["뒤로"], resume = app.buttons["운동으로 돌아가기"]
        XCTAssertTrue(back.waitForExistence(timeout: 10))
        back.doubleTap()
        XCTAssertTrue(resume.waitForExistence(timeout: 10))
        XCTAssertTrue(back.waitForNonExistence(timeout: 10))
        app.buttons["분석"].tap()
        assertSelected("분석", in: app)
        resume.tap()
        XCTAssertTrue(app.buttons["지금 세트 완료"].waitForExistence(timeout: 10))
        app.buttons["지금 세트 완료"].tap()
        XCTAssertTrue(app.staticTexts["휴식 타이머"].waitForExistence(timeout: 10))
        app.buttons["닫기"].tap()
        XCTAssertTrue(app.staticTexts["휴식 타이머"].waitForNonExistence(timeout: 10))
        // 쉬는 중에 나가도 원에서 휴식이 이어진다.
        back.tap()
        XCTAssertTrue(app.buttons.matching(NSPredicate(format: "identifier == %@ AND label CONTAINS %@", "운동으로 돌아가기", "휴식")).firstMatch.waitForExistence(timeout: 10))
        resume.tap()
        XCTAssertTrue(app.staticTexts["휴식 타이머"].waitForExistence(timeout: 10))
    }

    /// 쉬는 중에 원을 누르면 휴식 팝업이 떠 있고, 닫으면 운동 화면이다. 쉬지 않을 때는 뜨지 않는다.
    func testCircleOpensRestPopupWhileResting() {
        for effects in ["YES", "NO"] {
            let app = launch("workout", ["-narrow", "YES", "-motionEffects", effects])
            let back = app.buttons["뒤로"], circle = app.buttons["운동으로 돌아가기"], popup = app.staticTexts["휴식 타이머"]
            XCTAssertTrue(back.waitForExistence(timeout: 30))
            back.tap()
            XCTAssertTrue(circle.waitForExistence(timeout: 10))
            circle.tap()
            XCTAssertTrue(back.waitForExistence(timeout: 10))
            XCTAssertFalse(popup.waitForExistence(timeout: 3), "쉬지 않는데 휴식 팝업이 뜸")
            app.buttons["지금 세트 완료"].tap()
            XCTAssertTrue(popup.waitForExistence(timeout: 10))
            app.buttons["닫기"].tap()
            XCTAssertTrue(popup.waitForNonExistence(timeout: 10))
            back.tap()
            XCTAssertTrue(circle.waitForExistence(timeout: 10))
            XCTAssertTrue(back.waitForNonExistence(timeout: 10))
            circle.tap()
            XCTAssertTrue(popup.waitForExistence(timeout: 10), "쉬는 중인데 휴식 팝업이 안 뜸")
            app.buttons["닫기"].tap()
            XCTAssertTrue(popup.waitForNonExistence(timeout: 10))
            XCTAssertTrue(isUsable(app.buttons["휴식 종료"]))
            app.terminate()
        }
    }

    /// 쉬는 중에 원으로 돌아와 뜬 팝업에서도 휴식을 끝낼 수 있다.
    func testEndingRestAfterReturning() {
        let app = launch("workout", ["-narrow", "YES", "-motionEffects", "YES"])
        let back = app.buttons["뒤로"], circle = app.buttons["운동으로 돌아가기"]
        let popup = app.staticTexts["휴식 타이머"], end = app.buttons["팝업 휴식 종료"]
        XCTAssertTrue(back.waitForExistence(timeout: 30))
        for turn in 1...2 {
            app.buttons["지금 세트 완료"].tap()
            XCTAssertTrue(popup.waitForExistence(timeout: 10))
            Thread.sleep(forTimeInterval: 1.5)
            app.buttons["닫기"].tap()
            XCTAssertTrue(popup.waitForNonExistence(timeout: 10))
            back.tap()
            XCTAssertTrue(circle.waitForExistence(timeout: 10))
            XCTAssertTrue(back.waitForNonExistence(timeout: 10))
            circle.tap()
            XCTAssertTrue(end.waitForExistence(timeout: 10))
            // 팝업은 아래에서 올라온다. 자리를 잡은 뒤에 누른다.
            let first = end.frame
            Thread.sleep(forTimeInterval: 1.5)
            print("Test Case 확인용 휴식 종료 버튼 \(turn): 처음 \(first), 멈춘 뒤 \(end.frame)")
            end.tap()
            XCTAssertTrue(popup.waitForNonExistence(timeout: 10), "휴식 종료를 눌러도 팝업이 남음")
            XCTAssertTrue(app.buttons["지금 세트 완료"].waitForExistence(timeout: 10))
            XCTAssertTrue(isUsable(app.buttons["운동 종료"]))
        }
    }

    /// 설정에서 움직임 효과를 꺼도 자유 운동, 휴식 팝업, 나갔다 돌아오기가 그대로 된다.
    func testTurningMotionOff() {
        let app = launch("settings")
        let toggle = app.switches.matching(NSPredicate(format: "label BEGINSWITH %@", "움직임 효과")).firstMatch
        XCTAssertTrue(toggle.waitForExistence(timeout: 10))
        XCTAssertEqual(toggle.value as? String, "1", "처음에는 켜져 있다")
        Thread.sleep(forTimeInterval: 2)
        toggle.switches.firstMatch.tap()
        Thread.sleep(forTimeInterval: 3)
        print("Test Case 확인용 스위치 \(toggle.value ?? "") \(toggle.frame) 안쪽 \(toggle.switches.allElementsBoundByIndex.map(\.frame)) 소리 \(app.sliders.firstMatch.frame)")
        if toggle.value as? String == "1" {
            toggle.switches.firstMatch.tap()
            Thread.sleep(forTimeInterval: 3)
            print("Test Case 확인용 스위치 다시 누름 \(toggle.value ?? "")")
        }
        // 느린 서버에서는 값이 늦게 바뀐다.
        expectation(for: NSPredicate(format: "value == %@", "0"), evaluatedWith: toggle)
        waitForExpectations(timeout: 10)
        app.buttons["캘린더"].tap()
        let free = app.buttons["자유 운동 시작"]
        XCTAssertTrue(free.waitForExistence(timeout: 10))
        free.tap()
        XCTAssertTrue(app.buttons["휴식 시작"].waitForExistence(timeout: 10))
        app.buttons["휴식 시작"].tap()
        XCTAssertTrue(app.staticTexts["휴식 타이머"].waitForExistence(timeout: 10))
        app.buttons["닫기"].tap()
        XCTAssertTrue(app.staticTexts["휴식 타이머"].waitForNonExistence(timeout: 10))
        app.buttons["뒤로"].tap()
        XCTAssertTrue(app.buttons["운동으로 돌아가기"].waitForExistence(timeout: 10))
        app.buttons["운동으로 돌아가기"].tap()
        // 쉬는 중에 돌아오면 휴식 팝업부터 뜬다.
        XCTAssertTrue(app.buttons["팝업 휴식 종료"].waitForExistence(timeout: 10))
        app.buttons["팝업 휴식 종료"].tap()
        XCTAssertTrue(app.staticTexts["휴식 타이머"].waitForNonExistence(timeout: 10))
        XCTAssertTrue(app.buttons["뒤로"].waitForExistence(timeout: 10))
        // 다른 시험에 남지 않게 되돌린다.
        app.buttons["뒤로"].tap()
        app.buttons["설정"].tap()
        XCTAssertTrue(toggle.waitForExistence(timeout: 10))
        toggle.switches.firstMatch.tap()
        XCTAssertEqual(toggle.value as? String, "1")
    }

    /// 가려진 메뉴는 목록에 남아 있더라도 누를 수 없어야 한다.
    private func isUsable(_ button: XCUIElement) -> Bool { button.exists && button.isEnabled && button.isHittable }

    private func planBench(_ app: XCUIApplication, from button: String = "직접 고르기") {
        app.buttons[button].tap()
        let search = app.textFields["운동 검색"]
        XCTAssertTrue(search.waitForExistence(timeout: 5))
        search.tap()
        search.typeText("벤치")
        app.buttons["벤치프레스"].tap()
        app.buttons["운동 1개 추가하기"].tap()
    }

    /// 캘린더 → 계획 → 시작 → 종료까지의 흐름. 운동 화면에서는 메뉴가 보이지 않는다.
    func testPlanningAndStartingHidesMenus() {
        let app = launch("home")
        planBench(app)
        XCTAssertTrue(app.buttons["벤치프레스 더 보기"].waitForExistence(timeout: 5))
        app.buttons["운동 시작"].tap()
        XCTAssertTrue(app.buttons["운동 종료"].waitForExistence(timeout: 5))
        for tab in ["캘린더", "루틴", "분석", "설정"] { XCTAssertFalse(isUsable(app.buttons[tab]), tab) }
    }

    func testPickingRoutineWhilePlanningSelectsItsExercises() {
        let app = launch("home")
        app.buttons["직접 고르기"].tap()
        let routine = app.buttons.matching(NSPredicate(format: "label BEGINSWITH %@", "등 · 이두")).firstMatch
        XCTAssertTrue(routine.waitForExistence(timeout: 5))
        routine.tap()
        app.buttons["운동 4개 추가하기"].tap()
        XCTAssertTrue(app.buttons["데드리프트 더 보기"].waitForExistence(timeout: 5))
        XCTAssertTrue(app.staticTexts["등 · 이두"].exists)
        XCTAssertTrue(app.buttons["운동 시작"].exists)
    }

    /// 다음 달 15일에 계획을 저장하고, 고치고, 지운다.
    func testPlanningAnotherDaySavesPlan() {
        let app = launch("home")
        app.buttons["전체 캘린더"].tap()
        app.buttons["다음 달"].tap()
        app.buttons.matching(NSPredicate(format: "label ENDSWITH %@", "월 15일")).firstMatch.tap()
        planBench(app, from: "+ 운동 계획하기")
        let save = app.buttons.matching(NSPredicate(format: "label ENDSWITH %@", "월 15일 계획 저장")).firstMatch
        XCTAssertTrue(save.waitForExistence(timeout: 5))
        XCTAssertFalse(app.buttons["운동 시작"].exists)
        save.tap()
        XCTAssertTrue(app.buttons["계획 수정"].waitForExistence(timeout: 5))
        XCTAssertTrue(app.buttons.matching(NSPredicate(format: "label ENDSWITH %@", "월 15일, 계획 있음")).firstMatch.exists)
        app.buttons["계획 수정"].tap()
        XCTAssertTrue(app.buttons["벤치프레스 더 보기"].waitForExistence(timeout: 5))
        app.buttons["뒤로"].tap()
        XCTAssertTrue(app.buttons["계획 수정"].waitForExistence(timeout: 5), "저장한 계획은 뒤로 가도 남아야 한다")
        app.buttons["계획 더 보기"].tap()
        app.buttons["계획 삭제"].tap()
        XCTAssertTrue(app.buttons["+ 운동 계획하기"].waitForExistence(timeout: 5))
    }

    /// 매주 하는 루틴이 있는 날도 그날만 다른 루틴으로 바꾸고 되돌릴 수 있다. 앞으로 올 날과 오늘 모두 된다.
    func testChangingRoutineOfOneDay() {
        let app = launch("repeat", ["-narrow", "YES"])
        let change = app.buttons["루틴 변경"], more = app.buttons["계획 더 보기"]
        let other = app.buttons.matching(NSPredicate(format: "label BEGINSWITH %@", "등 · 이두")).firstMatch
        func replace(_ before: String) {
            XCTAssertTrue(app.staticTexts[before].waitForExistence(timeout: 10), before)
            for _ in 0..<3 where !isUsable(change) { nudgeUp(app); Thread.sleep(forTimeInterval: 1) }
            XCTAssertGreaterThanOrEqual(change.frame.minX, 0)
            XCTAssertLessThanOrEqual(change.frame.maxX, 320)
            change.tap()
            XCTAssertTrue(other.waitForExistence(timeout: 10))
            Thread.sleep(forTimeInterval: 1)
            other.tap()
            XCTAssertTrue(app.staticTexts["루틴 변경"].waitForNonExistence(timeout: 10))
            XCTAssertTrue(app.staticTexts["등 · 이두"].waitForExistence(timeout: 10))
            XCTAssertFalse(app.staticTexts[before].exists, "\(before) 그대로")
        }
        XCTAssertTrue(more.waitForExistence(timeout: 20))
        replace("하체 · 어깨")
        // 모레에는 매주 하는 가슴 · 삼두가 있다. 다음 주나 다음 달이어도 찾게 한 달을 펼친다.
        let calendar = Calendar.current, target = calendar.date(byAdding: .day, value: 2, to: Date())!
        for _ in 0..<3 where !isUsable(app.buttons["전체 캘린더"]) { pullDown(app); Thread.sleep(forTimeInterval: 1) }
        app.buttons["전체 캘린더"].tap()
        if !calendar.isDate(target, equalTo: Date(), toGranularity: .month) { app.buttons["다음 달"].tap() }
        let name = "\(calendar.component(.month, from: target))월 \(calendar.component(.day, from: target))일"
        let day = app.buttons.matching(NSPredicate(format: "label == %@ OR label BEGINSWITH %@", name, name + ",")).firstMatch
        XCTAssertTrue(day.waitForExistence(timeout: 10))
        Thread.sleep(forTimeInterval: 1)
        day.tap()
        replace("가슴 · 삼두")
        for _ in 0..<3 where !isUsable(more) { pullDown(app); Thread.sleep(forTimeInterval: 1) }
        more.tap()
        app.buttons["매주 하는 루틴으로 되돌리기"].tap()
        XCTAssertTrue(app.staticTexts["가슴 · 삼두"].waitForExistence(timeout: 10))
        // 오늘 바꾼 것은 그대로 남아 있고 바로 시작된다.
        for _ in 0..<3 where !isUsable(app.buttons["오늘로"]) { pullDown(app); Thread.sleep(forTimeInterval: 1) }
        app.buttons["오늘로"].tap()
        XCTAssertTrue(app.staticTexts["등 · 이두"].waitForExistence(timeout: 10))
        let start = app.buttons["운동 시작"]
        for _ in 0..<3 where !isUsable(start) { nudgeUp(app); Thread.sleep(forTimeInterval: 1) }
        start.tap()
        XCTAssertTrue(app.buttons["데드리프트 더 보기"].waitForExistence(timeout: 10))
        XCTAssertTrue(app.buttons["운동 종료"].exists)
    }

    /// 저장한 계획에서 종목을 모두 빼고 나가면 계획도 없어진다.
    func testEmptyingPlanRemovesIt() {
        let app = launch("ahead")
        for name in ["데드리프트", "랫풀다운", "바벨 로우", "바벨 컬"] {
            let menu = app.buttons["\(name) 더 보기"], closed = app.buttons["\(name) 펼치기"]
            XCTAssertTrue(menu.waitForExistence(timeout: 5) || closed.exists, name)
            if !menu.exists { closed.tap() }
            XCTAssertTrue(menu.waitForExistence(timeout: 5), name)
            menu.tap()
            XCTAssertTrue(app.buttons["운동 삭제"].waitForExistence(timeout: 5))
            app.buttons["운동 삭제"].tap()
            // 창이 다 닫힌 뒤에 지운다.
            XCTAssertTrue(app.buttons["운동 삭제"].waitForNonExistence(timeout: 10))
            XCTAssertTrue(menu.waitForNonExistence(timeout: 10), name)
        }
        app.buttons["뒤로"].tap()
        XCTAssertTrue(app.buttons["뒤로"].waitForNonExistence(timeout: 10))
        XCTAssertTrue(app.buttons["전체 캘린더"].waitForExistence(timeout: 5))
        XCTAssertEqual(app.buttons.matching(NSPredicate(format: "label ENDSWITH %@", "계획 있음")).count, 0)
    }

    func testLoadingRoutineOpensPlan() {
        let app = launch("home")
        app.buttons["다른 루틴"].tap()
        let routine = app.buttons.matching(NSPredicate(format: "label BEGINSWITH %@", "등 · 이두")).firstMatch
        XCTAssertTrue(routine.waitForExistence(timeout: 5))
        routine.tap()
        XCTAssertTrue(app.buttons["데드리프트 더 보기"].waitForExistence(timeout: 5))
        XCTAssertTrue(app.buttons["운동 시작"].exists)
    }

    func testEdgeSwipeCancelsUnstartedWorkout() {
        let app = launch("home")
        planBench(app)
        XCTAssertTrue(app.buttons["벤치프레스 더 보기"].waitForExistence(timeout: 5))
        swipeFromLeftEdge(app)
        XCTAssertTrue(app.buttons["벤치프레스 더 보기"].waitForNonExistence(timeout: 5))
        XCTAssertTrue(app.buttons["직접 고르기"].exists)
        assertSelected("캘린더", in: app)
    }

    func testSwipingLeftDuringWorkoutStaysOnWorkout() {
        let app = launch("workout")
        let menu = app.buttons["벤치프레스 더 보기"]
        XCTAssertTrue(menu.waitForExistence(timeout: 5))
        let name = menu.coordinate(withNormalizedOffset: CGVector(dx: 0.95, dy: 0.2))
        name.press(forDuration: 0.05, thenDragTo: name.withOffset(CGVector(dx: -250, dy: 0)))
        XCTAssertTrue(app.buttons["벤치프레스 변경"].waitForExistence(timeout: 5))
        XCTAssertFalse(isUsable(app.buttons["루틴"]))
        app.buttons["뒤로"].tap()
        assertSelected("캘린더", in: app)
    }

    /// 요일을 누르면 오늘 계획으로 들어가고, 누르자마자 시작할 수 있다. 하루만 쉬면 사라진다.
    func testRepeatingRoutineShowsTodayAndStarts() {
        let app = launch("home")
        assertSelected("캘린더", in: app)
        app.buttons["루틴"].tap()
        let formatter = DateFormatter()
        formatter.locale = Locale(identifier: "ko_KR")
        formatter.dateFormat = "EEEE"
        let weekday = app.buttons["등 · 이두 매주 " + formatter.string(from: Date())]
        XCTAssertTrue(weekday.waitForExistence(timeout: 5))
        weekday.tap()
        XCTAssertTrue(weekday.isSelected)
        app.buttons["캘린더"].tap()
        let more = app.buttons["계획 더 보기"]
        XCTAssertTrue(more.waitForExistence(timeout: 5))
        XCTAssertTrue(app.staticTexts["오늘 · 매주 " + formatter.string(from: Date())].exists)
        app.buttons["운동 시작"].tap()
        XCTAssertTrue(app.buttons["운동 종료"].waitForExistence(timeout: 5))
        XCTAssertTrue(app.buttons["데드리프트 더 보기"].exists)
        for _ in 0..<5 where !app.buttons["운동 취소"].isHittable { app.swipeUp() }
        app.buttons["운동 취소"].tap()
        app.alerts.buttons["운동 취소"].tap()
        XCTAssertTrue(more.waitForExistence(timeout: 5))
        more.tap()
        app.buttons["이 날만 쉬기"].tap()
        XCTAssertTrue(app.buttons["직접 고르기"].waitForExistence(timeout: 5))
    }

    /// 완료하면 휴식 팝업이 뜨고, 닫아도 아래에서 계속 쉬는 중이며, 누르면 다시 열린다.
    func testRestPopupClosesToBarAndReopens() {
        let app = launch("workout")
        let done = app.buttons["2세트 완료"].firstMatch
        XCTAssertTrue(done.waitForExistence(timeout: 5))
        done.tap()
        XCTAssertTrue(app.staticTexts["휴식 타이머"].waitForExistence(timeout: 5))
        let bar = app.buttons["휴식 중, 누르면 크게 보기"]
        XCTAssertFalse(isUsable(bar), "팝업이 떠 있는 동안 바는 누를 수 없다")
        app.buttons["닫기"].tap()
        XCTAssertTrue(app.staticTexts["휴식 타이머"].waitForNonExistence(timeout: 5))
        XCTAssertTrue(bar.waitForExistence(timeout: 5) && isUsable(bar), "닫으면 바에서 계속 센다")
        XCTAssertFalse(app.buttons["지금 세트 완료"].exists, "쉬는 동안에는 완료 버튼이 없어야 한다")
        bar.tap()
        XCTAssertTrue(app.staticTexts["휴식 타이머"].waitForExistence(timeout: 5))
        app.buttons["팝업 휴식 종료"].tap()
        XCTAssertTrue(app.buttons["휴식 시작"].waitForExistence(timeout: 5))
    }

    /// 휴식 팝업의 톱니를 누르면 휴식 시간을 바꿀 수 있고, 닫으면 팝업으로 돌아온다.
    func testRestSettingOpensFromPopup() {
        let app = launch("home", ["-narrow", "YES"])
        let free = app.buttons["자유 운동 시작"]
        XCTAssertTrue(free.waitForExistence(timeout: 10))
        free.tap()
        let start = app.buttons["휴식 시작"]
        XCTAssertTrue(start.waitForExistence(timeout: 10))
        start.tap()
        let setting = app.buttons["휴식 시간 설정"]
        XCTAssertTrue(setting.waitForExistence(timeout: 10))
        let opened = Date()
        while !isUsable(setting), setting.exists, Date().timeIntervalSince(opened) < 40 { Thread.sleep(forTimeInterval: 0.5) }
        let waited = Int(Date().timeIntervalSince(opened))
        if !isUsable(setting) {
            // 서버가 느려 휴식이 먼저 끝났는지, 떠 있는데도 눌리지 않는지 구별한다.
            let shown = app.staticTexts.allElementsBoundByIndex.prefix(12).map(\.label) + app.buttons.allElementsBoundByIndex.prefix(20).map(\.label)
            return XCTFail("톱니를 누를 수 없음, \(waited)초 기다림, 있음 \(setting.exists) \(setting.exists ? "\(setting.frame)" : "") | " + shown.joined(separator: " | "))
        }
        print("Test Case 확인용 톱니를 누를 수 있기까지 \(waited)초")
        setting.tap()
        let done = app.buttons["완료"]
        XCTAssertTrue(done.waitForExistence(timeout: 10))
        app.buttons["2:00"].tap()
        done.tap()
        XCTAssertTrue(done.waitForNonExistence(timeout: 10))
        XCTAssertTrue(isUsable(app.buttons["닫기"]))
    }

    /// 휴식이 0초가 되면 저절로 끝나고, 끝난 소리가 울리는 동안 완료해도 다음 휴식이 시작된다.
    func testRestEndsByItselfAndNextSetCanBeCompleted() {
        let app = launch("rest")
        let less = app.buttons["−10초"]
        XCTAssertTrue(less.waitForExistence(timeout: 10))
        for _ in 0..<4 { less.tap() }
        let done = app.buttons["지금 세트 완료"]
        XCTAssertTrue(done.waitForExistence(timeout: 90))
        XCTAssertFalse(app.staticTexts["휴식 타이머"].exists)
        done.tap()
        if !app.staticTexts["휴식 타이머"].waitForExistence(timeout: 3) { done.tap() }
        XCTAssertTrue(app.staticTexts["휴식 타이머"].waitForExistence(timeout: 10))
    }

    /// 고르지 않고 시작해 휴식만 세고, 운동을 하나씩 추가하며 이어 간다.
    func testFreeWorkoutStartsEmptyRestsAndAddsExercises() {
        let app = launch("home")
        let free = app.buttons["자유 운동 시작"]
        XCTAssertTrue(free.waitForExistence(timeout: 10))
        free.tap()
        XCTAssertTrue(app.staticTexts["지금 할 운동을 추가하세요"].waitForExistence(timeout: 10))
        app.buttons["휴식 시작"].tap()
        XCTAssertTrue(app.staticTexts["휴식 타이머"].waitForExistence(timeout: 10))
        app.buttons["닫기"].tap()
        XCTAssertTrue(app.buttons["휴식 중, 누르면 크게 보기"].waitForExistence(timeout: 10))
        app.buttons["휴식 종료"].tap()
        XCTAssertTrue(app.buttons["휴식 시작"].waitForExistence(timeout: 10))
        let add = app.buttons.matching(NSPredicate(format: "label ENDSWITH %@", " 바로 추가")).firstMatch
        let name = add.label.replacingOccurrences(of: " 바로 추가", with: "")
        add.tap()
        XCTAssertTrue(app.buttons["\(name) 더 보기"].waitForExistence(timeout: 10))
        // 세트를 완료하지 않고도 쉰다.
        app.buttons["휴식 시작"].tap()
        XCTAssertTrue(app.staticTexts["휴식 타이머"].waitForExistence(timeout: 10))
        app.buttons["팝업 휴식 종료"].tap()
        // 마지막 세트까지 마쳐도 쉬고, 다음 운동을 기다린다.
        while app.buttons["지금 세트 완료"].waitForExistence(timeout: 5) {
            app.buttons["지금 세트 완료"].tap()
            XCTAssertTrue(app.staticTexts["휴식 타이머"].waitForExistence(timeout: 10))
            app.buttons["팝업 휴식 종료"].tap()
            Thread.sleep(forTimeInterval: 1)
        }
        XCTAssertTrue(app.buttons["휴식 시작"].waitForExistence(timeout: 5))
        XCTAssertTrue(app.buttons["+ 운동 추가"].exists)
        app.buttons["운동 종료"].tap()
        XCTAssertTrue(app.staticTexts["오늘 운동 요약"].waitForExistence(timeout: 10))
        XCTAssertFalse(app.staticTexts["자유 운동"].exists, "기록에는 한 부위가 이름으로 남는다")
    }

    /// 자유 운동을 하다 메뉴로 나와도 날짜와 그날 계획, 이번 주가 보인다. 계획은 시작할 수 없고 루틴은 바꿀 수 있다.
    func testCalendarIsNotEmptyWhileWorking() {
        for effects in ["YES", "NO"] {
            let app = launch("freemain", ["-narrow", "YES", "-motionEffects", effects])
            let circle = app.buttons["운동으로 돌아가기"]
            XCTAssertTrue(circle.waitForExistence(timeout: 30))
            let formatter = DateFormatter()
            formatter.locale = Locale(identifier: "ko_KR")
            formatter.dateFormat = "M월 d일 EEEE"
            XCTAssertTrue(app.staticTexts[formatter.string(from: Date())].exists)
            XCTAssertTrue(app.staticTexts["하체 · 어깨"].exists)
            XCTAssertTrue(app.staticTexts["진행 중인 운동을 끝내면 시작할 수 있어요."].exists)
            XCTAssertTrue(app.staticTexts["이번 주"].exists)
            XCTAssertTrue(app.staticTexts["오래 쉰 부위"].exists)
            for name in ["운동 시작", "직접 고르기", "자유 운동 시작", "+ 운동 계획하기", "오늘로"] { XCTAssertFalse(app.buttons[name].exists, name) }
            app.buttons["루틴 변경"].tap()
            let other = app.buttons.matching(NSPredicate(format: "label BEGINSWITH %@", "등 · 이두")).firstMatch
            XCTAssertTrue(other.waitForExistence(timeout: 10))
            Thread.sleep(forTimeInterval: 1)
            other.tap()
            XCTAssertTrue(app.staticTexts["등 · 이두"].waitForExistence(timeout: 10))
            XCTAssertTrue(isUsable(circle))
            circle.tap()
            XCTAssertTrue(app.buttons["운동 종료"].waitForExistence(timeout: 10))
            app.buttons["뒤로"].tap()
            XCTAssertTrue(circle.waitForExistence(timeout: 10))
            XCTAssertTrue(app.staticTexts["이번 주"].waitForExistence(timeout: 10))
        }
    }

    /// 계획을 시작하고 메뉴로 나오면 지금 하는 그 계획은 다시 보이지 않는다.
    func testStartedPlanIsNotShownAgain() {
        let app = launch("repeat", ["-narrow", "YES"])
        let start = app.buttons["운동 시작"]
        XCTAssertTrue(start.waitForExistence(timeout: 20))
        start.tap()
        XCTAssertTrue(app.buttons["운동 종료"].waitForExistence(timeout: 10))
        app.buttons["뒤로"].tap()
        XCTAssertTrue(app.buttons["운동으로 돌아가기"].waitForExistence(timeout: 10))
        XCTAssertTrue(app.staticTexts["이번 주"].waitForExistence(timeout: 10))
        XCTAssertFalse(app.buttons["계획 더 보기"].exists)
    }

    /// 자유 운동에서 한 세트만 한 종목이 루틴에는 예전 세 세트 그대로 채워진다.
    func testFreeWorkoutDoesNotChangeRoutineSets() {
        let app = launch("home")
        let free = app.buttons["자유 운동 시작"]
        XCTAssertTrue(free.waitForExistence(timeout: 20))
        free.tap()
        let add = app.buttons["레그 컬 바로 추가"]
        XCTAssertTrue(add.waitForExistence(timeout: 10))
        add.tap()
        XCTAssertTrue(app.buttons["지금 세트 완료"].waitForExistence(timeout: 10))
        app.buttons["지금 세트 완료"].tap()
        XCTAssertTrue(app.buttons["팝업 휴식 종료"].waitForExistence(timeout: 10))
        app.buttons["팝업 휴식 종료"].tap()
        app.buttons["운동 종료"].tap()
        XCTAssertTrue(app.buttons["요약 완료"].waitForExistence(timeout: 10))
        app.buttons["요약 완료"].tap()
        XCTAssertTrue(app.buttons["기록 더 보기"].firstMatch.waitForExistence(timeout: 10))
        app.buttons["루틴"].tap()
        let routine = app.buttons["하체 · 어깨 시작"]
        XCTAssertTrue(routine.waitForExistence(timeout: 10))
        routine.tap()
        let row = app.buttons["레그 컬 펼치기"]
        XCTAssertTrue(row.waitForExistence(timeout: 10))
        for _ in 0..<4 where !isUsable(row) { nudgeUp(app); Thread.sleep(forTimeInterval: 1) }
        // 다른 종목의 셋째 세트와 헷갈리지 않게 펼치기 전후의 수를 견준다.
        let third = app.buttons.matching(NSPredicate(format: "label BEGINSWITH %@", "3세트 무게")), before = third.count
        row.tap()
        XCTAssertTrue(app.buttons["레그 컬 더 보기"].waitForExistence(timeout: 10))
        Thread.sleep(forTimeInterval: 1)
        XCTAssertEqual(third.count, before + 1)
    }

    /// 한 종목을 마치면 다음 종목이 펼쳐진다.
    func testFinishingExerciseOpensNext() {
        let app = launch("workout")
        for set in 2...3 {
            let done = app.buttons["\(set)세트 완료"].firstMatch
            XCTAssertTrue(done.waitForExistence(timeout: 10))
            done.tap()
            XCTAssertTrue(app.buttons["팝업 휴식 종료"].waitForExistence(timeout: 10))
            app.buttons["팝업 휴식 종료"].tap()
        }
        XCTAssertTrue(app.buttons["인클라인 벤치프레스 더 보기"].waitForExistence(timeout: 10))
        XCTAssertTrue(app.buttons["벤치프레스 펼치기"].exists)
    }

    /// 설정에서 크게 보기를 켜면 한 세트씩 보이고, 목록으로 갔다가 돌아올 수 있다.
    func testBigWorkoutView() {
        let app = launch("big")
        let kg = app.buttons.matching(NSPredicate(format: "label BEGINSWITH %@", "3세트 무게 ")).firstMatch
        XCTAssertTrue(kg.waitForExistence(timeout: 5))
        let before = Double(kg.label.split(separator: " ").last!)!
        app.buttons["무게 2.5 더하기"].tap()
        XCTAssertEqual(Double(kg.label.split(separator: " ").last!)!, before + 2.5)
        kg.tap()
        for key in ["9", "5"] { app.buttons[key].firstMatch.tap() }
        XCTAssertTrue(app.buttons["3세트 무게 95"].waitForExistence(timeout: 5))
        app.buttons["키패드 닫기"].tap()
        app.buttons["세트 완료"].tap()
        XCTAssertTrue(app.buttons["팝업 휴식 종료"].waitForExistence(timeout: 5))
        app.buttons["팝업 휴식 종료"].tap()
        XCTAssertTrue(app.staticTexts["레그프레스"].waitForExistence(timeout: 5))
        for _ in 0..<4 where !app.buttons["전체 목록 보기"].isHittable { app.swipeUp() }
        app.buttons["전체 목록 보기"].tap()
        XCTAssertTrue(app.buttons["레그프레스 더 보기"].waitForExistence(timeout: 5))
        app.buttons["크게 보기"].tap()
        XCTAssertTrue(app.buttons["세트 완료"].waitForExistence(timeout: 5))
    }

    /// 디스플레이 확대를 켠 폰의 크게 보기에서도 세트 완료 버튼이 아래 바에 가려지지 않는다.
    func testBigCompleteButtonStaysAboveBarOnNarrowScreen() {
        checkCompleteButton(launch("big", ["-narrow", "YES"]), "스쿼트")
        // 이름이 길고 메모까지 있는 종목
        let app = launch("resting", ["-narrow", "YES", "-bigWorkout", "YES"])
        let next = app.buttons.matching(NSPredicate(format: "label CONTAINS %@", "다음 종목")).firstMatch
        // 좁은 화면으로 바뀐 뒤, 아래 바에 걸친 카드를 끌어 올려서 누른다.
        checkCompleteButton(app, "벤치프레스")
        app.swipeUp()
        next.tap()
        let memo = app.buttons["인클라인 벤치프레스 메모 의자 3번"]
        XCTAssertTrue(memo.waitForExistence(timeout: 10), app.buttons.allElementsBoundByIndex.map(\.label).joined(separator: " | "))
        app.swipeDown()
        checkCompleteButton(app, "인클라인 벤치프레스")
    }

    private func checkCompleteButton(_ app: XCUIApplication, _ name: String) {
        let complete = app.buttons["세트 완료"]
        let bar = app.buttons.matching(NSPredicate(format: "label BEGINSWITH %@", "휴식")).firstMatch
        XCTAssertTrue(complete.waitForExistence(timeout: 10))
        XCTAssertTrue(bar.exists)
        // 느린 서버에서는 한 번 재는 데도 오래 걸려서 넉넉히 기다린다.
        let limit = Date(timeIntervalSinceNow: 90)
        var fits = false, button = CGRect.zero, edge = CGRect.zero
        repeat {
            button = complete.frame
            edge = bar.frame
            fits = edge.maxX <= 320 && button.maxY <= edge.minY
        } while !fits && Date() < limit
        XCTAssertTrue(fits, "\(name) \(button) \(edge)")
        print("Test Case 확인용 \(name) 버튼 \(button) 바 \(edge)")
    }

    /// 내 운동을 만들 때 고른 기구 아이콘이 남는다.
    func testPickingIconForOwnExercise() {
        let app = launch("maker")
        let cable = app.buttons["케이블 아이콘"]
        // 느린 서버에서는 화면이 올라오는 동안 키보드가 저절로 열리지 않을 때가 있다.
        if !app.keyboards.firstMatch.waitForExistence(timeout: 10) {
            app.textFields.matching(NSPredicate(format: "placeholderValue BEGINSWITH %@", "운동 이름")).firstMatch.tap()
            XCTAssertTrue(app.keyboards.firstMatch.waitForExistence(timeout: 10))
        }
        // 새 시뮬레이터는 키보드를 처음 열 때 사용법 안내가 덮여 글자가 들어가지 않는다.
        let tip = app.buttons["Continue"]
        if tip.waitForExistence(timeout: 3) { tip.tap() }
        app.typeText("테스트\n")
        let name = app.textFields.matching(NSPredicate(format: "value == %@", "테스트")).firstMatch
        XCTAssertTrue(name.waitForExistence(timeout: 5), "이름이 입력되지 않음")
        for _ in 0..<4 where !(cable.exists && cable.isHittable) { app.swipeUp() }
        cable.tap()
        XCTAssertTrue(cable.isSelected)
        app.buttons["만들고 선택하기"].tap()
        XCTAssertTrue(app.buttons["운동 1개 추가하기"].waitForExistence(timeout: 10))
        app.buttons["운동 1개 추가하기"].tap()
        let menu = app.buttons["테스트 더 보기"]
        XCTAssertTrue(menu.waitForExistence(timeout: 5))
        for _ in 0..<5 where !menu.isHittable { app.swipeUp() }
        menu.tap()
        app.buttons["내 운동 수정"].tap()
        XCTAssertTrue(cable.waitForExistence(timeout: 5))
        XCTAssertTrue(cable.isSelected)
    }

    /// 다크 모드 강조색을 고르면 바로 바뀌고 다른 메뉴도 그대로 쓸 수 있다.
    func testPickingDarkAccent() {
        let app = launch("settings")
        let picker = app.buttons.matching(NSPredicate(format: "label BEGINSWITH '다크 모드 강조색'")).firstMatch
        for _ in 0..<4 where !(picker.exists && picker.isHittable) { app.swipeUp() }
        picker.tap()
        app.buttons["앰버"].tap()
        XCTAssertTrue(picker.waitForExistence(timeout: 5))
        XCTAssertTrue("\(picker.label) \(picker.value ?? "")".contains("앰버"), picker.label)
        picker.tap()
        app.buttons["파란색"].tap()
        app.buttons["분석"].tap()
        XCTAssertTrue(app.staticTexts["부위별 세트"].waitForExistence(timeout: 5))
    }

    /// 아래의 큰 완료 버튼으로 세트를 넘기고, 휴식 팝업은 시간만 크게 보이고 다음 세트는 고치지 않는다.
    func testThumbCompletesAndRestPopupShowsTime() {
        let app = launch("workout")
        let complete = app.buttons["지금 세트 완료"]
        XCTAssertTrue(complete.waitForExistence(timeout: 5))
        complete.tap()
        XCTAssertTrue(app.staticTexts["휴식 타이머"].waitForExistence(timeout: 5))
        XCTAssertTrue(app.buttons["2세트 완료 취소"].exists || app.buttons["2세트 완료"].firstMatch.isSelected)
        XCTAssertFalse(app.buttons["무게 2.5 더하기"].exists)
        XCTAssertFalse(app.buttons["횟수 1 빼기"].exists)
        app.buttons["팝업 휴식 종료"].tap()
        XCTAssertTrue(complete.exists)
    }

    /// 플랭크는 시작을 누르면 시간을 재고, 유산소는 시간과 거리를 적는다.
    func testHoldTimerAndCardioColumns() {
        let app = launch("cardio")
        let start = app.buttons["버티기 시작"]
        XCTAssertTrue(start.waitForExistence(timeout: 5))
        start.tap()
        let stop = app.buttons["버티기 종료"]
        XCTAssertTrue(stop.waitForExistence(timeout: 5))
        XCTAssertFalse(app.buttons["2세트 시간 1:00"].exists)
        sleep(3)
        stop.tap()
        XCTAssertTrue(app.buttons["팝업 휴식 종료"].waitForExistence(timeout: 5))
        app.buttons["팝업 휴식 종료"].tap()
        let held = app.buttons.matching(NSPredicate(format: "label BEGINSWITH %@", "2세트 시간 0:")).firstMatch
        XCTAssertTrue(held.waitForExistence(timeout: 5), "멈춘 때까지 버틴 시간이 적힌다")
        let cardio = app.buttons["러닝머신 펼치기"]
        for _ in 0..<4 where !cardio.isHittable { app.swipeUp() }
        cardio.tap()
        let time = app.buttons["1세트 시간 20:00"]
        XCTAssertTrue(time.waitForExistence(timeout: 5))
        for _ in 0..<4 where !time.isHittable { app.swipeUp() }
        time.tap()
        for key in ["2", "5", "0", "0", "다음", "4", ".", "2"] { app.buttons[key].firstMatch.tap() }
        XCTAssertTrue(app.buttons["1세트 시간 25:00"].waitForExistence(timeout: 5))
        XCTAssertTrue(app.buttons["1세트 거리 4.2"].exists)
    }

    /// 지난 날짜를 고르면 남은 세트만 그날 것으로 바뀌고, 완료한 세트는 그대로다.
    func testFillingFromPastDay() {
        let app = launch("workout")
        let change = app.buttons.matching(NSPredicate(format: "label BEGINSWITH %@", "지난 기록 변경")).firstMatch
        XCTAssertTrue(change.waitForExistence(timeout: 5))
        XCTAssertTrue(change.label.contains("마지막 기록으로 채움"))
        XCTAssertTrue(app.buttons["2세트 무게 70"].exists)
        change.tap()
        let day = app.buttons.matching(NSPredicate(format: "label CONTAINS %@", "67.5kg × 10회")).firstMatch
        XCTAssertTrue(day.waitForExistence(timeout: 5))
        day.tap()
        XCTAssertTrue(app.buttons["2세트 무게 67.5"].waitForExistence(timeout: 5))
        XCTAssertTrue(app.buttons["1세트 무게 70"].exists)
        XCTAssertFalse(change.label.contains("마지막"))
    }

    /// 기록이 600개 더 있어도 지난 날짜 목록이 뜨는 시간이 거의 늘지 않는다.
    func testPastDaysOpenQuicklyWithYearsOfLogs() {
        func seconds(_ options: [String]) -> TimeInterval {
            let app = launch("workout", options)
            let change = app.buttons.matching(NSPredicate(format: "label BEGINSWITH %@", "지난 기록 변경")).firstMatch
            XCTAssertTrue(change.waitForExistence(timeout: 10))
            let day = app.buttons.matching(NSPredicate(format: "label CONTAINS %@", "67.5kg × 10회")).firstMatch
            return (0..<3).map { _ in
                let start = Date()
                change.tap()
                XCTAssertTrue(day.waitForExistence(timeout: 10))
                let time = Date().timeIntervalSince(start)
                app.buttons["닫기"].firstMatch.tap()
                XCTAssertTrue(day.waitForNonExistence(timeout: 10))
                return time
            }.min()!
        }
        let few = seconds([]), many = seconds(["-oldLogs", "600"])
        print("error: SPEED few \(few) many \(many)")
        XCTAssertLessThan(many, few + 1)
    }

    func testNameOpensExerciseHistory() {
        let app = launch("workout")
        let menu = app.buttons["벤치프레스 더 보기"]
        XCTAssertTrue(menu.waitForExistence(timeout: 5))
        menu.tap()
        let best = app.descendants(matching: .any).matching(NSPredicate(format: "label CONTAINS %@", "최고 무게")).firstMatch
        XCTAssertTrue(best.waitForExistence(timeout: 5))
        app.buttons["닫기"].firstMatch.tap()
        XCTAssertTrue(best.waitForNonExistence(timeout: 5))
    }

    /// 지난 기록의 무게를 고쳐 저장하면 그 날 기록에 바로 보인다.
    func testEditingPastLog() {
        let app = launch("home")
        let last = app.buttons.matching(NSPredicate(format: "label BEGINSWITH %@", "어제 · ")).firstMatch
        XCTAssertTrue(app.buttons["직접 고르기"].waitForExistence(timeout: 5))
        // 아래 메뉴에 가려진 채로 누르지 않도록 메뉴 위까지 올린다.
        let menu = app.buttons.matching(NSPredicate(format: "label == %@ AND selected == true", "캘린더")).firstMatch
        for _ in 0..<5 where !(last.exists && last.frame.maxY < menu.frame.minY - 10) { app.swipeUp() }
        last.tap()
        let edit = app.buttons["기록 고치기"]
        XCTAssertTrue(edit.waitForExistence(timeout: 5))
        for _ in 0..<3 where !edit.isHittable { app.swipeDown() }
        edit.tap()
        let cell = app.buttons.matching(NSPredicate(format: "label BEGINSWITH %@", "1세트 무게 ")).firstMatch
        XCTAssertTrue(cell.waitForExistence(timeout: 5))
        cell.tap()
        for key in ["1", "2", "3"] { app.buttons[key].firstMatch.tap() }
        XCTAssertTrue(app.buttons["1세트 무게 123"].waitForExistence(timeout: 5))
        app.buttons["키패드 닫기"].tap()
        app.buttons["저장"].tap()
        XCTAssertTrue(edit.waitForExistence(timeout: 5))
        let changed = app.descendants(matching: .any).matching(NSPredicate(format: "label CONTAINS %@", "123×")).firstMatch
        XCTAssertTrue(changed.waitForExistence(timeout: 5))
    }

    /// 종료를 잘못 눌러도 요약에서 하던 운동으로 돌아간다.
    func testReopeningFinishedWorkout() {
        let app = launch("workout")
        app.buttons["운동 종료"].tap()
        let reopen = app.buttons["계속 하기"]
        XCTAssertTrue(reopen.waitForExistence(timeout: 5))
        reopen.tap()
        XCTAssertTrue(app.buttons["지금 세트 완료"].waitForExistence(timeout: 5))
        XCTAssertTrue(app.staticTexts.matching(NSPredicate(format: "label BEGINSWITH %@", "1 / 12세트")).firstMatch.exists)
    }

    /// 앱을 켜지 않고 한 운동을 지난 날짜에 넣는다.
    func testAddingPastWorkout() {
        let app = launch("add")
        let add = app.buttons["+ 지난 운동 추가"]
        XCTAssertTrue(add.waitForExistence(timeout: 5))
        add.tap()
        let first = app.buttons.matching(NSPredicate(format: "value CONTAINS %@ AND value CONTAINS %@", "kg ×", "·")).firstMatch
        XCTAssertTrue(first.waitForExistence(timeout: 5))
        first.tap()
        app.buttons["운동 1개 추가하기"].tap()
        XCTAssertTrue(app.staticTexts["지난 운동 추가"].waitForExistence(timeout: 5))
        app.buttons["저장"].tap()
        XCTAssertTrue(app.buttons["기록 고치기"].waitForExistence(timeout: 5))
    }

    /// 인바디 기록은 묻고 나서 지운다.
    func testDeletingBodyRecordAsksFirst() {
        let app = launch("body")
        let history = app.buttons.matching(NSPredicate(format: "label CONTAINS %@", "측정 알림")).firstMatch
        XCTAssertTrue(app.buttons["인바디 기록하기"].waitForExistence(timeout: 5))
        let menu = app.buttons.matching(NSPredicate(format: "label == %@ AND selected == true", "분석")).firstMatch
        for _ in 0..<6 where !(history.exists && history.frame.maxY < menu.frame.minY - 10) { app.swipeUp() }
        history.tap()
        let records = app.buttons.matching(NSPredicate(format: "label ENDSWITH %@", "기록 삭제"))
        XCTAssertTrue(records.firstMatch.waitForExistence(timeout: 5))
        let count = records.count
        records.firstMatch.tap()
        XCTAssertTrue(app.alerts["이 기록을 삭제할까요?"].waitForExistence(timeout: 5))
        XCTAssertEqual(records.count, count)
        app.alerts.buttons["삭제"].tap()
        XCTAssertTrue(app.alerts.firstMatch.waitForNonExistence(timeout: 5))
        XCTAssertEqual(records.count, count - 1)
    }

    /// 자동 백업은 처음에는 꺼져 있다.
    func testAutoBackupStartsOff() {
        let app = launch("settings")
        let toggle = app.switches.matching(NSPredicate(format: "label BEGINSWITH %@", "자동 백업")).firstMatch
        for _ in 0..<4 where !toggle.exists { app.swipeUp() }
        XCTAssertEqual(toggle.value as? String, "0")
    }

    /// 오늘 추천 루틴은 한 번에 시작된다.
    func testStartingRecommendedRoutine() {
        let app = launch("home")
        let start = app.buttons["운동 시작"]
        XCTAssertTrue(start.waitForExistence(timeout: 5))
        start.tap()
        XCTAssertTrue(app.buttons["운동 종료"].waitForExistence(timeout: 5))
        XCTAssertTrue(app.buttons["지금 세트 완료"].exists)
    }

    /// 고르는 화면 맨 위에 자주 하는 운동과 마지막 기록이 보인다.
    func testPickerShowsFrequentExercises() {
        let app = launch("picker")
        XCTAssertTrue(app.staticTexts["자주 하는 운동"].waitForExistence(timeout: 5))
        let first = app.buttons.matching(NSPredicate(format: "value CONTAINS %@ AND value CONTAINS %@", "kg ×", "·")).firstMatch
        XCTAssertTrue(first.exists)
        first.tap()
        XCTAssertTrue(first.isSelected)
        XCTAssertTrue(app.buttons["운동 1개 추가하기"].waitForExistence(timeout: 5))
    }

    /// 쉬는 동안 아래 버튼은 휴식을 끝내고, 그 뒤에 완료로 돌아온다.
    func testBarButtonEndsRest() {
        let app = launch("resting")
        let end = app.buttons["휴식 종료"]
        XCTAssertTrue(end.waitForExistence(timeout: 5))
        end.tap()
        XCTAssertTrue(app.buttons["지금 세트 완료"].waitForExistence(timeout: 5))
        XCTAssertTrue(app.buttons["2세트 완료"].firstMatch.exists)
        XCTAssertFalse(app.buttons["2세트 완료"].firstMatch.isSelected, "휴식만 끝나고 세트는 그대로여야 한다")
    }

    /// 디스플레이 확대를 켠 아이폰에서도 화면 밖으로 넘치지 않는다.
    func testNarrowScreensDoNotOverflow() {
        for (demo, names) in [("home", ["전체 캘린더", "운동 시작", "다른 루틴", "자유 운동 시작"]), ("free", ["+ 운동 추가", "휴식 시작"]), ("freerest", ["휴식 시간 설정", "+10초"]), ("freework", ["휴식 시작", "지금 세트 완료"]), ("repeat", ["운동 시작", "계획 더 보기"]),
                              ("routines", ["새 루틴 만들기", "전신 시작"]), ("workout", ["운동 종료", "벤치프레스 더 보기", "지금 세트 완료"]),
                              ("main", ["운동으로 돌아가기"]), ("rest", ["휴식 시간 설정", "+10초"]), ("summary", ["계속 하기", "요약 완료", "백업 후 끝내기"]), ("add", ["+ 지난 운동 추가"]), ("edit", ["닫기", "운동 시간 5분 더하기", "1세트 삭제"]),
                              ("exercises", ["+ 운동 만들기", "케이블 킥백 수정"]),
                              ("maker", ["닫기", "만들고 선택하기", "트랩바 아이콘"])] {
            let app = launch(demo, ["-narrow", "YES"])
            for name in names {
                let button = app.buttons[name].firstMatch
                XCTAssertTrue(button.waitForExistence(timeout: 10), "\(demo) \(name)")
                let fits = expectation(for: NSPredicate { _, _ in button.frame.minX >= 0 && button.frame.maxX <= 320 }, evaluatedWith: nil)
                XCTAssertEqual(XCTWaiter.wait(for: [fits], timeout: 30), .completed, "\(demo) \(name) \(button.frame)")
            }
            app.terminate()
        }
    }

    /// 운동 목록에서 기본 운동을 누르면 지난 기록이 열리고, 휴식 시간을 고칠 수 있다.
    func testExerciseListOpensHistory() {
        let app = launch("routines")
        app.buttons["운동 목록"].tap()
        let search = app.textFields["운동 검색"]
        XCTAssertTrue(search.waitForExistence(timeout: 5))
        search.tap()
        search.typeText("벤치프레스")
        app.buttons["벤치프레스"].tap()
        XCTAssertTrue(app.buttons["휴식 시간 1:30 고치기"].waitForExistence(timeout: 5))
        XCTAssertTrue(app.buttons["메모 없음 고치기"].exists)
        app.buttons["닫기"].firstMatch.tap()
        app.buttons["내 루틴"].tap()
        XCTAssertTrue(app.buttons["새 루틴 만들기"].waitForExistence(timeout: 5))
    }

    /// 손가락으로 조금만 끌어 올린다.
    private func nudgeUp(_ app: XCUIApplication) {
        let from = app.coordinate(withNormalizedOffset: .zero).withOffset(CGVector(dx: 160, dy: 437))
        from.press(forDuration: 0.05, thenDragTo: from.withOffset(CGVector(dx: 0, dy: -45)))
    }

    /// 다시 나타난 화면을 맨 위까지 올려 본다. 맨 위 버튼이 처음 자리로 돌아오지 않으면 어디서 멈췄는지 알려 준다.
    /// `sideways`면 옆으로 미는 줄을 첫 항목까지 되돌려 본다.
    private func stuck(_ button: XCUIElement, _ top: CGFloat, _ step: String, in app: XCUIApplication, sideways: Bool = false) -> String? {
        // 긴 목록은 보이는 줄만 있으므로 맨 위 줄이 없으면 올려 보고 찾는다.
        if !button.waitForExistence(timeout: 20) { for _ in 0..<10 where !button.exists { pullDown(app) } }
        guard button.exists else { return "\(step): 맨 위 버튼이 없음" }
        Thread.sleep(forTimeInterval: 2)
        func place() -> CGFloat { sideways ? button.frame.minX : button.frame.minY }
        var places = [place()]
        for _ in 0..<10 where abs(places.last! - top) > 2 {
            if sideways { slide(app, at: button.frame.midY, by: 220) } else { pullDown(app) }
            places.append(place())
        }
        print("Test Case 확인용 \(step): 처음 \(top), 돌아온 뒤 \(places)")
        return abs(places.last! - top) > 2 ? "\(step): \(top)에 있던 버튼이 \(places)" : nil
    }

    /// 화면 가운데를 잡고 아래로 끌어 위쪽 내용을 본다. `swipeDown`은 위에 고정된 검색칸에서 시작해 그 아래 목록이 움직이지 않는다.
    private func pullDown(_ app: XCUIApplication) {
        let from = app.coordinate(withNormalizedOffset: .zero).withOffset(CGVector(dx: 160, dy: 360))
        from.press(forDuration: 0.05, thenDragTo: from.withOffset(CGVector(dx: 0, dy: 240)))
    }

    /// 높이 `y`에 있는 줄을 옆으로 끈다. 왼쪽으로 끌면 음수
    private func slide(_ app: XCUIApplication, at y: CGFloat, by distance: CGFloat) {
        let from = app.coordinate(withNormalizedOffset: .zero).withOffset(CGVector(dx: distance > 0 ? 50 : 270, dy: y))
        from.press(forDuration: 0.05, thenDragTo: from.withOffset(CGVector(dx: distance, dy: 0)))
    }

    /// 예시 자료 없이 실제로 쓰는 것처럼 켠다. 기록이 시뮬레이터에 저장된다.
    private func launchReal() -> XCUIApplication {
        continueAfterFailure = false
        let app = XCUIApplication()
        app.launchArguments = ["-narrow", "YES", "-breathes", "NO"]
        app.launch()
        return app
    }

    /// 운동하다 앱이 꺼져도 하던 그대로 이어지고, 끝낸 기록은 앱을 껐다 켜도 남는다.
    func testKillingAppKeepsWorkoutAndLogs() {
        let app = launchReal()
        XCTAssertTrue(app.buttons["자유 운동 시작"].firstMatch.waitForExistence(timeout: 30))
        app.buttons["자유 운동 시작"].firstMatch.tap()
        // 처음 시작할 때 한 번 묻는 알림 허용 창
        let alert = XCUIApplication(bundleIdentifier: "com.apple.springboard").alerts.firstMatch
        if alert.waitForExistence(timeout: 15) { alert.buttons.element(boundBy: 1).tap() }
        app.buttons["+ 운동 추가"].firstMatch.tap()
        let search = app.textFields["운동 검색"]
        XCTAssertTrue(search.waitForExistence(timeout: 20))
        search.tap()
        search.typeText("고블릿")
        app.buttons.matching(NSPredicate(format: "label CONTAINS %@", "고블릿 스쿼트")).firstMatch.tap()
        app.buttons["운동 1개 추가하기"].tap()
        let card = app.buttons["고블릿 스쿼트 더 보기"].firstMatch, first = app.buttons["1세트 완료"].firstMatch
        XCTAssertTrue(first.waitForExistence(timeout: 20))
        first.tap()
        XCTAssertTrue(app.staticTexts["휴식 타이머"].waitForExistence(timeout: 20))

        // 쉬는 중에 꺼진다.
        app.terminate()
        app.launch()
        XCTAssertTrue(card.waitForExistence(timeout: 30), "쉬는 중에 꺼지면 하던 운동이 사라짐")
        XCTAssertTrue(first.isSelected, "완료한 세트가 풀림")
        app.buttons["뒤로"].tap()
        XCTAssertTrue(app.buttons["운동으로 돌아가기"].waitForExistence(timeout: 20))

        // 메뉴로 나가 있을 때 꺼진다.
        app.terminate()
        app.launch()
        XCTAssertTrue(card.waitForExistence(timeout: 30), "메뉴에서 꺼지면 하던 운동이 사라짐")
        app.buttons["운동 종료"].firstMatch.tap()
        XCTAssertTrue(app.staticTexts["오늘 운동 요약"].waitForExistence(timeout: 20))

        // 끝내자마자 앱을 끈다.
        app.buttons["프로그램 끝내기"].tap()
        XCTAssertTrue(app.wait(for: .notRunning, timeout: 20))
        app.launch()
        XCTAssertTrue(app.buttons["기록 더 보기"].firstMatch.waitForExistence(timeout: 30), "끝낸 기록이 사라짐")
        XCTAssertFalse(app.buttons["운동으로 돌아가기"].exists, "끝낸 운동이 다시 나타남")
    }

    /// 아무 데나 누르고 민다. 앱이 꺼지거나 누를 수 있는 버튼이 하나도 없는 화면에 갇히면 실패하고, 그때까지 한 동작을 알려 준다.
    func testRandomTouchesKeepAppAlive() {
        var problems: [String] = []
        for demo in ["workout", "home", "routines", "exercises", "freework", "big", "stats", "settings", ""].shuffled() {
            let app = demo.isEmpty ? launchReal() : launch(demo, ["-narrow", "YES"])
            continueAfterFailure = true
            _ = app.buttons.firstMatch.waitForExistence(timeout: 30)
            var trail: [String] = []
            func report(_ problem: String) {
                problems.append("\(demo): \(problem)")
                print("Test Case 확인용 무작위 \(demo): \(problem). 한 동작: " + trail.joined(separator: " "))
            }
            for _ in 0..<30 {
                // 요약에는 일부러 앱을 끄는 버튼이 있어 닫고 간다.
                if app.buttons["요약 완료"].exists {
                    // 닫히는 중이면 찾는 사이에 없어지므로 자리를 누르고 사라지기를 기다린다.
                    let frame = app.buttons["요약 완료"].frame
                    app.coordinate(withNormalizedOffset: .zero).withOffset(CGVector(dx: frame.midX, dy: frame.midY)).tap()
                    _ = app.buttons["요약 완료"].waitForNonExistence(timeout: 5)
                    trail.append("요약닫기")
                    continue
                }
                let from = CGVector(dx: .random(in: 0.02...0.98), dy: .random(in: 0.08...0.95))
                let to = CGVector(dx: .random(in: 0.05...0.95), dy: .random(in: 0.15...0.9))
                let place = String(format: "%.2f,%.2f", from.dx, from.dy), end = String(format: "%.2f,%.2f", to.dx, to.dy)
                let start = app.coordinate(withNormalizedOffset: from)
                switch Int.random(in: 0..<20) {
                case 0..<12: trail.append("탭(\(place))"); start.tap()
                case 12..<14: trail.append("두번(\(place))"); start.doubleTap()
                case 14..<16: trail.append("길게끌기(\(place)→\(end))"); start.press(forDuration: 0.7, thenDragTo: app.coordinate(withNormalizedOffset: to))
                case 16..<19: trail.append("밀기(\(place)→\(end))"); start.press(forDuration: 0.05, thenDragTo: app.coordinate(withNormalizedOffset: to))
                default: trail.append("왼쪽끝밀기"); swipeFromLeftEdge(app)
                }
                if app.state == .notRunning { break }
                if app.state != .runningForeground { app.activate() }
            }
            guard app.state != .notRunning else { report("앱이 꺼짐"); continue }
            if demo.isEmpty {
                let alert = XCUIApplication(bundleIdentifier: "com.apple.springboard").alerts.firstMatch
                if alert.exists { alert.buttons.element(boundBy: 1).tap() }
            }
            // 내려 둔 창에는 글만 보일 수 있으므로 위로 올려 보고 판단한다.
            func hasButton() -> Bool { app.buttons.allElementsBoundByIndex.contains { $0.frame.minX.isFinite && $0.frame.width > 0 && $0.isHittable } }
            // 원인 찾기: 한꺼번에 찍은 버튼 목록이 저절로 바뀌는지 본다.
            func labels() -> [String] {
                guard let root = try? app.snapshot() else { return ["찍지 못함"] }
                var found: [String] = []
                func walk(_ node: XCUIElementSnapshot) {
                    if node.elementType == .button { found.append("\(node.label)@\(node.frame.minX.isFinite ? Int(node.frame.minX) : -999),\(node.frame.minY.isFinite ? Int(node.frame.minY) : -999)") }
                    node.children.forEach(walk)
                }
                walk(root)
                return found
            }
            print("Test Case 확인용 진단 \(demo) 상태 \(app.state.rawValue) 동작 \(trail.joined(separator: " "))")
            var last = labels()
            print("Test Case 확인용 진단 \(demo) 버튼 \(last.count): \(last.joined(separator: " | "))")
            for turn in 1...6 {
                Thread.sleep(forTimeInterval: 1)
                let now = labels()
                if now.count != last.count { print("Test Case 확인용 진단 \(demo) \(turn)번째 바뀜 \(last.count)→\(now.count): \(now.joined(separator: " | "))") }
                last = now
            }
            for _ in 0..<8 where !hasButton() { pullDown(app) }
            if !hasButton() {
                report("누를 수 있는 버튼이 없음. 보이는 글: " + app.staticTexts.allElementsBoundByIndex.prefix(12).map(\.label).joined(separator: " | "))
            }
            app.terminate()
            guard demo.isEmpty else { continue }
            // 아무렇게나 쓴 뒤에도 저장한 기록을 다시 읽는다.
            app.launch()
            if !app.buttons.firstMatch.waitForExistence(timeout: 30) { report("다시 켜지지 않음") }
            if app.staticTexts.containing(NSPredicate(format: "label CONTAINS %@", "기록을 읽지 못했습니다")).firstMatch.exists { report("기록을 읽지 못함") }
            app.terminate()
        }
        XCTAssertEqual(problems, [])
    }

    /// 크게 보기로 자유 운동을 하다 꺼진 앱을 여러 번 다시 켠다.
    func testDiagRelaunch() {
        for big in ["YES", "NO"] {
            for added in [false, true] {
                continueAfterFailure = true
                let app = XCUIApplication()
                app.launchArguments = ["-narrow", "YES", "-breathes", "YES", "-bigWorkout", big]
                app.launch()
                let free = app.buttons["자유 운동 시작"].firstMatch
                if free.waitForExistence(timeout: 30) { free.tap() }
                XCTAssertTrue(app.buttons["운동 종료"].waitForExistence(timeout: 30))
                if added {
                    app.buttons["+ 운동 추가"].firstMatch.tap()
                    let row = app.buttons.matching(NSPredicate(format: "label BEGINSWITH %@", "벤치프레스")).firstMatch
                    if row.waitForExistence(timeout: 20) { row.tap() }
                    let add = app.buttons["1개 추가"]
                    if add.waitForExistence(timeout: 10) { add.tap() }
                }
                Thread.sleep(forTimeInterval: 2)
                for again in 1...5 {
                    app.terminate()
                    let start = Date()
                    app.launch()
                    let found = app.buttons["운동 종료"].waitForExistence(timeout: 30), took = Int(Date().timeIntervalSince(start))
                    print("Test Case 확인용 다시켜기 크게 \(big) 종목 \(added) \(again): 운동 이어짐 \(found) \(took)초, 목록보기 \(app.buttons["전체 목록 보기"].exists), 세트 \(app.buttons["세트 완료"].exists || app.buttons["지금 세트 완료"].exists)")
                }
                // 다음 차례를 위해 하던 운동을 버린다.
                let cancel = app.buttons["운동 취소"]
                if big == "YES" { app.buttons["전체 목록 보기"].tap() }
                for _ in 0..<6 where !(cancel.exists && cancel.isHittable) { app.swipeUp() }
                cancel.tap()
                if app.alerts.buttons["운동 취소"].waitForExistence(timeout: 5) { app.alerts.buttons["운동 취소"].tap() }
                Thread.sleep(forTimeInterval: 2)
                app.terminate()
            }
        }
    }

    /// 멈췄던 때의 동작을 그대로 되풀이하고, 다시 켜는 데 걸린 시간을 잰다.
    func testDiagReplay() {
        let trail = "두번(0.43,0.37) 탭(0.88,0.09) 왼쪽끝밀기 탭(0.54,0.79) 탭(0.85,0.50) 탭(0.33,0.77) 길게끌기(0.07,0.38→0.21,0.78) 두번(0.89,0.26) 탭(0.18,0.87) 탭(0.81,0.37) 탭(0.59,0.19) 밀기(0.15,0.40→0.76,0.18) 탭(0.88,0.68) 탭(0.13,0.89) 탭(0.82,0.74) 탭(0.33,0.53) 밀기(0.06,0.22→0.41,0.49) 탭(0.51,0.58) 탭(0.75,0.31) 길게끌기(0.49,0.18→0.94,0.32) 탭(0.92,0.46) 탭(0.40,0.20) 두번(0.69,0.85) 길게끌기(0.82,0.13→0.76,0.83) 탭(0.60,0.28) 탭(0.04,0.82) 탭(0.77,0.60) 탭(0.88,0.78) 밀기(0.73,0.67→0.81,0.52) 길게끌기(0.84,0.83→0.15,0.89)"
        func number(_ text: Substring) -> CGVector { let p = text.split(separator: ","); return CGVector(dx: Double(p[0])!, dy: Double(p[1])!) }
        for round in 1...3 {
            let app = launchReal()
            continueAfterFailure = true
            _ = app.buttons.firstMatch.waitForExistence(timeout: 60)
            for step in trail.split(separator: " ") {
                if step == "왼쪽끝밀기" { swipeFromLeftEdge(app); continue }
                let name = step.prefix { $0 != "(" }, body = step.dropFirst(name.count + 1).dropLast()
                let ends = body.split(separator: "→").map { app.coordinate(withNormalizedOffset: number($0)) }
                switch name {
                case "탭": ends[0].tap()
                case "두번": ends[0].doubleTap()
                case "길게끌기": ends[0].press(forDuration: 0.7, thenDragTo: ends[1])
                default: ends[0].press(forDuration: 0.05, thenDragTo: ends[1])
                }
                if app.state != .runningForeground { app.activate() }
            }
            print("Test Case 확인용 재현 \(round) 버튼 \(app.buttons.count), 크게 보기 \(app.buttons["전체 목록 보기"].exists)")
            for again in 1...4 {
                app.terminate()
                let start = Date()
                app.launch()
                let launched = Date().timeIntervalSince(start)
                let found = app.buttons.firstMatch.waitForExistence(timeout: 30)
                print("Test Case 확인용 재현 \(round)-\(again) 켜짐 \(Int(launched))초, 버튼 \(found) \(Int(Date().timeIntervalSince(start)))초")
            }
            app.terminate()
        }
    }

    /// 메뉴를 내려 둔 채 다른 메뉴에 다녀와도 맨 위까지 올릴 수 있다.
    func testReturningToMenusKeepsTopReachable() {
        let app = launch("home", ["-narrow", "YES"])
        var problems: [String] = []
        for (menu, first, other) in [("캘린더", "전체 캘린더", "설정"), ("루틴", "새 루틴 만들기", "설정"),
                                     ("분석", "요약", "캘린더"), ("설정", "운동 화면 목록", "캘린더")] {
            let button = app.buttons[first].firstMatch
            XCTAssertTrue(app.buttons[menu].firstMatch.waitForExistence(timeout: 20))
            app.buttons[menu].firstMatch.tap()
            XCTAssertTrue(button.waitForExistence(timeout: 20), menu)
            Thread.sleep(forTimeInterval: 2)
            let top = button.frame.minY
            app.swipeUp()
            XCTAssertLessThan(button.frame.minY, top - 10, "\(menu) 내려가지 않음")
            app.buttons[other].firstMatch.tap()
            assertSelected(other, in: app)
            Thread.sleep(forTimeInterval: 2)
            app.buttons[menu].firstMatch.tap()
            assertSelected(menu, in: app)
            if let problem = stuck(button, top, menu, in: app) { problems.append(problem) }
        }
        XCTAssertEqual(problems, [])
    }

    /// 전체 캘린더를 펼쳤다 접기를 되풀이해도 한 주가 어긋나지 않고 7일씩 넘어간다.
    func testShowingMonthKeepsWeekInPlace() {
        let app = launch("home", ["-narrow", "YES"])
        func day(_ offset: Int) -> XCUIElement { app.buttons.matching(dayLabel(offset)).firstMatch }
        XCTAssertTrue(day(0).waitForExistence(timeout: 20))
        Thread.sleep(forTimeInterval: 2)
        // 요일마다 자리가 정해져 있으므로 어느 주로 넘겨도 같은 자리에 있어야 한다.
        let place = day(0).frame.minX
        var places: [String] = []
        func check(_ offset: Int, _ step: String) {
            _ = day(offset).waitForExistence(timeout: 20)
            Thread.sleep(forTimeInterval: 2)
            print("Test Case 확인용 \(step): 처음 \(place), 지금 \(day(offset).frame.minX)")
            if abs(day(offset).frame.minX - place) > 2 { places.append("\(step) \(day(offset).frame.minX)") }
        }
        func toggleMonth() {
            app.buttons["전체 캘린더"].tap()
            XCTAssertTrue(app.buttons["다음 달"].waitForExistence(timeout: 20))
            Thread.sleep(forTimeInterval: 1)
        }
        toggleMonth()
        app.buttons["한 주만 보기"].tap()
        check(0, "펼쳤다 접음")
        day(0).swipeLeft()
        check(7, "다음 주")
        toggleMonth()
        app.buttons["오늘로"].tap()
        app.buttons["한 주만 보기"].tap()
        check(0, "펼쳐서 오늘로 돌아와 접음")
        day(0).swipeRight()
        check(-7, "지난주")
        XCTAssertEqual(places, [], "처음 \(place)")
    }

    /// 옆으로 밀어 둔 줄이 사라졌다 다시 나와도 첫 항목까지 되돌릴 수 있다.
    func testReturningToSlidRowsKeepsFirstReachable() {
        var problems: [String] = []
        for (demo, name, leave, come) in [("picker", "가슴 · 삼두, 4종목", "가슴", "전체"), ("strength", "벤치프레스", "요약", "근력")] {
            let app = launch(demo, ["-narrow", "YES"])
            let first = app.buttons[name].firstMatch
            XCTAssertTrue(first.waitForExistence(timeout: 20), name)
            Thread.sleep(forTimeInterval: 3)
            let place = first.frame.minX
            slide(app, at: first.frame.midY, by: -220)
            XCTAssertLessThan(first.frame.minX, place - 50, "\(name) 옆으로 밀리지 않음")
            app.buttons[leave].firstMatch.tap()
            XCTAssertTrue(first.waitForNonExistence(timeout: 20), "\(name) 사라지지 않음")
            app.buttons[come].firstMatch.tap()
            if let problem = stuck(first, place, name, in: app, sideways: true) { problems.append(problem) }
            app.terminate()
        }
        XCTAssertEqual(problems, [])
    }

    /// 목록을 내린 채 부위를 고르면 그 부위의 첫 운동부터 보이고, 그 뒤에도 맨 위까지 올릴 수 있다.
    func testFilteringScrolledListStartsAtTop() {
        var problems: [String] = []
        for (demo, name) in [("exercises", "케이블 킥백 수정"), ("picker", "가슴 · 삼두, 4종목")] {
            let app = launch(demo, ["-narrow", "YES"])
            let first = app.buttons[name].firstMatch, bench = app.buttons["벤치프레스"].firstMatch
            XCTAssertTrue(first.waitForExistence(timeout: 20), name)
            Thread.sleep(forTimeInterval: 3)
            let top = first.frame.minY
            app.buttons["가슴"].firstMatch.tap()
            XCTAssertTrue(first.waitForNonExistence(timeout: 20))
            XCTAssertTrue(bench.waitForExistence(timeout: 20))
            Thread.sleep(forTimeInterval: 1)
            let benchTop = bench.frame.minY
            app.buttons["전체"].firstMatch.tap()
            XCTAssertTrue(first.waitForExistence(timeout: 20))
            for (part, button, place) in [("가슴", bench, benchTop), ("전체", first, top)] {
                let step = "\(demo) \(part)"
                app.swipeUp()
                app.swipeUp()
                app.buttons[part].firstMatch.tap()
                Thread.sleep(forTimeInterval: 3)
                let now = button.exists ? button.frame.minY : .infinity
                print("Test Case 확인용 \(step): 처음 \(place), 고른 뒤 \(now)")
                if abs(now - place) > 2 { problems.append("\(step): \(place)에 있던 첫 운동이 \(now)") }
                app.swipeUp()
                if let problem = stuck(button, place, step, in: app) { problems.append(problem) }
            }
            app.terminate()
        }
        XCTAssertEqual(problems, [])
    }

    /// 크게 보기에서 세트가 많아도 지금 세트가 세트 줄에 보인다.
    func testBigViewKeepsCurrentSetInSight() {
        let app = launch("big", ["-narrow", "YES"])
        func check(_ set: Int, line: UInt = #line) {
            let chip = app.buttons["\(set)세트 보기"].firstMatch
            XCTAssertTrue(chip.waitForExistence(timeout: 20), "\(set)세트", line: line)
            Thread.sleep(forTimeInterval: 1.5)
            print("Test Case 확인용 \(set)세트 \(chip.frame)")
            XCTAssertTrue(chip.frame.minX >= 0 && chip.frame.maxX <= 320, "\(set)세트가 화면 밖 \(chip.frame)", line: line)
        }
        func complete() {
            app.buttons["세트 완료"].firstMatch.tap()
            XCTAssertTrue(app.buttons["팝업 휴식 종료"].waitForExistence(timeout: 20))
            app.buttons["팝업 휴식 종료"].tap()
        }
        check(3)
        for _ in 0..<2 { app.buttons["세트 추가"].firstMatch.tap() }
        for set in 4...5 {
            complete()
            check(set)
        }
        // 다음 종목은 첫 세트부터 보인다.
        complete()
        check(1)
    }

    /// 운동 목록을 내린 채 나갔다가 돌아와도 맨 위까지 올릴 수 있다.
    func testReturningToWorkoutKeepsTopReachable() {
        let app = launch("workout", ["-narrow", "YES"])
        let back = app.buttons["뒤로"], resume = app.buttons["운동으로 돌아가기"]
        // 뒤로와 종료는 늘 제자리에 있으므로 목록의 맨 위 줄로 본다.
        let first = app.buttons.matching(NSPredicate(format: "label BEGINSWITH %@", "지난 기록 변경")).firstMatch
        XCTAssertTrue(first.waitForExistence(timeout: 20))
        Thread.sleep(forTimeInterval: 2)
        let top = first.frame.minY
        nudgeUp(app)
        XCTAssertLessThan(first.frame.minY, top - 10, "내려가지 않음")
        back.tap()
        XCTAssertTrue(resume.waitForExistence(timeout: 20))
        resume.tap()
        let little = stuck(first, top, "조금 내리고 뒤로", in: app)
        app.swipeUp()
        swipeFromLeftEdge(app)
        XCTAssertTrue(resume.waitForExistence(timeout: 20))
        resume.tap()
        let much = stuck(first, top, "많이 내리고 옆으로 밀어 뒤로", in: app)
        XCTAssertEqual([little, much].compactMap { $0 }, [])
    }

    /// 루틴 화면을 조금 내린 채 운동 목록에 다녀와도 맨 위의 새 루틴 버튼까지 올릴 수 있다.
    func testReturningToRoutinesKeepsTopReachable() {
        let app = launch("routines", ["-narrow", "YES"])
        let add = app.buttons["새 루틴 만들기"]
        XCTAssertTrue(add.waitForExistence(timeout: 20))
        Thread.sleep(forTimeInterval: 2)
        let top = add.frame.minY
        nudgeUp(app)
        XCTAssertLessThan(add.frame.minY, top - 10, "내려가지 않음")
        app.buttons["운동 목록"].tap()
        XCTAssertTrue(app.buttons["+ 운동 만들기"].waitForExistence(timeout: 20))
        app.buttons["내 루틴"].tap()
        XCTAssertNil(stuck(add, top, "내 루틴", in: app))
    }

    /// 크게 보기와 목록을 오가도 두 화면 모두 맨 위까지 올릴 수 있다.
    func testSwitchingBigViewKeepsTopReachable() {
        let app = launch("workout", ["-narrow", "YES", "-bigWorkout", "YES"])
        let list = app.buttons["전체 목록 보기"], big = app.buttons["크게 보기"]
        let kg = app.buttons.matching(NSPredicate(format: "label BEGINSWITH %@", "2세트 무게 ")).firstMatch
        XCTAssertTrue(list.waitForExistence(timeout: 20))
        Thread.sleep(forTimeInterval: 2)
        let bigTop = kg.frame.minY
        for _ in 0..<4 where !isUsable(list) { app.swipeUp() }
        list.tap()
        XCTAssertTrue(big.waitForExistence(timeout: 20))
        Thread.sleep(forTimeInterval: 2)
        // 목록의 맨 위 줄은 고정된 머리글 바로 밑에 있다.
        let top = big.frame.minY
        XCTAssertLessThan(top - app.buttons["운동 종료"].frame.maxY, 60, "목록이 내려간 채로 열림")
        let first = stuck(big, top, "크게 보기에서 목록", in: app)
        nudgeUp(app)
        big.tap()
        let second = stuck(kg, bigTop, "목록에서 크게 보기", in: app)
        for _ in 0..<4 where !isUsable(list) { app.swipeUp() }
        list.tap()
        let third = stuck(big, top, "다시 목록", in: app)
        XCTAssertEqual([first, second, third].compactMap { $0 }, [])
    }

    /// 운동 목록을 내려 보다가 내 루틴에 다녀와도 목록과 수정 버튼을 그대로 쓸 수 있다.
    func testReturningToExerciseListKeepsItUsable() {
        let app = launch("routines", ["-narrow", "YES"])
        app.buttons["운동 목록"].tap()
        let edit = app.buttons["케이블 킥백 수정"]
        XCTAssertTrue(edit.waitForExistence(timeout: 10) && isUsable(edit), "처음 열었을 때 \(edit.frame)")
        /// 목록에서 보이는 줄과 묶음 제목의 자리
        func shown() -> String {
            let rows = app.buttons.allElementsBoundByIndex.filter { $0.frame.minY > 300 && $0.frame.minY < 600 }.prefix(3)
            let titles = app.staticTexts.matching(NSPredicate(format: "label IN %@", ["내가 만든 운동", "기본 운동"])).allElementsBoundByIndex
            return (titles + rows).map { "\($0.label) \(Int($0.frame.minY))" }.joined(separator: " | ")
        }
        print("Test Case 확인용 목록 처음 \(shown())")
        app.swipeUp()
        app.swipeUp()
        XCTAssertFalse(isUsable(edit), "내리면 맨 위 줄은 보이지 않는다")
        print("Test Case 확인용 목록 내림 \(shown())")
        app.buttons["내 루틴"].tap()
        XCTAssertTrue(app.buttons["새 루틴 만들기"].waitForExistence(timeout: 10))
        app.buttons["운동 목록"].tap()
        XCTAssertTrue(app.buttons["+ 운동 만들기"].waitForExistence(timeout: 10), "운동 목록이 열리지 않음")
        Thread.sleep(forTimeInterval: 3)
        let atTop = isUsable(edit)
        print("Test Case 확인용 목록 돌아옴, 맨 위 \(atTop) \(shown())")
        for pull in 1...10 where !isUsable(edit) {
            pullDown(app)
            print("Test Case 확인용 목록 올림 \(pull) \(shown())")
        }
        XCTAssertTrue(isUsable(edit), "올려도 누를 수 없음, 있음 \(edit.exists)")
        XCTAssertTrue(atTop, "다시 열면 맨 위부터 보인다")
        edit.tap()
        XCTAssertTrue(app.buttons["이 운동 삭제"].waitForExistence(timeout: 10))
    }

    /// 루틴 메뉴의 운동 목록에서 직접 만든 운동의 이름을 고치고 지운다.
    func testEditingAndDeletingOwnExerciseFromList() {
        let app = launch("exercises")
        let edit = app.buttons["케이블 킥백 수정"]
        XCTAssertTrue(edit.waitForExistence(timeout: 5))
        edit.tap()
        let name = app.textFields.matching(NSPredicate(format: "placeholderValue BEGINSWITH %@", "운동 이름")).firstMatch
        XCTAssertTrue(name.waitForExistence(timeout: 5))
        name.tap()
        XCTAssertTrue(app.keyboards.firstMatch.waitForExistence(timeout: 10))
        name.typeText("2")
        app.buttons["저장"].tap()
        let renamed = app.buttons.matching(NSPredicate(format: "label BEGINSWITH %@ AND label ENDSWITH %@ AND label CONTAINS %@", "케이블", "수정", "2")).firstMatch
        XCTAssertTrue(renamed.waitForExistence(timeout: 5))
        XCTAssertFalse(edit.exists)
        renamed.tap()
        let delete = app.buttons["이 운동 삭제"]
        XCTAssertTrue(delete.waitForExistence(timeout: 5))
        let save = app.buttons["저장"]
        for _ in 0..<8 where delete.frame.maxY > save.frame.minY - 12 { app.swipeUp() }
        delete.tap()
        app.alerts.buttons["삭제"].tap()
        XCTAssertTrue(renamed.waitForNonExistence(timeout: 5))
    }

    // MARK: 운동 목록

    /// 목록을 내려도 제목과 시간, 진행 표시는 제자리에 있다.
    func testHeaderStaysWhileScrolling() {
        for (demo, last) in [("workout", "운동 취소"), ("big", "전체 목록 보기")] {
            let app = launch(demo, ["-narrow", "YES"])
            let finish = app.buttons["운동 종료"], end = app.buttons[last]
            XCTAssertTrue(finish.waitForExistence(timeout: 20))
            Thread.sleep(forTimeInterval: 2)
            let place = finish.frame, before = end.frame.minY
            app.swipeUp()
            Thread.sleep(forTimeInterval: 1)
            XCTAssertLessThan(end.frame.minY, before - 40, "\(demo) 목록이 내려가지 않음")
            XCTAssertEqual(finish.frame, place, demo)
            XCTAssertTrue(finish.isHittable, demo)
        }
    }

    /// 다른 종목을 펼쳐도 펼친 종목은 그대로 있고, 접기 버튼으로만 접힌다.
    func testExercisesStayOpenUntilClosed() {
        let app = launch("workout")
        let first = app.buttons["벤치프레스 접기"], second = app.buttons["인클라인 벤치프레스 접기"]
        XCTAssertTrue(first.waitForExistence(timeout: 20))
        app.buttons["인클라인 벤치프레스 펼치기"].tap()
        XCTAssertTrue(second.waitForExistence(timeout: 10))
        XCTAssertTrue(first.exists)
        first.tap()
        XCTAssertTrue(app.buttons["벤치프레스 펼치기"].waitForExistence(timeout: 10))
        XCTAssertTrue(second.exists)
    }

    /// 숫자를 고치다 세트를 지워도 키패드가 남고, 하나 남은 세트는 종목을 지울지 묻는다.
    func testDeletingSetKeepsEditing() {
        let app = launch("workout")
        let cell = app.buttons["3세트 횟수 8"].firstMatch
        XCTAssertTrue(cell.waitForExistence(timeout: 20))
        cell.tap()
        let close = app.buttons["키패드 닫기"]
        XCTAssertTrue(close.waitForExistence(timeout: 10))
        // 고치는 동안에도 완료 버튼이 그대로 있고, 삭제는 밀어야 나온다.
        XCTAssertTrue(app.buttons["3세트 완료"].firstMatch.exists)
        XCTAssertFalse(app.buttons["3세트 삭제"].exists)
        slideLeft(cell)
        app.buttons["3세트 삭제"].tap()
        XCTAssertTrue(cell.waitForNonExistence(timeout: 10))
        XCTAssertTrue(close.exists, "편집이 끝나 버림")
        // 앞 세트로 옮겨 가 새 숫자를 넣는다.
        app.buttons["7"].firstMatch.tap()
        XCTAssertTrue(app.buttons["2세트 횟수 7"].waitForExistence(timeout: 10))
        slideLeft(app.buttons["1세트 횟수 10"].firstMatch)
        app.buttons["1세트 삭제"].tap()
        let left = app.buttons["1세트 횟수 7"]
        XCTAssertTrue(left.waitForExistence(timeout: 10))
        XCTAssertTrue(close.exists)
        slideLeft(left)
        app.buttons["1세트 삭제"].tap()
        let alert = app.alerts["종목을 삭제할까요?"]
        XCTAssertTrue(alert.waitForExistence(timeout: 10))
        alert.buttons["취소"].tap()
        XCTAssertTrue(alert.waitForNonExistence(timeout: 10))
        XCTAssertTrue(left.exists)
        app.buttons["1세트 삭제"].tap()
        XCTAssertTrue(alert.waitForExistence(timeout: 10))
        alert.buttons["삭제"].tap()
        XCTAssertTrue(app.buttons["벤치프레스 접기"].waitForNonExistence(timeout: 10))
        XCTAssertTrue(app.buttons["인클라인 벤치프레스 접기"].waitForExistence(timeout: 10))
        XCTAssertFalse(close.exists)
    }

    private func slideLeft(_ button: XCUIElement) {
        let from = button.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.5))
        from.press(forDuration: 0.05, thenDragTo: from.withOffset(CGVector(dx: -150, dy: 0)))
    }

    /// 아래 바에 적힌 지금 할 세트
    private func bar(_ start: String, in app: XCUIApplication) -> XCUIElement {
        app.descendants(matching: .any).matching(NSPredicate(format: "label BEGINSWITH %@", start)).firstMatch
    }

    /// 세트 추가를 이어서 눌러도 버튼은 누른 자리에 그대로 있고 목록이 올라간다. 숫자를 고치는 중에도 같다.
    func testAddingSetsKeepsButtonInPlace() {
        for options in [["-narrow", "YES"], []] {
            for types in [true, false] {
                let app = launch("workout", options)
                let cell = app.buttons["3세트 횟수 8"].firstMatch, close = app.buttons["키패드 닫기"]
                XCTAssertTrue(cell.waitForExistence(timeout: 20))
                if types {
                    cell.tap()
                    XCTAssertTrue(close.waitForExistence(timeout: 10))
                }
                Thread.sleep(forTimeInterval: 1.5)
                let add = app.buttons["+ 세트 추가"].firstMatch
                if !isUsable(add) { nudgeUp(app) }
                Thread.sleep(forTimeInterval: 1.5)
                XCTAssertTrue(isUsable(add), "세트 추가가 보이지 않음 \(add.frame)")
                let place = add.frame, last = app.buttons["3세트 완료"].firstMatch.frame.minY
                // 버튼을 다시 찾지 않고 같은 자리만 누른다.
                let spot = app.coordinate(withNormalizedOffset: .zero).withOffset(CGVector(dx: place.midX, dy: place.midY))
                for tap in 1...5 {
                    spot.tap()
                    XCTAssertTrue(app.buttons["\(3 + tap)세트 완료"].firstMatch.waitForExistence(timeout: 10), "\(tap)번째에 추가되지 않음")
                    print("Test Case 확인용 세트 추가 \(options) 키패드 \(types) \(tap): \(place.minY) → \(add.frame.minY)")
                    XCTAssertEqual(add.frame.minY, place.minY, accuracy: 3, "버튼이 움직임")
                }
                XCTAssertFalse(app.buttons["9세트 완료"].exists, "한 번에 두 세트가 들어감")
                XCTAssertEqual(app.buttons["8세트 완료"].firstMatch.frame.minY, last, accuracy: 3, "새 세트가 버튼 바로 위에 없음")
                XCTAssertEqual(close.exists, types, "키패드가 바뀜")
                app.terminate()
            }
        }
    }

    /// 크게 보기에서도 세트 추가를 이어서 누를 수 있다.
    func testAddingSetsInBigViewKeepsButtonInSight() {
        let app = launch("big", ["-narrow", "YES"])
        let add = app.buttons["세트 추가"].firstMatch
        XCTAssertTrue(add.waitForExistence(timeout: 20))
        for tap in 1...4 {
            Thread.sleep(forTimeInterval: 1.5)
            print("Test Case 확인용 크게 보기 세트 추가 \(tap) \(add.frame)")
            XCTAssertTrue(add.frame.minX >= 0 && add.frame.maxX <= 320, "\(tap)번째에 화면 밖 \(add.frame)")
            add.tap()
        }
        XCTAssertTrue(app.buttons["7세트 보기"].firstMatch.waitForExistence(timeout: 10))
    }

    /// 운동 중에 아래 바를 어느 쪽으로든 밀면 메뉴로 나간다. 버튼에서 밀어도 눌리지 않고, 조금만 밀거나 시작 전이면 그대로 있다.
    func testSlidingBarLeavesWorkout() {
        for motion in ["YES", "NO"] {
            let app = launch("workout", ["-narrow", "YES", "-motionEffects", motion])
            let back = app.buttons["뒤로"], circle = app.buttons["운동으로 돌아가기"], done = app.buttons["지금 세트 완료"]
            XCTAssertTrue(done.waitForExistence(timeout: 20))
            let current = bar("벤치프레스 2 / ", in: app)
            XCTAssertTrue(current.exists)
            slide(app, at: done.frame.midY, by: -30)
            Thread.sleep(forTimeInterval: 1.5)
            XCTAssertTrue(back.exists, "조금 밀었는데 나감")
            for distance in [-150.0, 150] {
                slide(app, at: done.frame.midY, by: distance)
                XCTAssertTrue(circle.waitForExistence(timeout: 10), "\(distance)만큼 밀어도 나가지 않음")
                XCTAssertTrue(back.waitForNonExistence(timeout: 10))
                assertSelected("캘린더", in: app)
                Thread.sleep(forTimeInterval: 1.5)
                circle.tap()
                XCTAssertTrue(done.waitForExistence(timeout: 10))
                Thread.sleep(forTimeInterval: 1.5)
                XCTAssertTrue(current.exists, "밀었는데 세트가 완료됨")
                XCTAssertFalse(app.staticTexts["휴식 타이머"].exists, "밀었는데 휴식이 시작됨")
                XCTAssertGreaterThan(done.frame.maxX, 280, "바가 제자리로 돌아오지 않음 \(done.frame)")
            }
            done.tap()
            XCTAssertTrue(app.buttons["팝업 휴식 종료"].waitForExistence(timeout: 10), "돌아온 뒤 완료가 눌리지 않음")
            // 쉬는 중에도 똑같이 나간다.
            app.buttons["닫기"].firstMatch.tap()
            let stop = app.buttons["휴식 종료"].firstMatch
            XCTAssertTrue(stop.waitForExistence(timeout: 10))
            Thread.sleep(forTimeInterval: 1.5)
            slide(app, at: stop.frame.midY, by: -150)
            XCTAssertTrue(circle.waitForExistence(timeout: 10), "쉬는 중에 나가지 않음")
            app.terminate()
        }
        let app = launch("home", ["-narrow", "YES"])
        XCTAssertTrue(app.buttons["직접 고르기"].waitForExistence(timeout: 20))
        planBench(app)
        let start = app.buttons["운동 시작"].firstMatch
        XCTAssertTrue(start.waitForExistence(timeout: 10))
        Thread.sleep(forTimeInterval: 1.5)
        slide(app, at: start.frame.midY, by: -150)
        Thread.sleep(forTimeInterval: 1.5)
        XCTAssertTrue(app.buttons["벤치프레스 접기"].exists, "시작 전에 밀었는데 계획이 사라짐")
    }

    /// 횟수를 고치던 채로 완료를 누르면 고친 숫자로 완료되고 휴식이 시작된다.
    func testCompletingWhileTyping() {
        let app = launch("workout", ["-narrow", "YES"])
        let cell = app.buttons["2세트 횟수 9"].firstMatch
        XCTAssertTrue(cell.waitForExistence(timeout: 20))
        cell.tap()
        XCTAssertTrue(app.buttons["키패드 닫기"].waitForExistence(timeout: 10))
        for key in ["1", "5"] { app.buttons[key].firstMatch.tap() }
        let done = app.buttons["2세트 완료"].firstMatch
        XCTAssertTrue(isUsable(done))
        done.tap()
        XCTAssertTrue(app.buttons["팝업 휴식 종료"].waitForExistence(timeout: 10))
        app.buttons["팝업 휴식 종료"].tap()
        XCTAssertTrue(app.buttons["2세트 횟수 15"].waitForExistence(timeout: 10))
        XCTAssertTrue(done.isSelected)
        XCTAssertFalse(app.buttons["키패드 닫기"].exists)
        XCTAssertTrue(bar("벤치프레스 3 / ", in: app).waitForExistence(timeout: 10))
    }

    /// 팝업의 ±10초는 남은 시간만 바꾸고, 톱니 옆의 종목 휴식 시간은 그대로 둔다.
    func testAdjustingRestKeepsExerciseTime() {
        let app = launch("workout")
        let done = app.buttons["2세트 완료"].firstMatch
        XCTAssertTrue(done.waitForExistence(timeout: 20))
        done.tap()
        let setting = app.buttons["휴식 시간 설정"]
        XCTAssertTrue(setting.waitForExistence(timeout: 10))
        let time = setting.value as? String
        XCTAssertNotNil(time)
        for button in ["+10초", "+10초", "−10초", "−10초", "−10초"] {
            app.buttons[button].tap()
            XCTAssertEqual(setting.value as? String, time, button)
        }
        print("Test Case 확인용 휴식 시간 \(time ?? "")")
    }

    /// 다른 종목의 번호나 숫자를 누르면 아래 바가 그 종목의 안 한 첫 세트를 가리키고, 마치면 그 아래 종목으로 간다.
    func testBarFollowsTouchedExercise() {
        let app = launch("long", ["-narrow", "YES"])
        XCTAssertTrue(bar("벤치프레스 1 / ", in: app).waitForExistence(timeout: 20))
        app.buttons["벤치프레스 접기"].tap()
        XCTAssertTrue(app.buttons["벤치프레스 펼치기"].waitForExistence(timeout: 10))
        Thread.sleep(forTimeInterval: 1)
        app.buttons["덤벨 플라이 펼치기"].tap()
        XCTAssertTrue(app.buttons["덤벨 플라이 접기"].waitForExistence(timeout: 10))
        Thread.sleep(forTimeInterval: 1)
        let last = app.buttons["3세트 고르기"].firstMatch
        XCTAssertTrue(last.waitForExistence(timeout: 10))
        XCTAssertTrue(bar("벤치프레스 1 / ", in: app).exists, "펼치기만 해서는 바뀌지 않는다")
        last.tap()
        Thread.sleep(forTimeInterval: 1)
        XCTAssertTrue(bar("덤벨 플라이 1 / ", in: app).waitForExistence(timeout: 10))
        // 숫자를 눌러도 따라온다.
        app.buttons["인클라인 벤치프레스 펼치기"].tap()
        let cell = app.buttons.matching(NSPredicate(format: "label BEGINSWITH %@", "2세트 무게")).firstMatch
        XCTAssertTrue(cell.waitForExistence(timeout: 10))
        cell.tap()
        app.buttons["키패드 닫기"].tap()
        XCTAssertTrue(bar("인클라인 벤치프레스 1 / ", in: app).waitForExistence(timeout: 10))
        app.buttons["인클라인 벤치프레스 접기"].tap()
        XCTAssertTrue(app.buttons["인클라인 벤치프레스 펼치기"].waitForExistence(timeout: 10))
        app.buttons["1세트 고르기"].firstMatch.tap()
        // 위의 두 종목을 건너뛴 채 마치면 아래 종목이 열린다.
        for set in 1...3 {
            XCTAssertTrue(bar("덤벨 플라이 \(set) / ", in: app).waitForExistence(timeout: 10), "\(set)")
            app.buttons["지금 세트 완료"].tap()
            XCTAssertTrue(app.buttons["팝업 휴식 종료"].waitForExistence(timeout: 10))
            app.buttons["팝업 휴식 종료"].tap()
            XCTAssertTrue(app.staticTexts["휴식 타이머"].waitForNonExistence(timeout: 10))
            Thread.sleep(forTimeInterval: 1)
        }
        XCTAssertTrue(bar("스쿼트 1 / ", in: app).waitForExistence(timeout: 10))
        XCTAssertTrue(app.buttons["스쿼트 접기"].waitForExistence(timeout: 10))
        XCTAssertTrue(app.buttons["벤치프레스 펼치기"].exists)
    }

    /// 14개 중 7번째를 잡고 끝에 대고 있으면 목록이 움직여 맨 아래와 맨 위까지 옮길 수 있다.
    func testDraggingThroughLongList() {
        let app = launch("long", ["-narrow", "YES"])
        let fold = app.buttons["벤치프레스 접기"], item = app.buttons["랫풀다운 펼치기"]
        XCTAssertTrue(fold.waitForExistence(timeout: 20))
        fold.tap()
        XCTAssertTrue(app.buttons["벤치프레스 펼치기"].waitForExistence(timeout: 10))
        for _ in 0..<8 where !(isUsable(item) && item.frame.midY < 560) { nudgeUp(app); Thread.sleep(forTimeInterval: 1) }
        func drag(to y: CGFloat) {
            let from = app.coordinate(withNormalizedOffset: .zero).withOffset(CGVector(dx: 130, dy: item.frame.midY))
            let to = app.coordinate(withNormalizedOffset: .zero).withOffset(CGVector(dx: 130, dy: y))
            from.press(forDuration: 1, thenDragTo: to, withVelocity: .default, thenHoldForDuration: 5)
            Thread.sleep(forTimeInterval: 1)
            let order = ["벤치프레스", "바벨 로우", "랫풀다운", "플랭크"].map { "\($0) \(Int(app.buttons["\($0) 펼치기"].frame.minY))" }
            print("Test Case 확인용 \(Int(y))로 끌어 놓음: " + order.joined(separator: ", "))
            XCTAssertTrue(isUsable(item), "옮긴 종목이 보이지 않음")
        }
        drag(to: 560)
        XCTAssertGreaterThan(item.frame.minY, app.buttons["플랭크 펼치기"].frame.minY)
        drag(to: 130)
        XCTAssertLessThan(item.frame.minY, app.buttons["벤치프레스 펼치기"].frame.minY)
    }

    /// 누르고 있다가 그대로 놓으면 순서가 바뀌지 않는다.
    func testHoldingWithoutMovingKeepsOrder() {
        let app = launch("long", ["-narrow", "YES"])
        let first = app.buttons["벤치프레스 접기"], second = app.buttons["인클라인 벤치프레스 펼치기"]
        XCTAssertTrue(second.waitForExistence(timeout: 20))
        let place = second.frame
        app.coordinate(withNormalizedOffset: .zero).withOffset(CGVector(dx: 130, dy: place.midY)).press(forDuration: 3)
        Thread.sleep(forTimeInterval: 1)
        XCTAssertLessThan(first.frame.minY, second.frame.minY)
        XCTAssertLessThan(second.frame.minY, app.buttons["덤벨 플라이 펼치기"].frame.minY)
        XCTAssertTrue(app.buttons["인클라인 벤치프레스 펼치기"].exists, "꾹 눌렀다 놓았는데 펼쳐짐")
    }

    /// 종목을 왼쪽으로 밀면 변경과 삭제가 나온다. 완료한 세트가 있으면 지우기 전에 묻는다.
    func testSwipingExerciseShowsChangeAndDelete() {
        let app = launch("workout", ["-narrow", "YES"])
        let closed = app.buttons["인클라인 벤치프레스 펼치기"], removal = app.buttons["인클라인 벤치프레스 삭제"]
        XCTAssertTrue(closed.waitForExistence(timeout: 20))
        // 좁은 화면에서는 접힌 종목이 아래 바에 가려져 있어 조금 올린다.
        for _ in 0..<4 where !(isUsable(closed) && closed.frame.maxY < app.buttons["지금 세트 완료"].frame.minY - 10) {
            // 놓은 뒤에 더 미끄러지면 펼친 종목이 머리글 밑으로 들어가므로 천천히 끈다.
            let from = app.coordinate(withNormalizedOffset: .zero).withOffset(CGVector(dx: 160, dy: 437))
            from.press(forDuration: 0.05, thenDragTo: from.withOffset(CGVector(dx: 0, dy: -45)), withVelocity: .slow, thenHoldForDuration: 0.5)
            Thread.sleep(forTimeInterval: 1)
        }
        slide(app, at: closed.frame.midY, by: -150)
        XCTAssertTrue(removal.waitForExistence(timeout: 10))
        // 펼친 종목을 밀면 앞서 민 종목은 제자리로 돌아간다.
        slide(app, at: app.buttons["벤치프레스 접기"].frame.midY, by: -150)
        Thread.sleep(forTimeInterval: 1)
        let change = app.buttons["벤치프레스 변경"]
        XCTAssertTrue(change.waitForExistence(timeout: 10))
        XCTAssertTrue(removal.waitForNonExistence(timeout: 10))
        app.buttons["벤치프레스 삭제"].tap()
        let alert = app.alerts["종목을 삭제할까요?"]
        XCTAssertTrue(alert.waitForExistence(timeout: 10))
        alert.buttons["취소"].tap()
        XCTAssertTrue(alert.waitForNonExistence(timeout: 10))
        XCTAssertTrue(app.buttons["벤치프레스 접기"].exists)
        slide(app, at: closed.frame.midY, by: -150)
        XCTAssertTrue(removal.waitForExistence(timeout: 10))
        removal.tap()
        XCTAssertTrue(closed.waitForNonExistence(timeout: 10))
        XCTAssertFalse(alert.exists, "완료한 세트가 없으면 묻지 않는다")
        slide(app, at: app.buttons["벤치프레스 접기"].frame.midY, by: -150)
        XCTAssertTrue(change.waitForExistence(timeout: 10))
        change.tap()
        XCTAssertTrue(app.textFields["운동 검색"].waitForExistence(timeout: 20))
    }

    /// 운동 시간을 길게 누르면 멈추고 다시 누르면 이어 간다. 짧게 누르면 종료한다.
    func testHoldingTimePausesAndTappingFinishes() {
        let app = launch("workout", ["-narrow", "YES"])
        let end = app.buttons["운동 종료"], hint = app.staticTexts["멈춤 · 시간을 길게 누르면 계속"]
        XCTAssertTrue(end.waitForExistence(timeout: 20))
        end.press(forDuration: 1.2)
        XCTAssertTrue(hint.waitForExistence(timeout: 10))
        XCTAssertFalse(app.buttons["요약 완료"].exists, "길게 눌렀는데 종료됨")
        end.press(forDuration: 1.2)
        XCTAssertTrue(hint.waitForNonExistence(timeout: 10))
        XCTAssertFalse(app.buttons["요약 완료"].exists, "길게 눌렀는데 종료됨")
        end.tap()
        XCTAssertTrue(app.buttons["요약 완료"].waitForExistence(timeout: 20))
    }

    /// 무게를 더하는 버튼은 맨몸 운동에만 있다.
    func testOnlyBodyweightExerciseTogglesWeight() {
        let app = launch("workout")
        let bench = app.buttons["벤치프레스 더 보기"]
        XCTAssertTrue(bench.waitForExistence(timeout: 20))
        bench.tap()
        XCTAssertTrue(app.buttons["운동 교체"].waitForExistence(timeout: 10))
        XCTAssertTrue(app.buttons["운동 삭제"].exists)
        XCTAssertFalse(app.buttons["무게 추가"].exists)
        XCTAssertFalse(app.buttons["무게 빼기"].exists)
        app.buttons["닫기"].firstMatch.tap()
        XCTAssertTrue(app.buttons["운동 교체"].waitForNonExistence(timeout: 10))
        let pick = app.buttons["+ 운동 추가"].firstMatch
        for _ in 0..<5 where !isUsable(pick) { app.swipeUp() }
        pick.tap()
        let search = app.textFields["운동 검색"]
        XCTAssertTrue(search.waitForExistence(timeout: 20))
        search.tap()
        search.typeText("푸시업")
        let option = app.buttons["푸시업"].firstMatch
        XCTAssertTrue(option.waitForExistence(timeout: 10))
        option.tap()
        app.buttons["운동 1개 추가하기"].tap()
        let push = app.buttons["푸시업 더 보기"], weight = app.buttons.matching(NSPredicate(format: "label BEGINSWITH %@", "1세트 무게"))
        XCTAssertTrue(push.waitForExistence(timeout: 20))
        for _ in 0..<5 where !isUsable(push) { app.swipeUp() }
        let before = weight.count
        for (button, cells) in [("무게 추가", before + 1), ("무게 빼기", before)] {
            push.tap()
            XCTAssertTrue(app.buttons[button].waitForExistence(timeout: 10), button)
            app.buttons[button].tap()
            XCTAssertTrue(app.buttons[button].waitForNonExistence(timeout: 10))
            Thread.sleep(forTimeInterval: 1)
            XCTAssertEqual(weight.count, cells, button)
        }
    }

    /// 잠금화면에서 완료하고 앱을 열면, 메뉴로 나가 있었어도 완료한 종목이 펼쳐진 운동 화면이 맨 위에 보인다.
    func testCompletingOutsideShowsThatExercise() {
        for (sets, isFinished) in [(1, false), (2, true)] {
            let app = launch("workout", ["-outside", "\(sets)"])
            let bench = app.buttons["벤치프레스 접기"], incline = app.buttons["인클라인 벤치프레스 접기"]
            XCTAssertTrue(bench.waitForExistence(timeout: 20))
            app.buttons["뒤로"].tap()
            assertSelected("캘린더", in: app)
            app.buttons["설정"].tap()
            XCUIDevice.shared.press(.home)
            Thread.sleep(forTimeInterval: 4)
            app.activate()
            XCTAssertTrue(bench.waitForExistence(timeout: 20), "\(sets)세트")
            let done = app.buttons.matching(NSPredicate(format: "label == %@ AND selected == true", "\(sets + 1)세트 완료")).firstMatch
            XCTAssertTrue(done.waitForExistence(timeout: 10), "\(sets)세트")
            Thread.sleep(forTimeInterval: 1)
            XCTAssertEqual(incline.exists, isFinished)
            XCTAssertTrue(isUsable(bench))
            let top = app.buttons["운동 종료"].frame.maxY
            XCTAssertLessThan(bench.frame.minY - top, 150, "완료한 종목이 위에 보이지 않음")
            XCTAssertGreaterThan(bench.frame.minY, top - 1, "완료한 종목이 머리글에 가려짐")
        }
    }

    /// 휴식음 크기를 끝까지 내리면 꺼지고, 껐다 켜도 남는다.
    func testBeepVolume() {
        let app = launch("settings")
        let slider = app.sliders["휴식음 크기"], preview = app.buttons["들어보기"]
        XCTAssertTrue(slider.waitForExistence(timeout: 20))
        for _ in 0..<5 where !(isUsable(slider) && isUsable(preview)) { app.swipeUp(velocity: .slow) }
        // 손잡이를 잡고 끝까지 끈다. 옆으로 밀어도 메뉴가 넘어가면 안 된다.
        // 화면이 아직 미끄러지는 중이면 첫 손길은 화면을 멈추는 데 쓰인다.
        Thread.sleep(forTimeInterval: 3)
        func drag(from start: CGFloat, to end: CGFloat, hold: TimeInterval = 0.05) {
            slider.coordinate(withNormalizedOffset: CGVector(dx: start, dy: 0.5))
                .press(forDuration: hold, thenDragTo: slider.coordinate(withNormalizedOffset: CGVector(dx: end, dy: 0.5)))
            Thread.sleep(forTimeInterval: 1)
            print("Test Case 확인용 휴식음 \(start)→\(end): \(slider.value ?? "") \(slider.frame)")
            assertSelected("설정", in: app)
        }
        // 빠르게 끌어도, 잡고 있다가 끌어도, 손잡이가 아닌 곳을 끌어도 움직인다.
        for hold in [0.05, 0.5] {
            drag(from: 0.5, to: 1.1, hold: hold)
            XCTAssertTrue(app.staticTexts["100%"].waitForExistence(timeout: 10))
            drag(from: 0.9, to: 0.4, hold: hold)
            XCTAssertFalse(app.staticTexts["100%"].exists)
        }
        drag(from: 0.2, to: 1.1)
        XCTAssertTrue(app.staticTexts["100%"].waitForExistence(timeout: 10))
        preview.tap()
        Thread.sleep(forTimeInterval: 3)
        preview.tap()
        drag(from: 0.94, to: -0.1)
        XCTAssertTrue(app.staticTexts["끔"].waitForExistence(timeout: 10))
        XCTAssertFalse(preview.isEnabled)
        app.terminate()
        app.launch()
        XCTAssertTrue(slider.waitForExistence(timeout: 20))
        XCTAssertTrue(app.staticTexts["끔"].exists)
        for _ in 0..<5 where !isUsable(slider) { app.swipeUp(velocity: .slow) }
        drag(from: 0.06, to: 0.5)
        XCTAssertFalse(app.staticTexts["끔"].exists)
        // 막대에서 위아래로 밀면 화면이 움직인다.
        let before = slider.frame.minY
        let grip = slider.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.5))
        grip.press(forDuration: 0.05, thenDragTo: grip.withOffset(CGVector(dx: 0, dy: -150)))
        Thread.sleep(forTimeInterval: 1)
        XCTAssertNotEqual(slider.frame.minY, before)
    }
}
