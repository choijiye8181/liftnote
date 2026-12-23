import AppIntents

// LiveActivityIntent는 앱 프로세스에서 실행된다. 위젯 쪽에는 버튼을 그리기 위한 타입만 필요하다.

// 휴식 비프음을 위해 백그라운드에서 소리를 시작하므로 AudioPlaybackIntent도 따른다.
struct CompleteSetIntent: LiveActivityIntent, AudioPlaybackIntent {
    static var title: LocalizedStringResource = "세트 완료"
    static var isDiscoverable = false

    func perform() async throws -> some IntentResult {
        #if MAIN_APP
        await WorkoutStore.shared.completeFromLockScreen()
        #endif
        return .result()
    }
}

struct AdjustRestIntent: LiveActivityIntent {
    static var title: LocalizedStringResource = "휴식 시간 조절"
    static var isDiscoverable = false

    @Parameter(title: "초") var seconds: Int

    init() {}
    init(seconds: Int) { self.seconds = seconds }

    func perform() async throws -> some IntentResult {
        #if MAIN_APP
        await WorkoutStore.shared.adjustRestFromLockScreen(by: seconds)
        #endif
        return .result()
    }
}

struct SkipRestIntent: LiveActivityIntent {
    static var title: LocalizedStringResource = "휴식 건너뛰기"
    static var isDiscoverable = false

    func perform() async throws -> some IntentResult {
        #if MAIN_APP
        await WorkoutStore.shared.skipRestFromLockScreen()
        #endif
        return .result()
    }
}
