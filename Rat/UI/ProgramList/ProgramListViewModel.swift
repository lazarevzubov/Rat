import Foundation
import Observation

/// Owns the state and persistence calls behind `ProgramListView`.
@MainActor
@Observable
final class ProgramListViewModel {

    // MARK: - Properties

    /// A program being created, presented for editing until it's saved or discarded.
    var newProgram: Program?
    /// The distinct exercise names used across all programs, offered as autocomplete suggestions when editing an exercise's name.
    private(set) var exerciseNameSuggestions = [String]()
    /// The error from the most recent failed operation, if any.
    private(set) var presentedError: Error?
    /// The title for the most recent error alert, if any.
    private(set) var presentedErrorTitle: String?
    /// The currently loaded programs.
    private(set) var programs = [Program]()

    // MARK: Private properties

    private let programService: ProgramService
    private let workoutSessionService: WorkoutSessionService
    @ObservationIgnored
    private var deletedProgramIDs = Set<UUID>()
    @ObservationIgnored
    private var latestProgramSnapshots = [UUID: Program]()
    @ObservationIgnored
    private var programSaveTasks = [UUID: Task<Void, Error>]()
    @ObservationIgnored
    private var programsBeingDeleted = Set<UUID>()

    // MARK: - Initialization

    /// Creates a program list view model.
    /// - Parameters:
    ///   - programService: The service used to load and delete programs.
    ///   - workoutSessionService: The service used to log and fetch workout sessions.
    init(programService: ProgramService, workoutSessionService: WorkoutSessionService) {
        self.programService = programService
        self.workoutSessionService = workoutSessionService
    }

    // MARK: - Methods

    /// Handles a tap on the Add Program button.
    func handleAddProgramButtonTap() {
        newProgram = Program(name: "")
    }

    /// Handles the programs at the given offsets being deleted from the list.
    /// - Parameter offsets: The offsets, within `programs`, of the programs to delete.
    func handleDelete(at offsets: IndexSet) {
        let programsToDelete = offsets.map { programs[$0] }
        programs.remove(atOffsets: offsets)

        programsBeingDeleted.formUnion(programsToDelete.map(\.id))

        Task {
            var failedPrograms = [Program]()
            var deletionError: Error?

            for program in programsToDelete {
                if let saveTask = programSaveTasks[program.id] {
                    _ = try? await saveTask.value
                }
                do {
                    try await programService.delete(programWithID: program.id)

                    deletedProgramIDs.insert(program.id)
                    programsBeingDeleted.remove(program.id)
                    latestProgramSnapshots.removeValue(forKey: program.id)
                    programSaveTasks.removeValue(forKey: program.id)
                    programs.removeAll { $0.id == program.id }
                } catch {
                    programsBeingDeleted.remove(program.id)

                    let latestProgram = latestProgramSnapshots[program.id] ?? program
                    failedPrograms.append(latestProgram)

                    deletionError = deletionError ?? error

                    do {
                        try await persistProgram(latestProgram)
                    } catch {
                        deletionError = deletionError ?? error
                    }
                }
            }

            guard !failedPrograms.isEmpty,
                  let deletionError else {
                return
            }

            let programIDs = Set(programs.map(\.id))
            programs.append(contentsOf: failedPrograms.filter { !programIDs.contains($0.id) })

            programs.sort { $0.name < $1.name }

            presentedErrorTitle = failedPrograms.count == 1 ? "Couldn't delete program" : "Couldn't delete programs"
            presentedError = deletionError
        }
    }

    /// Dismisses the current error alert, if any.
    func dismissPresentedError() {
        presentedError = nil
        presentedErrorTitle = nil
    }

    /// Handles this list's view appearing.
    func handleAppear() async {
        await reloadProgramsAndExerciseNameSuggestions()
    }

    /// Creates a view model for editing the given program.
    /// - Parameter program: The program to edit, or a fresh `Program` to create a new one.
    func makeProgramEditorViewModel(program: Program) -> ProgramEditorViewModel {
        let latestProgram = latestProgramSnapshots[program.id] ?? program
        return ProgramEditorViewModel(
            program: latestProgram,
            programService: programService,
            exerciseNameSuggestions: exerciseNameSuggestions,
            workoutSessionService: workoutSessionService,
            onProgramChanged: { [weak self] in
                self?.cacheEditedProgram($0)
            },
            onPersistProgram: { [weak self] in
                try await self?.persistProgram($0)
            },
            onSaveFailureAfterExit: { [weak self] in
                self?.presentSaveError($0)
            }
        ) { [weak self] in
            await self?.reloadProgramsAndExerciseNameSuggestions()
        }
    }

    // MARK: Private methods

    private func reloadProgramsAndExerciseNameSuggestions() async {
        let pendingSaveTasks = Array(programSaveTasks.values)
        for saveTask in pendingSaveTasks {
            _ = try? await saveTask.value
        }

        async let fetchedPrograms = programService.fetchPrograms()
        async let fetchedExerciseNames = programService.fetchExerciseNames()

        do {
            let loadedPrograms = try await fetchedPrograms
            programs = loadedPrograms.filter {
                !programsBeingDeleted.contains($0.id)
                    && !deletedProgramIDs.contains($0.id)
            }
        } catch {
            presentedErrorTitle = "Couldn't load programs"
            presentedError = error
        }
        exerciseNameSuggestions = (try? await fetchedExerciseNames) ?? []
    }

    private func cacheEditedProgram(_ program: Program) {
        guard !programsBeingDeleted.contains(program.id),
              !deletedProgramIDs.contains(program.id) else {
            return
        }
        latestProgramSnapshots[program.id] = program
    }

    private func persistProgram(_ program: Program) async throws {
        let programID = program.id
        guard !programsBeingDeleted.contains(programID),
              !deletedProgramIDs.contains(programID) else {
            return
        }

        let previousSaveTask = programSaveTasks[programID]

        let saveTask = Task { @MainActor in
            if let previousSaveTask {
                _ = try? await previousSaveTask.value
            }

            guard !programsBeingDeleted.contains(programID),
                  !deletedProgramIDs.contains(programID) else {
                return
            }

            let latestProgram = latestProgramSnapshots[programID] ?? program
            guard !latestProgram.name.trimmingCharacters(in: .whitespaces).isEmpty else {
                return
            }

            try await programService.save(latestProgram)
        }
        programSaveTasks[programID] = saveTask

        try await saveTask.value
    }

    private func presentSaveError(_ error: Error) {
        presentedErrorTitle = "Couldn't save program"
        presentedError = error
    }

}
