import SwiftUI
import WorkoutCore

/// 종목의 동작 그림. `isAnimated`면 시작과 끝 자세가 한 칸에서 번갈아 보인다.
struct FigureView: View {
    @EnvironmentObject private var store: WorkoutStore
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.isCovered) private var isCovered
    let exercise: String
    var size: CGFloat = 72
    var isAnimated = false
    /// 여러 개를 나란히 놓을 때. 좁은 화면(디스플레이 확대)에서는 `size`보다 작아져 넘치지 않는다.
    var shrinks = false

    /// 자세 하나를 보이는 시간(초)
    private static let hold = 1.0

    var body: some View {
        Group {
            if let picture = CatalogExercise.pictureNames(for: exercise) {
                if let start = picture.start, isAnimated, !isCovered, !reduceMotion {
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
                EquipmentTile(key: store.library.icon(for: exercise), size: size, shrinks: shrinks)
            }
        }
        .modifier(SquareFrame(size: size, shrinks: shrinks))
        .clipShape(RoundedRectangle(cornerRadius: size / 6))
        .accessibilityHidden(true)
    }
}

/// 정사각형 칸. `shrinks`면 자리가 모자랄 때 작아진다.
struct SquareFrame: ViewModifier {
    let size: CGFloat
    let shrinks: Bool

    func body(content: Content) -> some View {
        if shrinks {
            Color.clear.aspectRatio(1, contentMode: .fit).overlay { content }.frame(maxWidth: size, maxHeight: size)
        } else {
            content.frame(width: size, height: size)
        }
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
