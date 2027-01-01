import Foundation
@testable
import Rat

actor WorkoutSessionStubService: WorkoutSessionService {

    // MARK: - Properties

    private(set) var savedPrograms = [Program]()
    private(set) var savedSessions = [WorkoutSession]()

    // MARK: Private methods

    private var fetchError: Error?
    private var flaggedExerciseNames = [UUID: Result<Set<String>, Error>]()
    private var saveError: Error?
    private var sessions = [WorkoutSession]()

    // MARK: - Methods

    func setSessions(_ sessions: [WorkoutSession]) {
        self.sessions = sessions
    }

    func setFetchError(_ error: Error?) {
        fetchError = error
    }

    func setFlaggedExerciseNames(_ result: Result<Set<String>, Error>, forProgramWithID programID: UUID) {
        flaggedExerciseNames[programID] = result
    }

    func setSaveError(_ error: Error?) {
        saveError = error
    }

    // MARK: WorkoutSessionService protocol methods

    nonisolated func fetchFlaggedExerciseNames(forProgramWithID programID: UUID) async throws -> Set<String> {
        try await flaggedExerciseNames[programID]?.get() ?? []
    }

    func fetchMostRecentSession(forProgramWithID programID: UUID) throws -> WorkoutSession? {
        if let fetchError {
            throw fetchError
        }
        return sessions.filter { $0.programID == programID }.max { $0.date < $1.date }
    }

    func save(_ session: WorkoutSession, updating program: Program?) throws {
        if let saveError {
            throw saveError
        }

        sessions.removeAll { $0.id == session.id }

        sessions.append(session)
        savedSessions.append(session)

        if let program {
            savedPrograms.append(program)
        }
    }

}
