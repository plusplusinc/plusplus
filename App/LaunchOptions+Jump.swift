#if DEBUG
import SwiftUI
import WorkoutStore

extension LaunchOptions {
    /// `-play <steps>`: with a workout in progress, what its screen does once it opens, in
    /// order, comma-separated: `wait:<seconds>`, `ms:<milliseconds>`, `log` for a tap on the key,
    /// `jump:<row>`, from
    /// 0, and `unlog` for the newest set.
    static var steps: [(name: String, value: Int?)] {
        (UserDefaults.standard.string(forKey: "play") ?? "").split(separator: ",").map { step in
            let parts = step.split(separator: ":")
            return (String(parts[0]), parts.count > 1 ? Int(parts[1]) : nil)
        }
    }
}

extension WorkoutScreen {
    /// Plays `-play`'s steps.
    func playSteps() async {
        for step in LaunchOptions.steps {
            switch step.name {
            case "wait":
                guard await (try? Task.sleep(for: .seconds(step.value ?? 1))) != nil else { return }
            case "ms":
                let pause = Duration.milliseconds(step.value ?? 0)
                guard await (try? Task.sleep(for: pause)) != nil else { return }
            case "log":
                tapKey()
            case "jump":
                guard let row = step.value, workout.exercises.indices.contains(row) else { break }
                jump(to: workout.exercises[row].id)
            case "unlog":
                session.workoutSession?.sets.last.map { unlog($0.planned) }
            default:
                break
            }
        }
    }
}
#endif
