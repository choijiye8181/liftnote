import Foundation

/// 운동 목록에서 어느 종목을 펼쳐 둘지
extension Workout {
    /// 펼친 종목. 손대지 않았거나 펼친 종목이 모두 목록에서 빠졌으면 지금 할 종목이다.
    public var openIDs: Set<UUID> {
        if let opened, opened.isEmpty || exercises.contains(where: { opened.contains($0.id) }) { return opened }
        return Set((nextID ?? exercises.first?.id).map { [$0] } ?? [])
    }

    private var nextID: UUID? { next.map { exercises[$0.exercise].id } }

    /// 펼치거나 접는다. 다른 종목은 그대로 둔다.
    public mutating func setOpen(_ id: UUID, _ isOpen: Bool) {
        opened = isOpen ? openIDs.union([id]) : openIDs.subtracting([id])
    }

    /// 새로 넣은 종목을 펼친다. 이미 다 마친 종목은 접는다.
    public mutating func openAdded(_ id: UUID) {
        opened = unfinished(openIDs).union([id])
    }

    /// 종목을 다 마쳤으면 접고 다음 종목을 펼친다. 할 종목이 더 없으면 그대로 둔다.
    /// `before`는 세트를 완료하기 전에 펼쳐 두었던 종목
    mutating func closeIfFinished(_ exercise: Exercise, openBefore before: Set<UUID>) {
        guard exercise.isFinished else { return }
        opened = nextID.map { before.subtracting([exercise.id]).union([$0]) } ?? before
    }

    /// 앱 밖에서 세트를 완료했을 때. 다음에 앱을 열면 그 종목이 다 끝났어도 펼쳐진 채로 보이게 한다.
    public mutating func showCompleted(_ id: UUID) {
        opened = unfinished(openIDs).union([id]).union(nextID.map { [$0] } ?? [])
        completedOutside = id
    }

    private func unfinished(_ ids: Set<UUID>) -> Set<UUID> {
        ids.subtracting(exercises.filter(\.isFinished).map(\.id))
    }
}

extension Exercise {
    public var isFinished: Bool { !sets.isEmpty && sets.allSatisfy(\.done) }
}

extension SetField {
    /// `removed` 세트를 지운 뒤에도 이어서 고칠 칸. 고치던 세트를 지웠으면 그 자리에 온 세트로, 마지막이었으면 앞 세트로 간다.
    /// 지우기 전의 `workout`을 준다. 그 종목에 남는 세트가 없으면 nil
    public func afterRemoving(_ removed: Workout.Position, from workout: Workout) -> SetField? {
        guard removed.exercise == position.exercise, workout.contains(removed) else { return self }
        let left = workout.exercises[removed.exercise].sets.count - 1
        guard left > 0 else { return nil }
        var position = position
        if position.set > removed.set { position.set -= 1 }
        position.set = min(position.set, left - 1)
        return SetField(position, kind)
    }
}
