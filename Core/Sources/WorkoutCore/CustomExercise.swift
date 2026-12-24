import Foundation

extension Library {
    /// 직접 만든 종목을 고친다. 이름을 바꾸면 지난 기록, 루틴, 계획, 메모, 휴식 시간도 새 이름을 따라간다.
    public mutating func updateCustomExercise(_ name: String, to new: CatalogExercise) {
        guard let index = customExercises.firstIndex(where: { $0.name == name }) else { return }
        customExercises[index] = new
        guard new.name != name else { return }
        for log in logs.indices { logs[log].exercises.rename(name, to: new.name) }
        for plan in (plans ?? []).indices { plans![plan].exercises.rename(name, to: new.name) }
        for routine in routines.indices {
            routines[routine].exercises = routines[routine].exercises.map { $0 == name ? new.name : $0 }
        }
        if let memo = memos?.removeValue(forKey: name) { memos?[new.name] = memo }
        if let rest = restSeconds.removeValue(forKey: name) { restSeconds[new.name] = rest }
    }

    /// 직접 만든 종목을 목록, 루틴, 계획에서 지운다. 지난 기록은 남는다.
    public mutating func removeCustomExercise(_ name: String) {
        customExercises.removeAll { $0.name == name }
        for routine in routines.indices { routines[routine].exercises.removeAll { $0 == name } }
        for plan in (plans ?? []).indices { plans![plan].exercises.removeAll { $0.name == name } }
        plans?.removeAll(where: \.exercises.isEmpty)
        memos?[name] = nil
        restSeconds[name] = nil
    }
}

private extension Array where Element == LoggedExercise {
    mutating func rename(_ name: String, to new: String) {
        for index in indices where self[index].name == name { self[index].name = new }
    }
}

extension Workout {
    /// 하고 있는 운동에도 고친 내용을 넣는다. 적는 것은 아직 완료한 세트가 없을 때만 바꾼다.
    public mutating func updateCustomExercise(_ name: String, to new: CatalogExercise) {
        for index in exercises.indices where exercises[index].name == name {
            exercises[index].name = new.name
            let measure = new.measure ?? .weight
            guard (exercises[index].measure ?? .weight) != measure, !exercises[index].sets.contains(where: \.done) else { continue }
            if held?.exercise == index { stopHold() }
            exercises[index].measure = measure
            exercises[index].sets = exercises[index].sets.map(measure.copy)
        }
    }
}
