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

/// 꾹 눌러 순서를 바꿀 때 한 줄씩 접어 보이는 목록의 배치. 누른 줄이 손가락 아래에 오되 화면을 벗어나지 않는다.
public struct ReorderLayout: Equatable {
    public let rowHeight: Double
    public let top: Double
    private let count: Int

    public init(count: Int, from index: Int, touch: Double, height: Double) {
        self.count = count
        // 화면 크기를 아직 모르면 높이가 0일 수 있다.
        rowHeight = Swift.max(1, Swift.min(60, height / Double(Swift.max(count, 1))))
        let wanted = touch - (Double(index) + 0.5) * rowHeight
        top = Swift.max(0, Swift.min(wanted, height - rowHeight * Double(count)))
    }

    /// 손가락 위치가 가리키는 자리
    public func target(at touch: Double) -> Int {
        Swift.max(0, Swift.min(count - 1, Int(((touch - top) / rowHeight).rounded(.down))))
    }

    /// 옮기는 동안 다른 줄들이 비켜난 뒤의 자리
    public func slot(of index: Int, moving from: Int, to target: Int) -> Int {
        if index == from { return target }
        if from < index, index <= target { return index - 1 }
        if target <= index, index < from { return index + 1 }
        return index
    }

    public func center(ofSlot slot: Int) -> Double { top + (Double(slot) + 0.5) * rowHeight }
}
