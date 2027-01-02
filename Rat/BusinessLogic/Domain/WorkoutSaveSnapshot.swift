/// A workout's completed sets and the program changes proposed by those same sets.
struct WorkoutSaveSnapshot: Sendable {

    // MARK: - Properties

    /// The history record with the weights and reps actually logged.
    let session: WorkoutSession
    /// Changes to individual rep targets and warm-up weights.
    let setEdits: [SetTemplateEdit]
    /// Proposed working max changes and conflicts, grouped by exercise.
    let workingMaxEdits: [WorkingMaxEdit]

    // MARK: - Methods

    /// Applies only the proposed defaults that haven't been edited since the workout started.
    /// - Parameters:
    ///   - program: The latest program, which may have changed while the workout was being logged or saved.
    ///   - beforeSave: The draft before the write began. Only fields unchanged in both drafts can be updated.
    /// - Returns: A copy of the program with newer edits preserved.
    func applyingEdits(to program: Program, beforeSave: Program? = nil) -> Program {
        let initial = beforeSave ?? program
        guard program.id == session.programID,
              initial.id == program.id,
              let initialDay = initial.dayTemplates.first(where: { $0.id == session.dayTemplateID }),
              let dayIndex = program.dayTemplates.firstIndex(where: { $0.id == session.dayTemplateID }) else {
            return program
        }

        var day = program.dayTemplates[dayIndex]
        for index in day.exerciseTemplates.indices {
            var exercise = day.exerciseTemplates[index]
            guard let initialExercise = initialDay.exerciseTemplates.first(where: { $0.id == exercise.id }) else {
                continue
            }

            if let edit = workingMaxEdits.first(where: { $0.matches(exercise) }),
               edit.matches(initialExercise),
               let proposedMax = edit.proposedMax {
                exercise.max = proposedMax
            }

            for edit in setEdits where edit.exerciseTemplateID == exercise.id {
                guard let initialSet = initialExercise.setTemplates.first(where: { $0.id == edit.original.id }),
                      initialSet.kind == edit.original.kind,
                      let setIndex = exercise.setTemplates.firstIndex(where: { $0.id == edit.original.id }),
                      exercise.setTemplates[setIndex].kind == edit.original.kind else {
                    continue
                }
                if let reps = edit.targetReps,
                   initialSet.targetReps == edit.original.targetReps,
                   exercise.setTemplates[setIndex].targetReps == edit.original.targetReps {
                    exercise.setTemplates[setIndex].targetReps = reps
                }
                if let weight = edit.warmUpWeight,
                   initialSet.warmUpWeight == edit.original.warmUpWeight,
                   exercise.setTemplates[setIndex].warmUpWeight == edit.original.warmUpWeight {
                    exercise.setTemplates[setIndex].warmUpWeight = weight
                }
            }
            day.exerciseTemplates[index] = exercise
        }

        var updated = program
        updated.dayTemplates[dayIndex] = day

        return updated
    }

}
