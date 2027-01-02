import Foundation
import Observation

/// Owns the state, business logic, and persistence calls behind `ProgramEditorView`.
@MainActor
@Observable
final class ProgramEditorViewModel {

    // MARK: - Properties

    /// The distinct exercise names used across all programs, offered as autocomplete suggestions when editing an exercise's name.
    let exerciseNameSuggestions: [String]
    /// The program being edited, or a fresh, unsaved `Program`.
    var program: Program {
        get { draft.program }
        set {
            draft.program = newValue
            changeRevision += 1

            scheduleAutosave()
        }
    }
    /// Whether the workout-logging screen should be presented for the program being edited.
    var startingWorkout = false
    /// The error from the most recent failed save, if any.
    private(set) var saveError: Error?

    // MARK: Private properties

    private let autosaveDelay: Duration
    private let draft: ProgramDraft
    private let onPersistProgram: (WorkoutSaveSnapshot?) async throws -> Void
    private let onSave: () async -> Void
    private let onSaveFailureAfterExit: ((Error) -> Void)?
    private let workoutSessionService: WorkoutSessionService
    private var changeRevision = 0
    private var savedRevision = 0
    private var saveTask: Task<Void, Never>?

    // MARK: - Initialization

    /// Creates an editor that shares its draft and save queue with the program list.
    /// - Parameters:
    ///   - draft: The latest editable program.
    ///   - exerciseNameSuggestions: Names available for autocomplete.
    ///   - autosaveDelay: How long to wait after an edit before saving.
    ///   - workoutSessionService: The service used to load workout history.
    ///   - onPersistProgram: Saves the latest draft, optionally together with a workout.
    ///   - onSaveFailureAfterExit: Called when the final save fails after the editor leaves the screen.
    ///   - onSave: Awaited after a successful editor autosave.
    init(
        draft: ProgramDraft,
        exerciseNameSuggestions: [String],
        autosaveDelay: Duration = .milliseconds(500),
        workoutSessionService: WorkoutSessionService,
        onPersistProgram: @escaping (WorkoutSaveSnapshot?) async throws -> Void,
        onSaveFailureAfterExit: ((Error) -> Void)? = nil,
        onSave: @escaping () async -> Void
    ) {
        self.draft = draft
        self.exerciseNameSuggestions = exerciseNameSuggestions
        self.autosaveDelay = autosaveDelay
        self.workoutSessionService = workoutSessionService
        self.onPersistProgram = onPersistProgram
        self.onSaveFailureAfterExit = onSaveFailureAfterExit
        self.onSave = onSave
    }

    /// Creates a standalone editor without a program list.
    /// - Parameters:
    ///   - program: The program to edit, or a fresh `Program` to create a new one.
    ///   - programService: The service used to persist the program.
    ///   - exerciseNameSuggestions: The distinct exercise names used across all programs, for autocomplete.
    ///   - autosaveDelay: How long to wait after an edit before persisting, so rapid edits (e.g., typing) share one save.
    ///   - workoutSessionService: The service used to log a workout against the program being edited.
    ///   - onSave: Awaited after the program has been successfully saved.
    convenience init(
        program: Program,
        programService: ProgramService,
        exerciseNameSuggestions: [String],
        autosaveDelay: Duration = .milliseconds(500),
        workoutSessionService: WorkoutSessionService,
        onSave: @escaping () async -> Void
    ) {
        let draft = ProgramDraft(program: program)
        self.init(
            draft: draft,
            exerciseNameSuggestions: exerciseNameSuggestions,
            autosaveDelay: autosaveDelay,
            workoutSessionService: workoutSessionService,
            onPersistProgram: {
                if let workout = $0 {
                    _ = try await draft.saveWorkout(workout, using: workoutSessionService)
                } else {
                    try await programService.save(draft.program)
                }
            },
            onSave: onSave
        )
    }

    // MARK: - Methods

    /// Handles a tap on the Add Day button.
    func handleAddDayButtonTap() {
        program.addDay()
    }

    /// Handles the days at the given offsets being deleted from the list.
    /// - Parameter offsets: The offsets, within `program.dayTemplates`, of the days to remove.
    func handleDeleteDay(at offsets: IndexSet) {
        program.deleteDay(at: offsets)
    }

    /// Dismisses the current save error, if any.
    func dismissSaveError() {
        saveError = nil
    }

    /// Handles a tap on the Start Workout button.
    func handleStartWorkoutButtonTap() {
        startingWorkout = true
    }

    /// Creates a view model for logging a workout against the program being edited.
    func makeActiveWorkoutViewModel() -> ActiveWorkoutViewModel {
        ActiveWorkoutViewModel(program: program, workoutSessionService: workoutSessionService)
    }

    /// Saves a completed workout and applies its accepted changes to the shared draft.
    /// - Parameter snapshot: The checked sets and proposed changes captured when Save was tapped.
    /// - Throws: An error if the workout couldn't be saved.
    func saveWorkout(_ snapshot: WorkoutSaveSnapshot) async throws {
        try await onPersistProgram(snapshot)
    }

    /// Handles the days at the given offsets being reordered in the list.
    /// - Parameters:
    ///   - source: The offsets, within `program.dayTemplates`, of the days to move.
    ///   - destination: The offset to move the days to.
    func handleMoveDay(from source: IndexSet, to destination: Int) {
        program.moveDay(from: source, to: destination)
    }

    /// Filters `exerciseNameSuggestions` down to those matching the given, partially-typed exercise name.
    /// - Parameter name: The exercise name currently being typed.
    /// - Returns: Up to 5 suggestions containing `name`, excluding one identical to it.
    func filteredExerciseNameSuggestions(matching name: String) -> [String] {
        let trimmedName = name.trimmingCharacters(in: .whitespaces)
        guard !trimmedName.isEmpty else {
            return []
        }

        return Array(
            exerciseNameSuggestions
                .filter {
                    $0.localizedStandardContains(trimmedName)
                        && ($0.localizedCaseInsensitiveCompare(trimmedName) != .orderedSame)
                }
                .prefix(5)
        )
    }

    /// Finishes saving this editor's latest named program before it leaves the screen.
    func handleDisappearance() async {
        guard changeRevision > savedRevision else {
            return
        }

        saveTask?.cancel()

        await saveTask?.value
        await saveProgramIfNeeded()

        if let saveError {
            onSaveFailureAfterExit?(saveError)
        }
    }

    // MARK: Private methods

    private func scheduleAutosave() {
        saveTask?.cancel()
        saveTask = Task { [weak self] in
            guard let self else {
                return
            }

            do {
                try await Task.sleep(for: autosaveDelay)
            } catch {
                return
            }
            await saveProgramIfNeeded()
        }
    }

    private func saveProgramIfNeeded() async {
        guard changeRevision > savedRevision,
              !program.name.trimmingCharacters(in: .whitespaces).isEmpty else {
            return
        }

        let revision = changeRevision
        do {
            try await onPersistProgram(nil)

            savedRevision = max(savedRevision, revision)
            saveError = nil

            await onSave()
        } catch {
            saveError = error
        }
    }

}
