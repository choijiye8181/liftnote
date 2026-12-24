import SwiftUI
import WorkoutCore

/// 종목의 동작 그림. `isAnimated`면 시작과 끝 자세가 한 칸에서 번갈아 보인다.
struct FigureView: View {
    @EnvironmentObject private var store: WorkoutStore
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    let exercise: String
    var size: CGFloat = 72
    var isAnimated = false

    /// 자세 하나를 보이는 시간(초)
    private static let hold = 1.0

    var body: some View {
        Group {
            if let picture = CatalogExercise.pictureNames(for: exercise) {
                if let start = picture.start, isAnimated, !reduceMotion {
                    // 시각으로 정해서 화면의 모든 그림이 함께 바뀐다.
                    TimelineView(.periodic(from: Date(timeIntervalSinceReferenceDate: 0), by: Self.hold)) { context in
                        let isEnd = Int(context.date.timeIntervalSinceReferenceDate / Self.hold) % 2 == 1
                        ZStack {
                            Image(start).resizable()
                            Image(picture.end).resizable().opacity(isEnd ? 1 : 0)
                        }
                        .animation(.easeInOut(duration: 0.3), value: isEnd)
                    }
                } else {
                    Image(picture.end).resizable()
                }
            } else {
                EquipmentIcon.image(store.library.icon(for: exercise))
                    .resizable().scaledToFit()
                    .padding(size * 0.16)
                    .foregroundStyle(Color.ink)
                    .frame(width: size, height: size)
                    .background(Color.control)
            }
        }
        .frame(width: size, height: size)
        .clipShape(RoundedRectangle(cornerRadius: size / 6))
        .accessibilityHidden(true)
    }
}

/// 화면 밝기 모드
enum Appearance: String, CaseIterable {
    case system = "자동", light = "밝게", dark = "어둡게"

    var scheme: ColorScheme? {
        switch self {
        case .system: nil
        case .light: .light
        case .dark: .dark
        }
    }
}
