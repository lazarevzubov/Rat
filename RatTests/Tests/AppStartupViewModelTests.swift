@testable
import Rat
import Testing

@MainActor
struct AppStartupViewModelTests {

    // MARK: - Methods

    @Test
    func init_fails_exposesStartupError() {
        let viewModel = AppStartupViewModel { throw TestError() }
        #expect(
            (viewModel.programListViewModel == nil)
                && (viewModel.startupErrorMessage != nil),
            "A failed initial open leaves the app on its startup failure screen with error details."
        )
    }

    @Test
    func handleRetryButtonTap_succeedsAfterInitialFailure() {
        var startupAttempts = 0

        let viewModel = AppStartupViewModel {
            startupAttempts += 1
            guard startupAttempts > 1 else {
                throw TestError()
            }
            return makeProgramListViewModel()
        }
        viewModel.handleRetryButtonTap()

        #expect(
            (startupAttempts == 2)
                && (viewModel.programListViewModel != nil)
                && (viewModel.startupErrorMessage == nil),
            "Retrying after a transient startup failure opens the app."
        )
    }

    @Test
    func handleRetryButtonTap_fails_keepsStartupFailureVisible() {
        let viewModel = AppStartupViewModel { throw TestError() }
        viewModel.handleRetryButtonTap()

        #expect(
            (viewModel.programListViewModel == nil)
                && (viewModel.startupErrorMessage != nil),
            "A repeated startup failure keeps the app on the failure screen."
        )
    }

    // MARK: Private methods

    private func makeProgramListViewModel() -> ProgramListViewModel {
        ProgramListViewModel(
            programService: ProgramStubService(), workoutSessionService: WorkoutSessionStubService()
        )
    }

}
