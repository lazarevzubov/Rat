/// Changes to an individual set's defaults proposed by a completed workout set.
struct SetTemplateEdit: Sendable {

    // MARK: - Properties

    /// The exercise that contained the set when the workout started.
    let exerciseTemplateID: ExerciseTemplate.ID
    /// The original template, including its ID and the defaults used to seed the set.
    let original: SetTemplate
    /// The new target rep count, or `nil` to leave the target unchanged.
    let targetReps: Int?
    /// The new warm-up weight in kg, or `nil` to leave the weight unchanged.
    let warmUpWeight: Double?

    // MARK: - Initialization

    /// Creates an edit only if the logged set changes at least one of its template's defaults.
    /// - Parameters:
    ///   - loggedSet: The completed set as logged in the workout.
    ///   - exerciseTemplateID: The ID of the exercise that supplied the template.
    ///   - original: The template used to seed the logged set.
    init?(loggedSet: LoggedSet, exerciseTemplateID: ExerciseTemplate.ID, original: SetTemplate) {
        guard loggedSet.kind == original.kind else {
            return nil
        }

        let repsChanged = loggedSet.reps != original.targetReps
        let warmUpWeightChanged = (original.kind == .warmUp)
            && (loggedSet.weight != (original.warmUpWeight ?? .zero))
        guard repsChanged
                  || warmUpWeightChanged else {
            return nil
        }

        self.exerciseTemplateID = exerciseTemplateID
        self.original = original

        targetReps = repsChanged
            ? loggedSet.reps
            : nil
        warmUpWeight = warmUpWeightChanged
            ? loggedSet.weight
            : nil
    }

}
