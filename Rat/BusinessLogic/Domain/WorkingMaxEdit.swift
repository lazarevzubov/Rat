/// The effect of edited working weights on one exercise's working max.
struct WorkingMaxEdit: Sendable {

    // MARK: - Properties

    /// The exercise and its percentages when the workout started.
    let original: ExerciseTemplate
    /// The proposed working max in kg, or `nil` if the edits conflict and the max should stay unchanged.
    let proposedMax: Double?
    /// The working sets whose edited weights contributed to this proposal.
    let sourceSets: [SetTemplate]

    // MARK: - Methods

    /// Checks whether the original max and the percentages used to infer its replacement still apply.
    /// - Parameter exercise: The latest exercise template.
    /// - Returns: Whether the exercise still matches the inputs to this proposal.
    func matches(_ exercise: ExerciseTemplate) -> Bool {
        guard exercise.id == original.id,
              exercise.max == original.max else {
            return false
        }
        return sourceSets.allSatisfy { source in
            let set = exercise.setTemplates.first { $0.id == source.id }
            return (set?.kind == .working)
                && (set?.percentOfMax == source.percentOfMax)
        }
    }

}
