import ActivityKit
import AppIntents
import SwiftUI
import WidgetKit

@main
struct LiftNoteWidgetBundle: WidgetBundle {
    var body: some Widget { WorkoutLiveActivity() }
}

struct WorkoutLiveActivity: Widget {
    var body: some WidgetConfiguration {
        ActivityConfiguration(for: WorkoutAttributes.self) { context in
            LockScreenView(workoutName: context.attributes.workoutName, state: context.state, isStale: context.isStale)
                // 글자와 바탕이 항상 같은 밝기 모드를 따르도록 바탕도 직접 칠한다.
                .background(Color.card)
                .activityBackgroundTint(.card)
                .activitySystemActionForegroundColor(.accentText)
        } dynamicIsland: { context in
            DynamicIsland {
                DynamicIslandExpandedRegion(.center) {
                    Text(context.state.exercise).font(.headline)
                }
                DynamicIslandExpandedRegion(.bottom) {
                    if let rest = context.state.activeRest(isStale: context.isStale) {
                        Text(timerInterval: rest, countsDown: true)
                            .font(.title.bold().monospacedDigit())
                            .multilineTextAlignment(.center)
                    } else if !context.state.finished {
                        Button(intent: CompleteSetIntent()) { Text("완료") }
                    }
                }
            } compactLeading: {
                Image(systemName: "dumbbell.fill")
            } compactTrailing: {
                if let rest = context.state.activeRest(isStale: context.isStale) {
                    Text(timerInterval: rest, countsDown: true)
                        .monospacedDigit()
                        .frame(width: 44)
                } else {
                    Text("운동")
                }
            } minimal: {
                Image(systemName: "dumbbell.fill")
            }
        }
    }
}
