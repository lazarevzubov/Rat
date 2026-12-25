import Foundation
@testable
import Rat
import SwiftData
import Testing

@Suite(.serialized)
struct DayIdentityMigrationProbeTests {

    // MARK: - Methods

    @Test
    func fetchPrograms_afterUpgrade_preservesName() async throws {
        let program = Program(name: "Migration Program")
        let container = try makeContainer(for: #function)

#if DAY_IDENTITY_BASELINE
        try await ProgramPersistenceService(modelContainer: container).save(program)
#endif

        let fetched = try await fetchProgram(in: container)
        #expect(fetched.name == program.name, "The saved program retains its name.")
    }

    @Test
    func fetchPrograms_afterUpgrade_preservesIdentifier() async throws {
        let expectedID = try makeIdentifier("00000000-0000-0000-0000-000000000001")
        let program = Program(name: "Migration Program", id: expectedID)

        let container = try makeContainer(for: #function)

#if DAY_IDENTITY_BASELINE
        try await ProgramPersistenceService(modelContainer: container).save(program)
#endif

        let fetched = try await fetchProgram(in: container)
        #expect(fetched.id == expectedID, "The saved program retains its identifier.")
    }

    @Test
    func fetchPrograms_afterUpgrade_preservesDayIdentifiers() async throws {
        let pushID = try makeIdentifier("00000000-0000-0000-0000-000000000002")
        let push = DayTemplate(name: "Push", position: .zero, id: pushID)

        let pullID = try makeIdentifier("00000000-0000-0000-0000-000000000003")
        let pull = DayTemplate(name: "Pull", position: 1, id: pullID)

        let program = Program(
            name: "Migration Program",
            dayTemplates: [
                push,
                pull
            ]
        )
        let container = try makeContainer(for: #function)

#if DAY_IDENTITY_BASELINE
        try await ProgramPersistenceService(modelContainer: container).save(program)
#endif

        let fetched = try await fetchProgram(in: container)
        #expect(
            fetched.dayTemplates.map(\.id) == program.dayTemplates.map(\.id), "The saved days retain their identifiers."
        )
    }

    @Test
    func fetchPrograms_afterUpgrade_preservesWorkingPercentage() async throws {
        let setTemplate = SetTemplate(kind: .working, targetReps: 5, position: .zero, percentOfMax: 80)
        let exercise = ExerciseTemplate(name: "Bench", position: .zero, max: 100.0, setTemplates: [setTemplate])
        let day = DayTemplate(name: "Push", position: .zero, exerciseTemplates: [exercise])
        let program = Program(name: "Migration Program", dayTemplates: [day])

        let container = try makeContainer(for: #function)

#if DAY_IDENTITY_BASELINE
        try await ProgramPersistenceService(modelContainer: container).save(program)
#endif

        let fetched = try await fetchProgram(in: container)
        let percentage = fetched.dayTemplates.first?.exerciseTemplates.first?.setTemplates.first?.percentOfMax

        #expect(percentage == setTemplate.percentOfMax, "The saved template retains its working percentage.")
    }

    @Test
    func fetchMostRecentSession_afterUpgrade_preservesIdentifier() async throws {
        let program = Program(name: "Migration Program", id: try makeIdentifier("00000000-0000-0000-0000-000000000001"))
        let expectedID = try makeIdentifier("00000000-0000-0000-0000-000000000004")

        let session = WorkoutSession(
            programID: program.id,
            date: Date(timeIntervalSince1970: .zero),
            dayName: "Push",
            dayPosition: .zero,
            id: expectedID
        )

        let container = try makeContainer(for: #function)

#if DAY_IDENTITY_BASELINE
        try await save(program: program, session: session, in: container)
#endif

        let fetched = try await fetchSession(in: container)
        #expect(fetched.id == expectedID, "The saved workout retains its identifier.")
    }

    @Test
    func fetchMostRecentSession_afterUpgrade_preservesLoggedWeight() async throws {
        let program = Program(name: "Migration Program", id: try makeIdentifier("00000000-0000-0000-0000-000000000001"))

        let loggedSet = LoggedSet(kind: .working, weight: 80.0, reps: 5, position: .zero)
        let exercise = LoggedExercise(exerciseName: "Bench", position: .zero, loggedSets: [loggedSet])

        let session = WorkoutSession(
            programID: program.id,
            date: Date(timeIntervalSince1970: .zero),
            dayName: "Push",
            dayPosition: .zero,
            loggedExercises: [exercise]
        )

        let container = try makeContainer(for: #function)

#if DAY_IDENTITY_BASELINE
        try await save(program: program, session: session, in: container)
#endif

        let fetched = try await fetchSession(in: container)
        let weight = fetched.loggedExercises.first?.loggedSets.first?.weight

        #expect(weight == loggedSet.weight, "The saved workout retains its logged weight.")
    }

    @Test
    func fetchMostRecentSession_afterUpgrade_clearsSetReminderAndPreservesHistory() async throws {
        let programID = try makeIdentifier("00000000-0000-0000-0000-000000000001")
        let dayID = try makeIdentifier("00000000-0000-0000-0000-000000000002")
        let sessionID = try makeIdentifier("00000000-0000-0000-0000-000000000004")
        let exerciseID = try makeIdentifier("00000000-0000-0000-0000-000000000005")
        let setID = try makeIdentifier("00000000-0000-0000-0000-000000000006")
        let container = try makeContainer(for: #function)

#if DAY_IDENTITY_BASELINE
        let day = DayTemplate(name: "Push", position: .zero, id: dayID)
        let program = Program(name: "Migration Program", dayTemplates: [day], id: programID)

        let loggedSet = LoggedSet(
            kind: .working, weight: 82.5, reps: 6, position: .zero, increaseNextTime: true, id: setID
        )

        var session = WorkoutSession(
            programID: program.id,
            date: Date(timeIntervalSince1970: .zero),
            dayName: day.name,
            dayPosition: day.position,
            id: sessionID
        )
#if BASELINE_HAS_DAY_TEMPLATE_ID
        session.dayTemplateID = day.id
#endif
        session.loggedExercises = [
            LoggedExercise(exerciseName: "Bench", position: .zero, loggedSets: [loggedSet], id: exerciseID)
        ]
        try await save(program: program, session: session, in: container)
#endif

        let savedProgram = try await fetchProgram(in: container)
        let savedSession = try await fetchSession(in: container)

        let exercise = savedSession.loggedExercises.first
        let firstSet = exercise?.loggedSets.first

#if BASELINE_HAS_DAY_TEMPLATE_ID
        let dayMatches = savedSession.dayTemplateID == dayID
#elseif DAY_IDENTITY_BASELINE
        let dayMatches = savedSession.dayName == "Push"
#else
        let dayMatches = savedSession.dayTemplateID == nil
#endif

#if DAY_IDENTITY_BASELINE
        let reminderMatches = firstSet?.increaseNextTime == true
#else
        let reminderMatches = exercise?.increaseNextTime == false
#endif

        #expect(
            (savedProgram.id == programID)
                && (savedProgram.dayTemplates.first?.id == dayID)
                && (savedSession.id == sessionID)
                && dayMatches
                && (exercise?.id == exerciseID)
                && (firstSet?.id == setID)
                && (firstSet?.weight == 82.5)
                && (firstSet?.reps == 6)
                && reminderMatches,
            "The flagged set and its workout survive the upgrade with the exercise reminder off."
        )
    }

    @Test
    func fetchMostRecentSession_afterUpgrade_leavesDayIdentifierEmpty() async throws {
        let program = Program(name: "Migration Program", id: try makeIdentifier("00000000-0000-0000-0000-000000000001"))
        let session = WorkoutSession(
            programID: program.id,
            date: Date(timeIntervalSince1970: .zero),
            dayName: "Push",
            dayPosition: .zero
        )

        let container = try makeContainer(for: #function)

#if DAY_IDENTITY_BASELINE
        try await save(program: program, session: session, in: container)

        let fetched = try await fetchSession(in: container)
        #expect(fetched.id == session.id, "The baseline workout retains its identifier.")
#else
        let fetched = try await fetchSession(in: container)
        let expectedID: UUID? = nil

        #expect(fetched.dayTemplateID == expectedID, "The legacy workout has no recorded day identifier.")
#endif
    }

    @Test
    @MainActor
    func handleAppear_afterUpgrade_seedsNextDayForLegacySession() async throws {
        let push = DayTemplate(
            name: "Push", position: .zero, id: try makeIdentifier("00000000-0000-0000-0000-000000000002")
        )
        let pull = DayTemplate(
            name: "Pull", position: 1, id: try makeIdentifier("00000000-0000-0000-0000-000000000003")
        )

        let program = Program(
            name: "Migration Program",
            dayTemplates: [
                push,
                pull
            ],
            id: try makeIdentifier("00000000-0000-0000-0000-000000000001")
        )

        let session = WorkoutSession(
            programID: program.id,
            date: Date(timeIntervalSince1970: .zero),
            dayName: push.name,
            dayPosition: push.position
        )

        let container = try makeContainer(for: #function)

#if DAY_IDENTITY_BASELINE
        try await save(program: program, session: session, in: container)

        let fetched = try await fetchSession(in: container)
        #expect(fetched.id == session.id, "The baseline workout retains its identifier.")
#else
        let fetched = try await fetchProgram(in: container)
        let service = WorkoutSessionPersistenceService(modelContainer: container)

        let viewModel = ActiveWorkoutViewModel(program: fetched, workoutSessionService: service)

        await viewModel.handleAppear()
        #expect(viewModel.session?.dayTemplateID == pull.id, "The legacy workout advances to the next day.")
#endif
    }

    // MARK: Private methods

    private func makeContainer(for test: String) throws -> ModelContainer {
        let directory = URL.applicationSupportDirectory
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)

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
        let configuration = ModelConfiguration(
            schema: schema,
            url: directory.appendingPathComponent("__STORE_NAME__-\(test).store"),
            cloudKitDatabase: .none
        )

        return try ModelContainerFactory.makeModelContainer(schema: schema, configuration: configuration)
    }

    private func makeIdentifier(_ value: String) throws(ProbeError) -> UUID {
        guard let identifier = UUID(uuidString: value) else {
            throw ProbeError.invalidIdentifier(value)
        }
        return identifier
    }

    private func save(program: Program, session: WorkoutSession, in container: ModelContainer) async throws {
        try await ProgramPersistenceService(modelContainer: container).save(program)
        try await WorkoutSessionPersistenceService(modelContainer: container).save(session)
    }

    private func fetchProgram(in container: ModelContainer) async throws -> Program {
        let programs = try await ProgramPersistenceService(modelContainer: container).fetchPrograms()
        guard let program = programs.first else {
            throw ProbeError.missingProgram
        }

        return program
    }

    private func fetchSession(in container: ModelContainer) async throws -> WorkoutSession {
        let program = try await fetchProgram(in: container)
        let service = WorkoutSessionPersistenceService(modelContainer: container)

        guard let session = try await service.fetchMostRecentSession(forProgramWithID: program.id) else {
            throw ProbeError.missingSession
        }

        return session
    }

    // MARK: -

    private enum ProbeError: Error {

        case invalidIdentifier(String)
        case missingProgram
        case missingSession

    }

}
