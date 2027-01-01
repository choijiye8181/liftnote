import Foundation

/// 같은 이름으로 했던 지난 날짜를 골라 세트와 무게를 채운다.
extension Library {
    /// 이 운동과 이름이 같고 종목이 하나라도 겹치는 지난 기록. 최근 것부터 `limit`개.
    /// 자유 운동의 기록은 지금 그것으로 채워 두었을 때만 넣는다.
    public func pastLogs(for workout: Workout, limit: Int = 20) -> [WorkoutLog] {
        let names = Set(workout.exercises.map(\.name))
        return Array(logs.filter { log in
            log.name == workout.name && (log.isFree != true || log.id == workout.filledFrom) && log.exercises.contains { names.contains($0.name) }
        }
        .sorted { $0.date > $1.date }.prefix(limit))
    }

    /// 모든 종목의 가장 최근 기록이 한 날의 것이면 그 기록. 종목마다 다른 날이면 nil.
    func commonLastLog(of workout: Workout) -> UUID? {
        guard let last = pastLogs(for: workout, limit: 1).first,
              workout.exercises.allSatisfy({ exercise in lastLog(of: exercise.name).map { $0.id == last.id } ?? true }) else { return nil }
        return last.id
    }

    /// 화면의 ‘지난번’ 칸에 보일 세트. 고른 날에 하지 않은 종목은 가장 최근 것
    public func previousSets(of name: String, in workout: Workout) -> [WorkoutSet]? {
        logs.last { $0.id == workout.filledFrom }?.sets(of: name) ?? lastSets(of: name, inFree: workout.isFree == true)
    }

    /// 고른 날의 세트로 다시 채운다. 완료한 세트와 다 마친 종목은 그대로 두고,
    /// 그날 하지 않은 종목은 가장 최근 기록으로, 한 적이 없는 종목은 적은 그대로 둔다.
    public func refill(_ workout: inout Workout, from log: WorkoutLog) {
        workout.stopHold()
        for index in workout.exercises.indices {
            let old = workout.exercises[index]
            guard old.sets.isEmpty || old.sets.contains(where: { !$0.done }),
                  let sets = log.sets(of: old.name) ?? lastSets(of: old.name, inFree: workout.isFree == true) else { continue }
            let new = exercise(old.name, sets: sets).sets
            workout.exercises[index].sets = (0..<max(new.count, old.sets.count)).compactMap { set in
                if old.sets.indices.contains(set), old.sets[set].done { return old.sets[set] }
                return new.indices.contains(set) ? new[set] : nil
            }
        }
        if workout.next == nil { workout.skipRest() }
        workout.filledFrom = log.id
    }
}

extension WorkoutLog {
    func sets(of name: String) -> [WorkoutSet]? { exercises.first { $0.name == name }?.sets }
}

extension LoggedExercise {
    /// 가장 잘한 세트와 세트 수. 예: "80kg × 5회 · 5세트"
    public var summary: String { (sets.best.map { $0.longText + " · " } ?? "") + "\(sets.count)세트" }
}
