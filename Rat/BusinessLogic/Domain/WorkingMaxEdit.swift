/// The effect of edited working weights on one exercise's working max.
struct WorkingMaxEdit: Sendable {

    // MARK: - Properties

    /// The exercise and its percentages when the workout started.
    let original: ExerciseTemplate
    /// The proposed working max in kg, or `nil` if the edits conflict and the max should stay unchanged.
    let proposedMax: Double?

}
