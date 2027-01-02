import Foundation
import Observation

/// The current program shared by editors opened from the same list.
@MainActor
@Observable
final class ProgramDraft {

    // MARK: - Properties

    /// The editable program, including changes waiting for autosave.
    var program: Program

    // MARK: - Initialization

    /// Creates a draft from a program.
    /// - Parameter program: The initial editor contents.
    init(program: Program) {
        self.program = program
    }

    // MARK: - Methods

    /// Saves a workout together with the named program, keeping unnamed drafts in memory.
    /// - Parameters:
    ///   - snapshot: The completed workout and its proposed changes.
    ///   - service: The service that commits both records in one transaction.
    /// - Returns: The program written to storage, or `nil` when only history was saved.
    /// - Throws: An error if the workout couldn't be saved.
    func saveWorkout(_ snapshot: WorkoutSaveSnapshot, using service: WorkoutSessionService) async throws -> Program? {
        let beforeSave = program
        let savedProgram = beforeSave.name.trimmingCharacters(in: .whitespaces).isEmpty
            ? nil
            : snapshot.applyingEdits(to: beforeSave)

        try await service.save(snapshot.session, updating: savedProgram)

        program = snapshot.applyingEdits(to: program, beforeSave: beforeSave)

        return savedProgram
    }

}
