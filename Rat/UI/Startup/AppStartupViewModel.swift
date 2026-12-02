import Observation

/// Owns the result of creating the app's persistence services and supports retrying startup.
@MainActor
@Observable
final class AppStartupViewModel {

    // MARK: - Properties

    /// The program list view model when startup succeeds.
    private(set) var programListViewModel: ProgramListViewModel?
    /// The most recent startup error description when startup fails.
    private(set) var startupErrorMessage: String?

    // MARK: Private properties

    private let programListViewModelFactory: @MainActor () throws -> ProgramListViewModel

    // MARK: - Initialization

    /// Creates the startup view model and immediately attempts to create the app's persistence services.
    /// - Parameter programListViewModelFactory: The factory used to create the app's program list view model.
    init(programListViewModelFactory: @escaping @MainActor () throws -> ProgramListViewModel) {
        self.programListViewModelFactory = programListViewModelFactory
        attemptStartup()
    }

    // MARK: - Methods

    /// Attempts to open the app's data again after startup has failed.
    func handleRetryButtonTap() {
        attemptStartup()
    }

    // MARK: Private methods

    private func attemptStartup() {
        do {
            programListViewModel = try programListViewModelFactory()
            startupErrorMessage = nil
        } catch {
            programListViewModel = nil
            startupErrorMessage = error.localizedDescription
        }
    }

}
