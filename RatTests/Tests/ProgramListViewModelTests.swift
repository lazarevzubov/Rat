@testable
import Rat
import Testing

@MainActor
struct ProgramListViewModelTests {

    // MARK: - Methods

    @Test
    func handleAppear_succeeds_loadsPrograms() async {
        let service = ProgramStubService()

        let program = Program(name: "Push Pull Legs")
        await service.setPrograms([program])

        let viewModel = ProgramListViewModel(
            programService: service, workoutSessionService: WorkoutSessionStubService()
        )
        await viewModel.handleAppear()

        #expect(viewModel.programs.map(\.id) == [program.id], "The loaded programs are exposed to the view.")
    }

    @Test
    func handleAppear_fails_setsPresentedError() async {
        let service = ProgramStubService()
        await service.setFetchError(TestError())

        let viewModel = ProgramListViewModel(
            programService: service, workoutSessionService: WorkoutSessionStubService()
        )
        await viewModel.handleAppear()

        #expect(
            (viewModel.presentedError is TestError)
                && (viewModel.presentedErrorTitle == "Couldn't load programs"),
            "A failed load records its error and alert title for the view to present."
        )
    }

    @Test
    func handleAppear_succeeds_loadsExerciseNameSuggestions() async {
        let service = ProgramStubService()

        let program = Program(
            name: "Push Pull Legs",
            dayTemplates: [
                DayTemplate(
                    name: "Push",
                    position: 0,
                    exerciseTemplates: [ExerciseTemplate(name: "Bench Press", position: 0, max: 100)]
                )
            ]
        )
        await service.setPrograms([program])

        let viewModel = ProgramListViewModel(
            programService: service, workoutSessionService: WorkoutSessionStubService()
        )
        await viewModel.handleAppear()

        #expect(
            viewModel.exerciseNameSuggestions == ["Bench Press"], "The distinct exercise names are exposed to the view."
        )
    }

    @Test
    func handleAppear_exerciseNameSuggestionsFetchFails_leavesSuggestionsEmpty() async {
        let service = ProgramStubService()
        await service.setFetchExerciseNamesError(TestError())

        let viewModel = ProgramListViewModel(
            programService: service, workoutSessionService: WorkoutSessionStubService()
        )
        await viewModel.handleAppear()

        #expect(viewModel.exerciseNameSuggestions.isEmpty, "A failed suggestions fetch is silently ignored.")
    }

    @Test
    func dismissPresentedError_clearsPresentedError() async {
        let service = ProgramStubService()
        await service.setFetchError(TestError())

        let viewModel = ProgramListViewModel(
            programService: service, workoutSessionService: WorkoutSessionStubService()
        )
        await viewModel.handleAppear()
        viewModel.dismissPresentedError()

        #expect(
            (viewModel.presentedError == nil)
                && (viewModel.presentedErrorTitle == nil),
            "The alert can be dismissed."
        )
    }

    @Test
    func handleAddProgramButtonTap_presentsFreshProgramForEditing() {
        let viewModel = ProgramListViewModel(
            programService: ProgramStubService(), workoutSessionService: WorkoutSessionStubService()
        )
        viewModel.handleAddProgramButtonTap()

        #expect(viewModel.newProgram?.name == "", "A fresh, unnamed program is presented for editing.")
    }

    @Test
    func handleDelete_removesProgramLocally() async {
        let service = ProgramStubService()

        let program = Program(name: "Push Pull Legs")
        await service.setPrograms([program])

        let viewModel = ProgramListViewModel(
            programService: service, workoutSessionService: WorkoutSessionStubService()
        )
        await viewModel.handleAppear()
        viewModel.handleDelete(at: [0])

        #expect(viewModel.programs.isEmpty, "The deleted program no longer appears in the list.")
    }

    @Test
    func handleDelete_deletesProgramFromPersistence() async {
        let service = ProgramStubService()

        let program = Program(name: "Push Pull Legs")
        await service.setPrograms([program])

        let viewModel = ProgramListViewModel(
            programService: service, workoutSessionService: WorkoutSessionStubService()
        )
        await viewModel.handleAppear()

        viewModel.handleDelete(at: [0])
        await waitFor { await !service.deletedIDs.isEmpty }

        #expect(await service.deletedIDs == [program.id], "The deleted program is removed from persistence too.")
    }

    @Test
    func handleDelete_fails_restoresProgramAndPresentsError() async {
        let service = ProgramStubService()

        let program = Program(name: "Zulu")
        await service.setPrograms(
            [
                Program(name: "Alpha"),
                program
            ]
        )

        await service.setDeleteError(TestError(), for: program.id)

        let viewModel = ProgramListViewModel(
            programService: service, workoutSessionService: WorkoutSessionStubService()
        )
        await viewModel.handleAppear()

        viewModel.handleDelete(at: [1])
        await waitFor { viewModel.presentedError is TestError }

        #expect(
            (
                viewModel.programs.map(\.name) == [
                    "Alpha",
                    "Zulu"
                ]
            )
                && (viewModel.presentedErrorTitle == "Couldn't delete program"),
            "A failed deletion restores the program in order and presents its error."
        )
    }

    @Test
    func handleDelete_partiallyFails_restoresOnlyFailedPrograms() async {
        let service = ProgramStubService()

        let legs = Program(name: "Legs")
        let pull = Program(name: "Pull")
        let push = Program(name: "Push")

        await service.setPrograms(
            [
                legs,
                pull,
                push
            ]
        )
        await service.setDeleteError(TestError(), for: pull.id)

        let viewModel = ProgramListViewModel(
            programService: service, workoutSessionService: WorkoutSessionStubService()
        )
        await viewModel.handleAppear()

        viewModel.handleDelete(at: [0, 1, 2])
        await waitFor { viewModel.presentedError is TestError }

        let deletedIDs = await service.deletedIDs
        let persistedIDs = await service.programs.map(\.id)

        #expect(
            (viewModel.programs.map(\.id) == [pull.id])
                && (persistedIDs == [pull.id])
                && (
                    deletedIDs == [
                        legs.id,
                        push.id
                    ]
                )
                && (viewModel.presentedErrorTitle == "Couldn't delete program"),
            "Partial failure keeps successful deletions removed and restores only the failed program."
        )
    }

    @Test
    func makeProgramEditorViewModel_programChange_reloadsList() async {
        let service = ProgramStubService()
        let viewModel = ProgramListViewModel(
            programService: service, workoutSessionService: WorkoutSessionStubService()
        )

        let program = Program(name: "Push Pull Legs")
        let editorViewModel = viewModel.makeProgramEditorViewModel(program: program)

        editorViewModel.program.name = "Updated Program"
        await waitFor {
            viewModel.programs.contains { $0.id == program.id }
        }

        #expect(
            viewModel.programs.first?.name == "Updated Program",
            "Autosaving an edited program refreshes the list with its latest name."
        )
    }

    @Test
    func makeProgramEditorViewModel_reopenedBeforeSave_usesLatestSnapshot() async {
        let service = ProgramStubService()

        let program = Program(name: "Push Pull Legs", dayTemplates: [DayTemplate(name: "Push", position: 0)])
        await service.setPrograms([program])

        let viewModel = ProgramListViewModel(
            programService: service, workoutSessionService: WorkoutSessionStubService()
        )
        await viewModel.handleAppear()

        let firstEditor = viewModel.makeProgramEditorViewModel(program: program)
        firstEditor.program.dayTemplates[0].name = "Updated Day"

        let reopenedEditor = viewModel.makeProgramEditorViewModel(program: program)
        reopenedEditor.program.name = "Updated Program"

        await firstEditor.handleDisappearance()
        await reopenedEditor.handleDisappearance()

        let savedProgram = await service.programs.first { $0.id == program.id }
        #expect(
            (savedProgram?.name == "Updated Program")
                && (savedProgram?.dayTemplates.first?.name == "Updated Day"),
            "Reopening from an old list row preserves both editors' latest changes."
        )
    }

    @Test
    func handleDelete_afterEditorChange_doesNotRecreateProgram() async {
        let service = ProgramStubService()

        let program = Program(name: "Push Pull Legs")
        await service.setPrograms([program])

        let viewModel = ProgramListViewModel(
            programService: service, workoutSessionService: WorkoutSessionStubService()
        )
        await viewModel.handleAppear()

        let editorViewModel = viewModel.makeProgramEditorViewModel(program: program)
        editorViewModel.program.name = "Updated Program"

        viewModel.handleDelete(at: [0])
        await waitFor { await service.deletedIDs == [program.id] }

        await editorViewModel.handleDisappearance()
        #expect(await service.programs.isEmpty, "An editor's delayed save cannot recreate a deleted program.")
    }

    @Test
    func editorExitSave_fails_presentsListError() async {
        let service = ProgramStubService()
        await service.setSaveError(TestError())

        let viewModel = ProgramListViewModel(
            programService: service, workoutSessionService: WorkoutSessionStubService()
        )

        let program = Program(name: "Push Pull Legs")
        let editorViewModel = viewModel.makeProgramEditorViewModel(program: program)

        editorViewModel.program.name = "Updated Program"
        await editorViewModel.handleDisappearance()

        #expect(
            (viewModel.presentedErrorTitle == "Couldn't save program")
                && (viewModel.presentedError is TestError),
            "A failed exit-time save remains visible after the editor closes."
        )
    }

    @Test
    func makeProgramEditorViewModel_passesLoadedExerciseNameSuggestions() async {
        let service = ProgramStubService()

        let existingProgram = Program(
            name: "Push Pull Legs",
            dayTemplates: [
                DayTemplate(
                    name: "Push",
                    position: 0,
                    exerciseTemplates: [ExerciseTemplate(name: "Bench Press", position: 0, max: 100)]
                )
            ]
        )
        await service.setPrograms([existingProgram])

        let viewModel = ProgramListViewModel(
            programService: service, workoutSessionService: WorkoutSessionStubService()
        )
        await viewModel.handleAppear()

        let editorViewModel = viewModel.makeProgramEditorViewModel(program: Program(name: "Upper Lower"))
        #expect(
            editorViewModel.exerciseNameSuggestions == ["Bench Press"],
            "The editor is handed the list's already-loaded exercise name suggestions."
        )
    }

}
