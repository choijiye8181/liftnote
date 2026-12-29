extension Array where Element: Hashable {
    /// 처음 나온 순서대로 한 번씩만. 루틴에는 같은 종목을 한 번만 넣는다.
    public var withoutRepeats: [Element] {
        var seen = Set<Element>()
        return filter { seen.insert($0).inserted }
    }
}

extension Array {
    /// 한 항목을 빼서 `target` 자리에 넣는다. 범위를 벗어나면 그대로 둔다.
    public mutating func moveItem(from index: Int, to target: Int) {
        guard indices.contains(index), indices.contains(target) else { return }
        insert(remove(at: index), at: target)
    }
}

/// 꾹 눌러 순서를 바꿀 때 한 줄씩 접어 보이는 목록의 배치. 누른 줄은 처음부터 손가락 아래에 있고,
/// 손가락이 위나 아래 끝에 가면 목록이 움직여 가려진 줄이 나온다.
public struct ReorderLayout: Equatable {
    public static let rowHeight = 60.0
    /// 목록이 위로 올라간 만큼. 첫 줄이 화면 맨 위에 있으면 0
    public private(set) var offset: Double
    private let count: Int
    private let height: Double

    /// `height`는 아래 바에 가려지는 곳을 뺀 화면 높이
    public init(count: Int, from index: Int, touch: Double, height: Double) {
        self.count = count
        self.height = height
        offset = (Double(index) + 0.5) * Self.rowHeight - touch
    }

    private var end: Double { Swift.max(0, Double(count) * Self.rowHeight - height) }
    /// 위나 아래에 가려진 줄이 있는지
    public var hidesTop: Bool { offset > 0 }
    public var hidesBottom: Bool { offset < end }

    /// 손가락이 끝에 가까울수록 빠르게 목록을 움직인다. `seconds`는 지난번에 부른 뒤 흐른 시간
    public mutating func scroll(touch: Double, seconds: Double) {
        let edge = Swift.min(80, height / 4)
        guard edge > 0 else { return }
        func step(_ depth: Double) -> Double { Swift.min(1, depth / edge) * 520 * seconds }
        if touch < edge, hidesTop {
            offset = Swift.max(0, offset - step(edge - touch))
        } else if touch > height - edge, hidesBottom {
            offset = Swift.min(end, offset + step(touch - height + edge))
        }
    }

    /// 손가락 위치가 가리키는 자리
    public func target(at touch: Double) -> Int {
        Swift.max(0, Swift.min(count - 1, Int(((touch + offset) / Self.rowHeight).rounded(.down))))
    }

    /// 옮기는 동안 다른 줄들이 비켜난 뒤의 자리
    public static func slot(of index: Int, moving from: Int, to target: Int) -> Int {
        if index == from { return target }
        if from < index, index <= target { return index - 1 }
        if target <= index, index < from { return index + 1 }
        return index
    }

    /// 목록 맨 위에서 잰 줄의 가운데
    public static func center(ofSlot slot: Int) -> Double { (Double(slot) + 0.5) * rowHeight }
}
