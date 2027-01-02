@testable
import Rat
import Testing

@MainActor
struct WorkoutProgramSaveTests {

    // MARK: - Properties

    // MARK: Private properties

    private let editor: ProgramEditorViewModel
    private let list: ProgramListViewModel
    private let original: Program
    private let programs = ProgramStubService()
    private let snapshot: WorkoutSaveSnapshot
    private let workouts = WorkoutSessionStubService()

    // MARK: - Initialization

    init() async throws {
        let exercise = ExerciseTemplate(
            name: "Bench Press",
            position: .zero,
            max: 100.0,
            setTemplates: [
                SetTemplate(kind: .warmUp, targetReps: 10, position: .zero, warmUpWeight: 20.0),
                SetTemplate(kind: .working, targetReps: 5, position: 1, percentOfMax: 80)
            ]
        )
        let day = DayTemplate(name: "Push", position: .zero, exerciseTemplates: [exercise])

        original = Program(name: "Strength", dayTemplates: [day])
        await programs.setPrograms([original])

        list = ProgramListViewModel(programService: programs, workoutSessionService: workouts)
        await list.handleAppear()

        editor = list.makeProgramEditorViewModel(program: original)

        let workout = editor.makeActiveWorkoutViewModel()
        await workout.handleAppear()

        workout.session?.loggedExercises[0].loggedSets[0].weight = 25.0
        workout.session?.loggedExercises[0].loggedSets[0].reps = 8
        workout.session?.loggedExercises[0].loggedSets[1].weight = 84.0

        for set in workout.session?.loggedExercises.first?.loggedSets ?? [] {
            workout.handleCompletionButtonTap(for: set)
        }

        guard let snapshot = workout.makeSaveSnapshot() else {
            throw TestError()
        }

        self.snapshot = snapshot
    }

    // MARK: - Methods

    @Test
    func saveWorkout_namedProgram_savesNewMaxWithHistory() async throws {
        try await editor.saveWorkout(snapshot)

        let saved = await workouts.savedPrograms.first
        #expect(saved?.dayTemplates[0].exerciseTemplates[0].max == 105.0, "The save includes the inferred max.")
    }

    @Test
    func saveWorkout_success_updatesList() async throws {
        try await editor.saveWorkout(snapshot)

        let set = list.programs.first?.dayTemplates[0].exerciseTemplates[0].setTemplates[0]
        #expect(set?.targetReps == 8, "The list shows the saved rep target.")
    }

    @Test
    func saveWorkout_newerReps_keepsEditorTarget() async throws {
        let reopened = list.makeProgramEditorViewModel(program: original)
        reopened.program.dayTemplates[0].exerciseTemplates[0].setTemplates[0].targetReps = 12

        try await editor.saveWorkout(snapshot)

        let set = await workouts.savedPrograms.first?.dayTemplates[0].exerciseTemplates[0].setTemplates[0]
        #expect(set?.targetReps == 12, "A newer target in another editor takes precedence over the logged reps.")
    }

    @Test
    func saveWorkout_pendingEditorSave_preservesIndependentWeightChange() async throws {
        let reopened = list.makeProgramEditorViewModel(program: original)
        reopened.program.dayTemplates[0].exerciseTemplates[0].setTemplates[0].targetReps = 12

        try await editor.saveWorkout(snapshot)
        await reopened.handleDisappearance()

        let set = await programs.programs.first?.dayTemplates[0].exerciseTemplates[0].setTemplates[0]
        #expect(set?.warmUpWeight == 25.0, "Flushing the other editor must preserve the workout's warm-up weight.")
    }

    @Test
    func saveWorkout_changedPercentage_ignoresStaleMax() async throws {
        editor.program.dayTemplates[0].exerciseTemplates[0].setTemplates[1].percentOfMax = 70
        try await editor.saveWorkout(snapshot)

        let exercise = await workouts.savedPrograms.first?.dayTemplates[0].exerciseTemplates[0]
        #expect(exercise?.max == 100.0, "A weight logged at 80% cannot determine the max after a change to 70%.")
    }

    @Test
    func saveWorkout_unnamedProgram_savesHistory() async throws {
        editor.program.name = "   "
        try await editor.saveWorkout(snapshot)

        #expect(await workouts.savedSessions.first?.id == snapshot.session.id, "A blank name still allows history.")
    }

    @Test
    func saveWorkout_unnamedProgram_omitsProgram() async throws {
        editor.program.name = ""
        try await editor.saveWorkout(snapshot)

        #expect(await workouts.savedPrograms.isEmpty, "An unnamed draft stays out of the combined save.")
    }

    @Test
    func saveWorkout_draftNamedLater_persistsUpdatedDefaults() async throws {
        editor.program.name = ""
        try await editor.saveWorkout(snapshot)

        editor.program.name = "New program"
        await editor.handleDisappearance()

        let exercise = await programs.programs.first?.dayTemplates[0].exerciseTemplates[0]
        #expect(exercise?.max == 105.0, "Naming the draft persists the max retained in memory.")
    }

    @Test
    func saveWorkout_failure_propagatesError() async {
        await workouts.setSaveError(TestError())
        await #expect(throws: TestError.self, "The workout needs the error to offer a retry.") {
            try await editor.saveWorkout(snapshot)
        }
    }

    @Test
    func saveWorkout_failure_leavesDraftUnchanged() async {
        await workouts.setSaveError(TestError())
        try? await editor.saveWorkout(snapshot)

        let reopened = list.makeProgramEditorViewModel(program: original)
        let exercise = reopened.program.dayTemplates[0].exerciseTemplates[0]

        #expect(exercise.max == 100.0, "A failed workout save must leave the shared max unchanged.")
    }

    @Test
    func saveWorkout_retryAfterFailure_updatesEditor() async throws {
        await workouts.setSaveError(TestError())
        try? await editor.saveWorkout(snapshot)

        await workouts.setSaveError(nil)
        try await editor.saveWorkout(snapshot)

        let exercise = editor.program.dayTemplates[0].exerciseTemplates[0]
        #expect(exercise.max == 105.0, "A failed queue entry must allow a successful retry to update the editor.")
    }

    @Test
    func saveWorkout_deletedProgram_doesNotRecreateProgram() async throws {
        list.handleDelete(at: [.zero])
        await waitFor { await programs.deletedIDs.contains(original.id) }

        try await editor.saveWorkout(snapshot)
        #expect(await workouts.savedPrograms.isEmpty, "A stale editor must never write a deleted program back to disk.")
    }

    @Test
    func applyingEdits_reorderedSets_matchesByID() {
        var reordered = original
        reordered.dayTemplates[0].exerciseTemplates[0].setTemplates.reverse()

        let updated = snapshot.applyingEdits(to: reordered)

        let set = updated.dayTemplates[0].exerciseTemplates[0].setTemplates.last
        #expect(set?.targetReps == 8, "The warm-up target follows the original set through a reorder.")
    }

    @Test(
        arguments: [
            8,
            12
        ]
    )
    func applyingEdits_targetRevertedDuringSave_keepsRevertedValue(reps: Int) {
        var edited = original
        edited.dayTemplates[0].exerciseTemplates[0].setTemplates[0].targetReps = reps

        let updated = snapshot.applyingEdits(to: original, beforeSave: edited)
        let set = updated.dayTemplates[0].exerciseTemplates[0].setTemplates[0]

        #expect(set.targetReps == 10, "Reverting to 10 reps must win even when the prior target matched the workout.")
    }

    @Test
    func applyingEdits_repsChangedDuringSave_preservesLaterEdit() {
        var latest = original
        latest.dayTemplates[0].exerciseTemplates[0].setTemplates[0].targetReps = 12

        let updated = snapshot.applyingEdits(to: latest, beforeSave: original)
        let set = updated.dayTemplates[0].exerciseTemplates[0].setTemplates[0]

        #expect(set.targetReps == 12, "Publishing a save cannot overwrite a target edited while the write was pending.")
    }

}
