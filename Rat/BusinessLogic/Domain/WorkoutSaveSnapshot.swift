/// A workout's completed sets and the program changes proposed by those same sets.
struct WorkoutSaveSnapshot: Sendable {

    // MARK: - Properties

    /// The history record with the weights and reps actually logged.
    let session: WorkoutSession
    /// Changes to individual rep targets and warm-up weights.
    let setEdits: [SetTemplateEdit]
    /// Proposed working max changes and conflicts, grouped by exercise.
    let workingMaxEdits: [WorkingMaxEdit]

}
