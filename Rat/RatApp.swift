import SwiftData
import SwiftUI

/// The app's entry point.
@main
struct RatApp: App {

    // MARK: - Properties

    // MARK: App protocol properties

    var body: some Scene {
        WindowGroup {
            if let programListViewModel = startupViewModel.programListViewModel {
                ContentView(viewModel: programListViewModel)
            } else {
                StartupFailureView(errorMessage: startupViewModel.startupErrorMessage ?? "Unknown startup error.") {
                    startupViewModel.handleRetryButtonTap()
                }
            }
        }
    }

    // MARK: Private properties

    @State
    private var startupViewModel: AppStartupViewModel

    // MARK: - Initialization

    /// Creates the app and attempts to open its saved data.
    init() {
        _startupViewModel = State(initialValue: AppStartupViewModel { try Self.makeProgramListViewModel() })
    }

    // MARK: Private methods

    private static func makeProgramListViewModel() throws -> ProgramListViewModel {
#if DEBUG
        let storedInMemory = ProcessInfo.processInfo.environment["TEST"] != nil
#else
        let storedInMemory = false
#endif
        let schema = Schema(
            [
                ProgramEntity.self,
                DayTemplateEntity.self,
                ExerciseTemplateEntity.self,
                SetTemplateEntity.self,
                WorkoutSessionEntity.self,
                LoggedExerciseEntity.self,
                LoggedSetEntity.self
            ]
        )
        let configuration = ModelConfiguration(schema: schema, isStoredInMemoryOnly: storedInMemory)

        let modelContainer = try ModelContainerFactory.makeModelContainer(schema: schema, configuration: configuration)

        let programService = ProgramPersistenceService(modelContainer: modelContainer)
        let workoutSessionService = WorkoutSessionPersistenceService(modelContainer: modelContainer)

        return ProgramListViewModel(
            programService: programService, workoutSessionService: workoutSessionService
        )
    }

}
