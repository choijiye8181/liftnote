import Foundation

/// 날짜를 정해 미리 짜 둔 운동. 하루에 하나만 둔다.
public struct WorkoutPlan: Codable, Equatable, Identifiable {
    public var id = UUID()
    public var date: Date
    public var name: String
    public var exercises: [LoggedExercise]
}

extension Library {
    public func plan(on day: Date, calendar: Calendar = .current) -> WorkoutPlan? {
        plans?.first { calendar.isDate($0.date, inSameDayAs: day) }
    }

    /// 짜고 있던 운동을 그 날짜의 계획으로 저장한다. 이미 있으면 바꾼다.
    public mutating func setPlan(_ workout: Workout, on day: Date, calendar: Calendar = .current) {
        removePlan(on: day, calendar: calendar)
        let exercises = workout.exercises.map { exercise in
            LoggedExercise(name: exercise.name, sets: exercise.sets.map { WorkoutSet(kg: $0.kg, reps: $0.reps) })
        }
        plans = (plans ?? []) + [WorkoutPlan(date: calendar.startOfDay(for: day), name: workout.name, exercises: exercises)]
    }

    public mutating func removePlan(on day: Date, calendar: Calendar = .current) {
        plans?.removeAll { calendar.isDate($0.date, inSameDayAs: day) }
    }

    public func newWorkout(from plan: WorkoutPlan) -> Workout {
        var workout = Workout(name: plan.name, exercises: plan.exercises.map {
            Exercise(name: $0.name, restSeconds: rest(for: $0.name), sets: $0.sets)
        })
        workout.plannedFor = plan.date
        return workout
    }
}

extension Workout {
    /// 아직 오지 않은 날의 계획인지. 이때는 시작할 수 없고 저장만 한다.
    public func isAhead(of now: Date, calendar: Calendar = .current) -> Bool {
        guard !isStarted, let plannedFor else { return false }
        return calendar.startOfDay(for: plannedFor) > calendar.startOfDay(for: now)
    }
}
