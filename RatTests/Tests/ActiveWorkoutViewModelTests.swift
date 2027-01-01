import Foundation
@testable
import Rat
import Testing

@MainActor
struct ActiveWorkoutViewModelTests {

    // MARK: - Methods

    @Test
    func handleAppear_noPriorSession_seedsFirstDay() async {
        let program = Program(
            name: "Push Pull Legs",
            dayTemplates: [
                DayTemplate(name: "Push", position: 0),
                DayTemplate(name: "Pull", position: 1)
            ]
        )
        let viewModel = ActiveWorkoutViewModel(program: program, workoutSessionService: WorkoutSessionStubService())

        await viewModel.handleAppear()
        #expect(viewModel.session?.dayName == "Push", "With no prior session, the first day in the cycle is seeded.")
    }

    @Test
    func handleAppear_emptyDay_disablesSaving() async {
        let program = Program(name: "Push Pull Legs", dayTemplates: [DayTemplate(name: "Push", position: 0)])
        let viewModel = ActiveWorkoutViewModel(program: program, workoutSessionService: WorkoutSessionStubService())

        await viewModel.handleAppear()

        #expect(
            viewModel.dayHasNoSets
                && viewModel.saveButtonDisabled
                && !viewModel.cancelButtonDisabled,
            "A day without sets can be canceled but cannot be saved to advance the cycle."
        )
    }

    @Test
    func handleAppear_workoutAlreadyStarted_preservesCompletionAndEdits() async {
        let viewModel = ActiveWorkoutViewModel(
            program: makePushPullLegsProgram(), workoutSessionService: WorkoutSessionStubService()
        )
        await viewModel.handleAppear()

        addCompletedSet(to: viewModel)
        viewModel.session?.loggedExercises[0].loggedSets[0].weight = 85

        await viewModel.handleAppear()
        #expect(
            (viewModel.session?.loggedExercises.first?.loggedSets.first?.weight == 85)
                && !viewModel.saveButtonDisabled,
            "Returning to an active workout keeps the edited set checked."
        )
    }

    @Test
    func handleAppear_priorSession_seedsNextDayInCycle() async {
        let program = Program(
            name: "Push Pull Legs",
            dayTemplates: [
                DayTemplate(name: "Push", position: 0),
                DayTemplate(name: "Pull", position: 1)
            ]
        )

        let service = WorkoutSessionStubService()
        await service.setSessions(
            [WorkoutSession(programID: program.id, date: .now, dayName: "Push", dayPosition: 0)]
        )

        let viewModel = ActiveWorkoutViewModel(program: program, workoutSessionService: service)
        await viewModel.handleAppear()

        #expect(viewModel.session?.dayName == "Pull", "The day after the most recently logged one is seeded.")
    }

    @Test
    func handleAppear_afterSavingWorkout_seedsNextDayInCycle() async {
        let program = Program(
            name: "Push Pull Legs",
            dayTemplates: [
                DayTemplate(name: "Push", position: 0),
                DayTemplate(name: "Pull", position: 1)
            ]
        )
        let service = WorkoutSessionStubService()
        let firstWorkout = ActiveWorkoutViewModel(program: program, workoutSessionService: service)

        await firstWorkout.handleAppear()
        addCompletedSet(to: firstWorkout)
        firstWorkout.handleSaveButtonTap()
        await waitFor { firstWorkout.didSave }

        let nextWorkout = ActiveWorkoutViewModel(program: program, workoutSessionService: service)
        await nextWorkout.handleAppear()

        #expect(
            firstWorkout.didSave
                && (nextWorkout.session?.dayName == "Pull"),
            "A saved workout becomes fetchable history when starting the next workout."
        )
    }

    @Test
    func handleAppear_priorSessionWasLastDay_wrapsToFirstDay() async {
        let program = Program(
            name: "Push Pull Legs",
            dayTemplates: [
                DayTemplate(name: "Push", position: 0),
                DayTemplate(name: "Pull", position: 1)
            ]
        )

        let service = WorkoutSessionStubService()
        await service.setSessions(
            [WorkoutSession(programID: program.id, date: .now, dayName: "Pull", dayPosition: 1)]
        )

        let viewModel = ActiveWorkoutViewModel(program: program, workoutSessionService: service)
        await viewModel.handleAppear()

        #expect(viewModel.session?.dayName == "Push", "The cycle wraps back to the first day.")
    }

    @Test
    func handleAppear_priorDayMoved_followsItsCurrentPosition() async {
        var program = makePushPullLegsProgram()

        let previousDay = program.dayTemplates[1]
        let expectedDayID = program.dayTemplates[0].id

        program.moveDay(from: IndexSet(integer: 1), to: 0)
        program.dayTemplates[0].name = "Push"

        let viewModel = await makeViewModel(program: program, previousDay: previousDay)
        #expect(viewModel.session?.dayTemplateID == expectedDayID, "The next day follows the moved day by ID.")
    }

    @Test
    func handleAppear_dayBeforePriorDayDeleted_followsPriorDayByID() async {
        var program = makePushPullLegsProgram()

        let previousDay = program.dayTemplates[1]
        let expectedDayID = program.dayTemplates[2].id

        program.deleteDay(at: IndexSet(integer: 0))
        let viewModel = await makeViewModel(program: program, previousDay: previousDay)

        #expect(viewModel.session?.dayTemplateID == expectedDayID, "Deleting an earlier day preserves cycling.")
    }

    @Test
    func handleAppear_priorDayDeleted_usesItsFormerPosition() async {
        var program = makePushPullLegsProgram()

        let previousDay = program.dayTemplates[1]
        let expectedDayID = program.dayTemplates[2].id

        program.deleteDay(at: IndexSet(integer: 1))

        let viewModel = await makeViewModel(program: program, previousDay: previousDay)
        #expect(viewModel.session?.dayTemplateID == expectedDayID, "The next day takes the deleted day's place.")
    }

    @Test
    func handleAppear_lastDayDeleted_wrapsToFirstDay() async {
        var program = makePushPullLegsProgram()

        let previousDay = program.dayTemplates[2]
        let expectedDayID = program.dayTemplates[0].id

        program.deleteDay(at: IndexSet(integer: 2))

        let viewModel = await makeViewModel(program: program, previousDay: previousDay)
        #expect(viewModel.session?.dayTemplateID == expectedDayID, "A deleted last day wraps to the first day.")
    }

    @Test
    func handleAppear_priorDayMovedToEnd_wrapsToFirstDay() async {
        var program = makePushPullLegsProgram()

        let previousDay = program.dayTemplates[1]
        let expectedDayID = program.dayTemplates[0].id

        program.moveDay(from: IndexSet(integer: 1), to: 3)

        let viewModel = await makeViewModel(program: program, previousDay: previousDay)
        #expect(viewModel.session?.dayTemplateID == expectedDayID, "A moved last day wraps to the first day.")
    }

    @Test
    func handleAppear_multipleDaysDeleted_wrapsFormerPosition() async {
        var program = Program(
            name: "Five Days",
            dayTemplates: [
                DayTemplate(name: "One", position: 0),
                DayTemplate(name: "Two", position: 1),
                DayTemplate(name: "Three", position: 2),
                DayTemplate(name: "Four", position: 3),
                DayTemplate(name: "Five", position: 4)
            ]
        )
        let previousDay = program.dayTemplates[3]
        let expectedDayID = program.dayTemplates[4].id

        program.deleteDay(at: IndexSet(integersIn: 1...3))
        let viewModel = await makeViewModel(program: program, previousDay: previousDay)

        #expect(viewModel.session?.dayTemplateID == expectedDayID, "The former position wraps across remaining days.")
    }

    @Test
    func handleAppear_legacyPositionMissing_seedsFirstDay() async {
        let program = Program(name: "Push Pull Legs", dayTemplates: [DayTemplate(name: "Push", position: 0)])
        let expectedDayID = program.dayTemplates[0].id

        let service = WorkoutSessionStubService()
        await service.setSessions(
            [WorkoutSession(programID: program.id, date: .now, dayName: "Pull", dayPosition: 1)]
        )

        let viewModel = ActiveWorkoutViewModel(program: program, workoutSessionService: service)
        await viewModel.handleAppear()

        #expect(viewModel.session?.dayTemplateID == expectedDayID, "A missing legacy position restarts the cycle.")
    }

    @Test
    func handleAppear_seedsLoggedSetsFromTemplates() async {
        let exercise = ExerciseTemplate(
            name: "Bench Press",
            position: 0,
            max: 100,
            setTemplates: [
                SetTemplate(kind: .warmUp, targetReps: 10, position: 0, warmUpWeight: 20),
                SetTemplate(kind: .working, targetReps: 5, position: 1, percentOfMax: 80)
            ]
        )
        let program = Program(
            name: "Push Pull Legs",
            dayTemplates: [DayTemplate(name: "Push", position: 0, exerciseTemplates: [exercise])]
        )

        let viewModel = ActiveWorkoutViewModel(program: program, workoutSessionService: WorkoutSessionStubService())
        await viewModel.handleAppear()

        #expect(
            viewModel.session?.loggedExercises.first?.loggedSets.map(\.weight) == [
                20,
                80
            ],
            "Each logged set is pre-filled with the template's warm-up weight or suggested working weight."
        )
    }

    @Test
    func handleAppear_interveningPullDay_keepsBenchPressReminder() async {
        let exercise = ExerciseTemplate(
            name: "Bench Press",
            position: 0,
            max: 100,
            setTemplates: [SetTemplate(kind: .working, targetReps: 5, position: 0, percentOfMax: 80)]
        )
        let program = Program(
            name: "Push Pull",
            dayTemplates: [
                DayTemplate(name: "Push", position: 0, exerciseTemplates: [exercise]),
                DayTemplate(name: "Pull", position: 1)
            ]
        )

        let service = WorkoutSessionStubService()
        await service.setFlaggedExerciseNames(.success(["Bench Press"]), forProgramWithID: program.id)
        await service.setSessions(
            [
                WorkoutSession(
                    programID: program.id,
                    date: .now,
                    dayName: "Pull",
                    dayPosition: 1,
                    loggedExercises: [LoggedExercise(exerciseName: "Row", position: 0)]
                )
            ]
        )

        let viewModel = ActiveWorkoutViewModel(program: program, workoutSessionService: service)
        await viewModel.handleAppear()

        let seededExercise = viewModel.session?.loggedExercises.first
        #expect(
            (viewModel.session?.dayName == "Push")
                && (viewModel.flaggedExerciseNames == ["Bench Press"])
                && (seededExercise?.increaseNextTime == false)
                && (seededExercise?.loggedSets.first?.weight == 80),
            """
            Push retains the Bench Press reminder after Pull. Its switch starts off and its suggested weight stays \
            unchanged.
            """
        )
    }

    @Test
    func handleAppear_reminderFetchFails_presentsErrorWithoutSeedingWorkout() async {
        let program = makePushPullLegsProgram()

        let service = WorkoutSessionStubService()
        await service.setFlaggedExerciseNames(.failure(TestError()), forProgramWithID: program.id)

        let viewModel = ActiveWorkoutViewModel(program: program, workoutSessionService: service)
        await viewModel.handleAppear()

        #expect(
            (viewModel.presentedError is TestError)
                && (viewModel.session == nil),
            "A failed reminder lookup presents the load error before the workout becomes editable."
        )
    }

    @Test
    func handleAppear_noDayTemplates_doesNotSeedSession() async {
        let program = Program(name: "Push Pull Legs")
        let viewModel = ActiveWorkoutViewModel(program: program, workoutSessionService: WorkoutSessionStubService())

        await viewModel.handleAppear()
        #expect(viewModel.session == nil, "There's no day to seed a session from.")
    }

    @Test
    func handleAppear_fails_setsPresentedError() async {
        let program = Program(name: "Push Pull Legs", dayTemplates: [DayTemplate(name: "Push", position: 0)])

        let service = WorkoutSessionStubService()
        await service.setFetchError(TestError())

        let viewModel = ActiveWorkoutViewModel(program: program, workoutSessionService: service)
        await viewModel.handleAppear()

        #expect(viewModel.presentedError is TestError, "A failed load records the error for the view to present.")
    }

    @Test
    func dismissPresentedError_clearsPresentedError() async {
        let program = Program(name: "Push Pull Legs", dayTemplates: [DayTemplate(name: "Push", position: 0)])

        let service = WorkoutSessionStubService()
        await service.setFetchError(TestError())

        let viewModel = ActiveWorkoutViewModel(program: program, workoutSessionService: service)
        await viewModel.handleAppear()
        viewModel.dismissPresentedError()

        #expect(viewModel.presentedError == nil, "The alert can be dismissed.")
    }

    @Test
    func handleCancelButtonTap_noSession_requestsDismissal() {
        let viewModel = ActiveWorkoutViewModel(
            program: Program(name: "Push Pull Legs"), workoutSessionService: WorkoutSessionStubService()
        )
        viewModel.handleCancelButtonTap()

        #expect(
            viewModel.shouldDismiss
                && !viewModel.didSave
                && !viewModel.showingDiscardConfirmation
                && !viewModel.interactiveDismissDisabled,
            "Cancel dismisses directly when there is no workout to discard."
        )
    }

    @Test
    func handleCancelButtonTap_unchangedEmptySession_requestsConfirmation() async {
        let program = Program(name: "Push Pull Legs", dayTemplates: [DayTemplate(name: "Push", position: 0)])

        let viewModel = ActiveWorkoutViewModel(program: program, workoutSessionService: WorkoutSessionStubService())
        await viewModel.handleAppear()

        viewModel.handleCancelButtonTap()
        #expect(
            viewModel.showingDiscardConfirmation
                && !viewModel.shouldDismiss
                && viewModel.interactiveDismissDisabled,
            "Even an unchanged, empty seeded workout requires an explicit discard decision."
        )
    }

    @Test
    func handleKeepWorkingOutButtonTap_editedSession_preservesValues() async {
        let program = Program(name: "Push Pull Legs", dayTemplates: [DayTemplate(name: "Push", position: 0)])

        let viewModel = ActiveWorkoutViewModel(program: program, workoutSessionService: WorkoutSessionStubService())
        await viewModel.handleAppear()

        let sessionID = viewModel.session?.id
        let editedSet = LoggedSet(kind: .working, weight: 85, reps: 6, position: 0)

        viewModel.session?.loggedExercises = [
            LoggedExercise(exerciseName: "Bench Press", position: 0, loggedSets: [editedSet], increaseNextTime: true)
        ]
        viewModel.handleCancelButtonTap()
        viewModel.handleKeepWorkingOutButtonTap()

        let retainedExercise = viewModel.session?.loggedExercises.first
        let retainedSet = retainedExercise?.loggedSets.first
        #expect(
            !viewModel.showingDiscardConfirmation
                && !viewModel.shouldDismiss
                && viewModel.interactiveDismissDisabled
                && (viewModel.session?.id == sessionID)
                && (retainedExercise?.increaseNextTime == true)
                && (retainedSet?.id == editedSet.id)
                && (retainedSet?.weight == 85)
                && (retainedSet?.reps == 6),
            "Keeping the workout closes confirmation and retains its identity, edits, and reminder flags."
        )
    }

    @Test
    func handleDiscardWorkoutButtonTap_confirmed_requestsDismissalWithoutSaving() async {
        let program = Program(name: "Push Pull Legs", dayTemplates: [DayTemplate(name: "Push", position: 0)])
        let service = WorkoutSessionStubService()

        let viewModel = ActiveWorkoutViewModel(program: program, workoutSessionService: service)
        await viewModel.handleAppear()
        addCompletedSet(to: viewModel)

        viewModel.handleCancelButtonTap()
        viewModel.handleDiscardWorkoutButtonTap()

        let savedSessions = await service.savedSessions
        #expect(
            viewModel.shouldDismiss
                && !viewModel.didSave
                && !viewModel.showingDiscardConfirmation
                && !viewModel.interactiveDismissDisabled
                && savedSessions.isEmpty,
            "Confirmed discard requests dismissal without logging the workout."
        )
    }

    @Test
    func handleDiscardWorkoutButtonTap_dialogAlreadyDismissed_requestsDismissal() async {
        let program = Program(name: "Push Pull Legs", dayTemplates: [DayTemplate(name: "Push", position: 0)])

        let viewModel = ActiveWorkoutViewModel(program: program, workoutSessionService: WorkoutSessionStubService())
        await viewModel.handleAppear()

        viewModel.handleCancelButtonTap()
        viewModel.handleKeepWorkingOutButtonTap()
        viewModel.handleDiscardWorkoutButtonTap()

        #expect(
            viewModel.shouldDismiss
                && !viewModel.didSave,
            "The confirmed discard action still dismisses if the native dialog clears presentation first."
        )
    }

    @Test
    func handleSaveButtonTap_afterDiscard_doesNotStartSaving() async {
        let program = Program(name: "Push Pull Legs", dayTemplates: [DayTemplate(name: "Push", position: 0)])

        let viewModel = ActiveWorkoutViewModel(program: program, workoutSessionService: WorkoutSessionStubService())
        await viewModel.handleAppear()
        addCompletedSet(to: viewModel)

        viewModel.handleCancelButtonTap()
        viewModel.handleDiscardWorkoutButtonTap()
        viewModel.handleSaveButtonTap()
        viewModel.handleCancelButtonTap()

        #expect(
            viewModel.shouldDismiss
                && !viewModel.saving
                && viewModel.saveButtonDisabled
                && viewModel.editingDisabled
                && viewModel.cancelButtonDisabled
                && !viewModel.showingDiscardConfirmation,
            "A discarded workout rejects later save and cancel intents while its sheet is dismissing."
        )
    }

    @Test
    func handleCancelButtonTap_saving_keepsWorkoutProtected() async {
        let program = Program(name: "Push Pull Legs", dayTemplates: [DayTemplate(name: "Push", position: 0)])

        let viewModel = ActiveWorkoutViewModel(program: program, workoutSessionService: WorkoutSessionStubService())
        await viewModel.handleAppear()
        addCompletedSet(to: viewModel)

        viewModel.handleSaveButtonTap()
        viewModel.handleCancelButtonTap()
        viewModel.handleDiscardWorkoutButtonTap()

        #expect(
            viewModel.saving
                && viewModel.cancelButtonDisabled
                && viewModel.interactiveDismissDisabled
                && !viewModel.showingDiscardConfirmation
                && !viewModel.shouldDismiss,
            "A pending save blocks Cancel, discard, and interactive dismissal before its task starts."
        )
    }

    @Test
    func handleCancelButtonTap_afterFailedSave_requestsConfirmation() async {
        let program = Program(name: "Push Pull Legs", dayTemplates: [DayTemplate(name: "Push", position: 0)])

        let service = WorkoutSessionStubService()
        await service.setSaveError(TestError())

        let viewModel = ActiveWorkoutViewModel(program: program, workoutSessionService: service)
        await viewModel.handleAppear()
        addCompletedSet(to: viewModel)

        let sessionID = viewModel.session?.id

        viewModel.handleSaveButtonTap()
        await waitFor { viewModel.presentedError != nil }
        viewModel.dismissPresentedError()
        viewModel.handleCancelButtonTap()

        #expect(
            viewModel.showingDiscardConfirmation
                && !viewModel.cancelButtonDisabled
                && !viewModel.shouldDismiss
                && viewModel.interactiveDismissDisabled
                && (viewModel.session?.id == sessionID),
            "After a save failure, Cancel remains available and the retained workout still requires confirmation."
        )
    }

    @Test
    func handleAppear_afterDirectCancel_doesNotSeedSession() async {
        let program = Program(name: "Push Pull Legs", dayTemplates: [DayTemplate(name: "Push", position: 0)])
        let viewModel = ActiveWorkoutViewModel(program: program, workoutSessionService: WorkoutSessionStubService())

        viewModel.handleCancelButtonTap()
        await viewModel.handleAppear()

        #expect(
            viewModel.shouldDismiss
                && (viewModel.session == nil),
            "Loading cannot create a new workout after Cancel has already requested dismissal."
        )
    }

    @Test
    func makeSaveSnapshot_duplicateExerciseNames_matchesOnlyCheckedSetToItsTemplates() async {
        let warmUp = SetTemplate(kind: .warmUp, targetReps: 8, position: 1, warmUpWeight: 25)
        let benchPress = ExerciseTemplate(
            name: "Bench Press",
            position: 1,
            max: 100,
            setTemplates: [
                warmUp,
                SetTemplate(kind: .warmUp, targetReps: 10, position: 0, warmUpWeight: 20)
            ]
        )
        let day = DayTemplate(
            name: "Push",
            position: 0,
            exerciseTemplates: [
                benchPress,
                ExerciseTemplate(
                    name: "Bench Press",
                    position: 0,
                    max: 80,
                    setTemplates: [SetTemplate(kind: .warmUp, targetReps: 10, position: 0, warmUpWeight: 15)]
                )
            ]
        )
        let program = Program(name: "Push Pull Legs", dayTemplates: [day])

        let viewModel = ActiveWorkoutViewModel(program: program, workoutSessionService: WorkoutSessionStubService())
        await viewModel.handleAppear()

        viewModel.session?.loggedExercises[0].loggedSets[0].reps = 12
        viewModel.session?.loggedExercises[1].loggedSets[0].weight = 22

        if let set = viewModel.session?.loggedExercises[1].loggedSets[1] {
            viewModel.handleCompletionButtonTap(for: set)
        }

        viewModel.session?.loggedExercises[1].loggedSets[1].reps = 7
        viewModel.session?.loggedExercises[1].loggedSets[1].weight = 27.5

        let snapshot = viewModel.makeSaveSnapshot()
        let edit = snapshot?.setEdits.first

        #expect(
            (snapshot?.session.dayTemplateID == day.id)
                && (snapshot?.setEdits.count == 1)
                && (edit?.exerciseTemplateID == benchPress.id)
                && (edit?.original.id == warmUp.id)
                && (edit?.targetReps == 7)
                && (edit?.warmUpWeight == 27.5),
            "Sorting, duplicate exercise names and skipping earlier sets preserve the checked set's source and edits."
        )
    }

    @Test
    func makeSaveSnapshot_revertedEdits_keepsHistoryWithoutChangingDefaults() async {
        let viewModel = await makeViewModelWithWarmUp()
        if let set = viewModel.session?.loggedExercises.first?.loggedSets.first {
            viewModel.handleCompletionButtonTap(for: set)
        }
        viewModel.session?.loggedExercises[0].loggedSets[0].weight = 22.5

        let edited = viewModel.makeSaveSnapshot()

        viewModel.session?.loggedExercises[0].loggedSets[0].weight = 20
        let reverted = viewModel.makeSaveSnapshot()

        #expect(
            (edited?.setEdits.first?.warmUpWeight == 22.5)
                && (reverted?.setEdits.isEmpty == true)
                && (reverted?.session.loggedExercises.first?.loggedSets.first?.weight == 20),
            "Reverting an edit removes the proposed change and keeps the completed set in the new snapshot."
        )
    }

    @Test
    func makeSaveSnapshot_unmatchedSetAtSamePosition_keepsHistoryWithoutChangingDefaults() async {
        let viewModel = await makeViewModelWithWarmUp()

        let replacement = LoggedSet(kind: .warmUp, weight: 30, reps: 6, position: 0)
        viewModel.session?.loggedExercises[0].loggedSets[0] = replacement
        viewModel.handleCompletionButtonTap(for: replacement)

        let snapshot = viewModel.makeSaveSnapshot()
        #expect(
            (snapshot?.session.loggedExercises.first?.loggedSets.first?.id == replacement.id)
                && (snapshot?.setEdits.isEmpty == true),
            "A set with a new ID belongs in history but has no link to the template at the same position."
        )
    }

    @Test
    func makeSaveSnapshot_sameNameOnTwoExercises_proposesIndependentWorkingMaxes() async {
        let first = makeBenchPressWithWorkingSets()
        let second = ExerciseTemplate(
            name: first.name,
            position: 1,
            max: 60,
            setTemplates: [SetTemplate(kind: .working, targetReps: 5, position: 0, percentOfMax: 100)]
        )

        let viewModel = await makeCompletedWorkout(
            exercises: [
                first,
                second
            ]
        )

        viewModel.session?.loggedExercises[0].loggedSets[0].weight = 84
        viewModel.session?.loggedExercises[1].loggedSets[0].weight = 65.25

        let snapshot = viewModel.makeSaveSnapshot()
        let edits = snapshot?.workingMaxEdits
        let weights = snapshot?.session.loggedExercises.flatMap { $0.loggedSets.map(\.weight) }

        #expect(
            (edits?.first { $0.original.id == first.id }?.proposedMax == 105)
                && (edits?.first { $0.original.id == second.id }?.proposedMax == 65.25)
                && (weights == [
                        84.0,
                        60.0,
                        65.25
                    ]),
            "Each exercise uses its own edited weights. The untouched 60% set and exact logged weights stay in history."
        )
    }

    @Test
    func makeSaveSnapshot_conflictingWeights_preservesRepsAndResolvesConflictOnUncheck() async {
        let viewModel = await makeCompletedWorkout(exercises: [makeBenchPressWithWorkingSets()])

        viewModel.session?.loggedExercises[0].loggedSets[0].weight = 84
        viewModel.session?.loggedExercises[0].loggedSets[0].reps = 6
        viewModel.session?.loggedExercises[0].loggedSets[1].weight = 54

        let conflict = viewModel.makeSaveSnapshot()

        if let last = viewModel.session?.loggedExercises.first?.loggedSets.last {
            viewModel.handleCompletionButtonTap(for: last)
        }
        let resolved = viewModel.makeSaveSnapshot()

        #expect(
            (conflict?.workingMaxEdits.count == 1)
                && (conflict?.workingMaxEdits.first?.proposedMax == nil)
                && (conflict?.setEdits.first?.targetReps == 6)
                && (resolved?.workingMaxEdits.first?.proposedMax == 105),
            "Conflicting weights preserve the rep edit. Unchecking the second set leaves only the 80% edit."
        )
    }

    @Test
    func handleSaveButtonTap_lastSetUnchecked_doesNotStartSaving() async {
        let viewModel = ActiveWorkoutViewModel(
            program: makePushPullLegsProgram(), workoutSessionService: WorkoutSessionStubService()
        )
        await viewModel.handleAppear()

        let set = LoggedSet(kind: .working, weight: 80, reps: 5, position: 0)
        viewModel.session?.loggedExercises = [
            LoggedExercise(exerciseName: "Bench Press", position: 0, loggedSets: [set])
        ]


        viewModel.handleCompletionButtonTap(for: set)
        viewModel.handleCompletionButtonTap(for: set)

        viewModel.handleSaveButtonTap()
        #expect(
            viewModel.saveButtonDisabled
                && !viewModel.saving
                && !viewModel.editingDisabled,
            "Unchecking the last set blocks Save and leaves the workout editable."
        )
    }

    @Test
    func handleSaveButtonTap_someSetsCompleted_savesOnlyCheckedSetsAndTheirExercises() async {
        let service = WorkoutSessionStubService()
        let viewModel = ActiveWorkoutViewModel(program: makePushPullLegsProgram(), workoutSessionService: service)
        await viewModel.handleAppear()

        let skipped = LoggedSet(kind: .working, weight: 40, reps: 8, position: 0)

        let warmUp = LoggedSet(kind: .warmUp, weight: 20, reps: 10, position: 0)
        let working = LoggedSet(kind: .working, weight: 80, reps: 5, position: 1)
        let benchPress = LoggedExercise(
            exerciseName: "Bench Press",
            position: 1,
            loggedSets: [
                warmUp,
                working
            ]
        )

        viewModel.session?.loggedExercises = [
            LoggedExercise(exerciseName: "Overhead Press", position: 0, loggedSets: [skipped], increaseNextTime: true),
            benchPress
        ]

        viewModel.handleCompletionButtonTap(for: working)

        viewModel.session?.loggedExercises[1].increaseNextTime = true
        viewModel.session?.loggedExercises[1].loggedSets[1].weight = 85
        viewModel.session?.loggedExercises[1].loggedSets[1].reps = 6

        viewModel.handleSaveButtonTap()
        await waitFor { viewModel.didSave }

        let saved = await service.savedSessions.first
        let exercise = saved?.loggedExercises.first
        let set = exercise?.loggedSets.first

        #expect(
            (saved?.id == viewModel.session?.id)
                && (saved?.loggedExercises.map(\.id) == [benchPress.id])
                && (exercise?.position == 1)
                && (exercise?.increaseNextTime == true)
                && (exercise?.loggedSets.map(\.id) == [working.id])
                && (set?.position == 1)
                && (set?.weight == 85)
                && (set?.reps == 6),
            "The saved subset retains its IDs, positions, reminder, and edits made after checking the set."
        )
    }

    @Test
    func handleSaveButtonTap_succeeds_setsDidSave() async {
        let program = Program(name: "Push Pull Legs", dayTemplates: [DayTemplate(name: "Push", position: 0)])
        let viewModel = ActiveWorkoutViewModel(program: program, workoutSessionService: WorkoutSessionStubService())

        await viewModel.handleAppear()
        addCompletedSet(to: viewModel)
        viewModel.handleSaveButtonTap()

        await waitFor { viewModel.didSave }
        viewModel.handleCancelButtonTap()

        #expect(
            viewModel.didSave
                && viewModel.shouldDismiss
                && !viewModel.showingDiscardConfirmation
                && !viewModel.interactiveDismissDisabled,
            "A successful save dismisses directly and a late Cancel cannot request discard confirmation."
        )
    }

    @Test
    func handleSaveButtonTap_noSession_doesNotStartSaving() {
        let viewModel = ActiveWorkoutViewModel(
            program: Program(name: "Push Pull Legs"), workoutSessionService: WorkoutSessionStubService()
        )
        viewModel.handleSaveButtonTap()

        #expect(
            !viewModel.saving
                && !viewModel.editingDisabled
                && viewModel.saveButtonDisabled,
            "Without a session, Save stays disabled without starting a save or locking editing."
        )
    }

    @Test
    func handleSaveButtonTap_beforeTaskStarts_setsSaving() async {
        let program = Program(name: "Push Pull Legs", dayTemplates: [DayTemplate(name: "Push", position: 0)])
        let viewModel = ActiveWorkoutViewModel(program: program, workoutSessionService: WorkoutSessionStubService())

        await viewModel.handleAppear()
        addCompletedSet(to: viewModel)
        viewModel.handleSaveButtonTap()

        #expect(
            viewModel.saving
                && viewModel.editingDisabled
                && viewModel.saveButtonDisabled,
            "Saving synchronously disables editing and Save before another tap can start a save."
        )
    }

    @Test
    func handleSaveButtonTap_repeatedTaps_persistsSessionOnce() async {
        let program = Program(name: "Push Pull Legs", dayTemplates: [DayTemplate(name: "Push", position: 0)])
        let service = WorkoutSessionStubService()

        let viewModel = ActiveWorkoutViewModel(program: program, workoutSessionService: service)
        await viewModel.handleAppear()
        addCompletedSet(to: viewModel)

        viewModel.handleSaveButtonTap()
        viewModel.handleSaveButtonTap()

        await waitFor { viewModel.didSave }
        #expect(
            await service.savedSessions.map(\.id) == [viewModel.session?.id],
            "Repeated taps persist the active session only once."
        )
    }

    @Test
    func handleSaveButtonTap_sessionChangesBeforeTaskStarts_persistsAcceptedSnapshot() async {
        let program = Program(name: "Push Pull Legs", dayTemplates: [DayTemplate(name: "Push", position: 0)])
        let service = WorkoutSessionStubService()

        let viewModel = ActiveWorkoutViewModel(program: program, workoutSessionService: service)
        await viewModel.handleAppear()
        addCompletedSet(to: viewModel)

        let sessionID = viewModel.session?.id

        viewModel.handleSaveButtonTap()
        viewModel.session = nil

        await waitFor { viewModel.didSave }
        #expect(
            await service.savedSessions.map(\.id) == [sessionID],
            "The save uses the session snapshot accepted when Save was tapped."
        )
    }

    @Test
    func handleSaveButtonTap_succeeds_clearsSaving() async {
        let program = Program(name: "Push Pull Legs", dayTemplates: [DayTemplate(name: "Push", position: 0)])
        let viewModel = ActiveWorkoutViewModel(program: program, workoutSessionService: WorkoutSessionStubService())

        await viewModel.handleAppear()
        addCompletedSet(to: viewModel)
        viewModel.handleSaveButtonTap()

        await waitFor { viewModel.didSave }
        #expect(
            viewModel.didSave
                && !viewModel.saving
                && viewModel.editingDisabled
                && viewModel.saveButtonDisabled,
            "After saving finishes, editing and Save stay disabled until dismissal."
        )
    }

    @Test
    func handleSaveButtonTap_alreadySaved_doesNotStartSavingAgain() async {
        let program = Program(name: "Push Pull Legs", dayTemplates: [DayTemplate(name: "Push", position: 0)])

        let viewModel = ActiveWorkoutViewModel(program: program, workoutSessionService: WorkoutSessionStubService())
        await viewModel.handleAppear()
        addCompletedSet(to: viewModel)

        viewModel.handleSaveButtonTap()
        await waitFor { viewModel.didSave }

        viewModel.handleSaveButtonTap()
        #expect(
            viewModel.didSave
                && !viewModel.saving,
            "A completed session cannot start another save while dismissal is pending."
        )
    }

    @Test
    func handleSaveButtonTap_fails_setsPresentedError() async {
        let program = Program(name: "Push Pull Legs", dayTemplates: [DayTemplate(name: "Push", position: 0)])

        let service = WorkoutSessionStubService()
        await service.setSaveError(TestError())

        let viewModel = ActiveWorkoutViewModel(program: program, workoutSessionService: service)
        await viewModel.handleAppear()
        addCompletedSet(to: viewModel)

        viewModel.handleSaveButtonTap()
        await waitFor { viewModel.presentedError != nil }

        #expect(viewModel.presentedError is TestError, "A failed save records the error for the view to present.")
    }

    @Test
    func handleSaveButtonTap_fails_doesNotSetDidSave() async {
        let program = Program(name: "Push Pull Legs", dayTemplates: [DayTemplate(name: "Push", position: 0)])

        let service = WorkoutSessionStubService()
        await service.setSaveError(TestError())

        let viewModel = ActiveWorkoutViewModel(program: program, workoutSessionService: service)
        await viewModel.handleAppear()
        addCompletedSet(to: viewModel)

        viewModel.handleSaveButtonTap()
        await waitFor { viewModel.presentedError != nil }

        #expect(!viewModel.didSave, "A failed save doesn't tell the view to dismiss.")
    }

    @Test
    func handleSaveButtonTap_fails_clearsSaving() async {
        let program = Program(name: "Push Pull Legs", dayTemplates: [DayTemplate(name: "Push", position: 0)])

        let service = WorkoutSessionStubService()
        await service.setSaveError(TestError())

        let viewModel = ActiveWorkoutViewModel(program: program, workoutSessionService: service)
        await viewModel.handleAppear()
        addCompletedSet(to: viewModel)

        viewModel.handleSaveButtonTap()
        await waitFor { viewModel.presentedError != nil }

        #expect(
            (viewModel.presentedError is TestError)
                && !viewModel.saving
                && !viewModel.editingDisabled
                && !viewModel.saveButtonDisabled,
            "A failed save clears the saving state and enables editing and Save for another attempt."
        )
    }

    @Test
    func handleSaveButtonTap_retryAfterFailure_includesNewlyCompletedSet() async {
        let program = Program(name: "Push Pull Legs", dayTemplates: [DayTemplate(name: "Push", position: 0)])

        let service = WorkoutSessionStubService()
        await service.setSaveError(TestError())

        let viewModel = ActiveWorkoutViewModel(program: program, workoutSessionService: service)
        await viewModel.handleAppear()

        addCompletedSet(to: viewModel)

        let extraSet = LoggedSet(kind: .working, weight: 75, reps: 6, position: 1)
        viewModel.session?.loggedExercises[0].loggedSets.append(extraSet)

        let expectedIDs = viewModel.session?.loggedExercises.first?.loggedSets.map(\.id)

        viewModel.handleSaveButtonTap()
        await waitFor { viewModel.presentedError != nil }

        let didFail = viewModel.presentedError is TestError

        await service.setSaveError(nil)
        viewModel.handleCompletionButtonTap(for: extraSet)
        viewModel.handleSaveButtonTap()

        await waitFor { viewModel.didSave }
        let saved = await service.savedSessions.first
        #expect(
            didFail
                && viewModel.didSave
                && (saved?.loggedExercises.first?.loggedSets.map(\.id) == expectedIDs),
            "A failed save preserves both checked and unchecked sets so the retry can include both."
        )
    }

    @Test
    func handleSaveButtonTap_retryAfterFailure_clearsPresentedError() async {
        let program = Program(name: "Push Pull Legs", dayTemplates: [DayTemplate(name: "Push", position: 0)])

        let service = WorkoutSessionStubService()
        await service.setSaveError(TestError())

        let viewModel = ActiveWorkoutViewModel(program: program, workoutSessionService: service)
        await viewModel.handleAppear()
        addCompletedSet(to: viewModel)

        viewModel.handleSaveButtonTap()
        await waitFor { viewModel.presentedError != nil }

        let didFail = viewModel.presentedError is TestError

        await service.setSaveError(nil)
        viewModel.handleSaveButtonTap()

        #expect(
            didFail
                && (viewModel.presentedError == nil),
            "Starting a retry clears the previous save error."
        )
    }

    // MARK: Private methods

    private func addCompletedSet(to viewModel: ActiveWorkoutViewModel) {
        let set = LoggedSet(kind: .working, weight: 80, reps: 5, position: 0)

        viewModel.session?.loggedExercises.append(
            LoggedExercise(exerciseName: "Bench Press", position: 0, loggedSets: [set])
        )
        viewModel.handleCompletionButtonTap(for: set)
    }

    private func makeBenchPressWithWorkingSets() -> ExerciseTemplate {
        ExerciseTemplate(
            name: "Bench Press",
            position: 0,
            max: 100,
            setTemplates: [
                SetTemplate(kind: .working, targetReps: 5, position: 0, percentOfMax: 80),
                SetTemplate(kind: .working, targetReps: 8, position: 1, percentOfMax: 60)
            ]
        )
    }

    private func makeCompletedWorkout(exercises: [ExerciseTemplate]) async -> ActiveWorkoutViewModel {
        let day = DayTemplate(name: "Push", position: 0, exerciseTemplates: exercises)
        let program = Program(name: "Upper", dayTemplates: [day])

        let viewModel = ActiveWorkoutViewModel(program: program, workoutSessionService: WorkoutSessionStubService())
        await viewModel.handleAppear()

        for set in viewModel.session?.loggedExercises.flatMap(\.loggedSets) ?? [] {
            viewModel.handleCompletionButtonTap(for: set)
        }

        return viewModel
    }

    private func makePushPullLegsProgram() -> Program {
        Program(
            name: "Push Pull Legs",
            dayTemplates: [
                DayTemplate(name: "Push", position: 0),
                DayTemplate(name: "Pull", position: 1),
                DayTemplate(name: "Legs", position: 2)
            ]
        )
    }

    private func makeViewModelWithWarmUp() async -> ActiveWorkoutViewModel {
        let warmUp = SetTemplate(kind: .warmUp, targetReps: 10, position: 0, warmUpWeight: 20)
        let exercise = ExerciseTemplate(name: "Bench Press", position: 0, max: 100, setTemplates: [warmUp])
        let day = DayTemplate(name: "Push", position: 0, exerciseTemplates: [exercise])
        let program = Program(name: "Push Pull Legs", dayTemplates: [day])

        let viewModel = ActiveWorkoutViewModel(program: program, workoutSessionService: WorkoutSessionStubService())
        await viewModel.handleAppear()

        return viewModel
    }

    private func makeViewModel(program: Program, previousDay: DayTemplate) async -> ActiveWorkoutViewModel {
        let service = WorkoutSessionStubService()
        await service.setSessions(
            [
                WorkoutSession(
                    programID: program.id,
                    date: .now,
                    dayName: previousDay.name,
                    dayPosition: previousDay.position,
                    dayTemplateID: previousDay.id
                )
            ]
        )

        let viewModel = ActiveWorkoutViewModel(program: program, workoutSessionService: service)
        await viewModel.handleAppear()

        return viewModel
    }

}
