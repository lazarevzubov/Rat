import Foundation
@testable
import Rat
import SwiftData
import Synchronization
import Testing

struct WorkoutSessionPersistenceServiceTests {

    // MARK: - Methods

    @Test
    func fetchFlaggedExerciseNames_emptyHistory_returnsNoNames() async throws {
        let service = try makeService()
        let names = try await service.fetchFlaggedExerciseNames(forProgramWithID: UUID())

        #expect(names.isEmpty, "A program without workout history has no reminders.")
    }

    @Test
    func fetchFlaggedExerciseNames_interveningDay_preservesFlagsByExactName() async throws {
        let service = try makeService()

        let push = makeSession(date: Date(timeIntervalSinceReferenceDate: .zero))
        try await service.save(push)

        let pull = WorkoutSession(
            programID: push.programID,
            date: Date(timeIntervalSinceReferenceDate: 1_000),
            dayName: "Pull",
            dayPosition: 1,
            loggedExercises: [
                LoggedExercise(exerciseName: "Row", position: 0, increaseNextTime: true),
                LoggedExercise(exerciseName: "bench press", position: 1)
            ]
        )
        try await service.save(pull)

        let names = try await service.fetchFlaggedExerciseNames(forProgramWithID: push.programID)
        #expect(
            names == [
                "Bench Press",
                "Row"
            ],
            "Pull adds its own reminder without clearing Push's differently capitalized exercise."
        )
    }

    @Test
    @MainActor
    func fetchFlaggedExerciseNames_partiallyCompletedWorkout_preservesSkippedExerciseReminder() async throws {
        let service = try makeService()

        let previous = makeSession(date: Date(timeIntervalSinceReferenceDate: .zero))
        try await service.save(previous)

        var benchPress = ExerciseTemplate(name: "Bench Press", position: 0, max: 100)
        benchPress.addSet()

        var overheadPress = ExerciseTemplate(name: "Overhead Press", position: 1, max: 50)
        overheadPress.addSet()

        let day = DayTemplate(
            name: "Push",
            position: 0,
            exerciseTemplates: [
                benchPress,
                overheadPress
            ]
        )
        let program = Program(name: "Push", dayTemplates: [day], id: previous.programID)

        let viewModel = ActiveWorkoutViewModel(program: program, workoutSessionService: service)
        await viewModel.handleAppear()

        if let index = viewModel.session?.loggedExercises.firstIndex(where: { $0.exerciseName == overheadPress.name }),
           let set = viewModel.session?.loggedExercises[index].loggedSets.first {
            viewModel.handleCompletionButtonTap(for: set)
            viewModel.session?.loggedExercises[index].increaseNextTime = true
        }
        viewModel.handleSaveButtonTap()

        await waitFor { viewModel.didSave }
        let names = try await service.fetchFlaggedExerciseNames(forProgramWithID: program.id)

        #expect(
            names == [
                "Bench Press",
                "Overhead Press"
            ],
            "Only Overhead Press was completed, so its new flag joins the previous Bench Press reminder."
        )
    }

    @Test
    func fetchFlaggedExerciseNames_newerUnflaggedExercise_clearsEarlierReminder() async throws {
        let service = try makeService()

        let older = makeSession(date: Date(timeIntervalSinceReferenceDate: .zero))
        var newer = makeSession(programID: older.programID, date: Date(timeIntervalSinceReferenceDate: 1_000))
        newer.loggedExercises[0].increaseNextTime = false
        newer.loggedExercises[1].increaseNextTime = true

        try await service.save(newer)

        try await service.save(older)

        let names = try await service.fetchFlaggedExerciseNames(forProgramWithID: older.programID)
        #expect(names == ["Overhead Press"], "The latest workout date determines each flag regardless of save order.")
    }

    @Test
    func fetchFlaggedExerciseNames_otherProgramOnDisk_ignoresItsFlags() async throws {
        let container = try makeContainer(storeURL: makeStoreURL())
        let service = WorkoutSessionPersistenceService(modelContainer: container)

        let session = makeSession(date: Date(timeIntervalSinceReferenceDate: .zero))
        try await service.save(session)

        var other = makeSession(date: Date(timeIntervalSinceReferenceDate: 1_000))
        other.loggedExercises[0].increaseNextTime = false
        other.loggedExercises[1].increaseNextTime = true

        try await service.save(other)

        let names = try await service.fetchFlaggedExerciseNames(forProgramWithID: session.programID)
        #expect(names == ["Bench Press"], "Another program's newer workout cannot add or clear reminders.")
    }

    @Test(
        arguments: [
            false,
            true
        ]
    )
    func fetchFlaggedExerciseNames_duplicateName_keepsEitherFlag(firstFlagged: Bool) async throws {
        var session = makeSession()
        session.loggedExercises[0].increaseNextTime = firstFlagged
        session.loggedExercises[1].exerciseName = "Bench Press"
        session.loggedExercises[1].increaseNextTime = !firstFlagged

        let service = try makeService()
        try await service.save(session)

        let names = try await service.fetchFlaggedExerciseNames(forProgramWithID: session.programID)
        #expect(names == ["Bench Press"], "Either occurrence in the latest workout can flag the exercise.")
    }

    @Test
    func fetchMostRecentSession_returnsNil_initially() async throws {
        let service = try makeService()
        let session = try await service.fetchMostRecentSession(forProgramWithID: UUID())

        #expect(session == nil, "No sessions are persisted initially.")
    }

    @Test
    func fetchMostRecentSession_returnsSavedSession_afterSaving() async throws {
        let service = try makeService()

        let session = makeSession()
        try await service.save(session)

        let fetched = try await service.fetchMostRecentSession(forProgramWithID: session.programID)
        #expect(fetched?.id == session.id, "The saved session is returned.")
    }

    @Test
    func fetchMostRecentSession_returnsNestedExercisesAndSets_afterSaving() async throws {
        let service = try makeService()

        let session = makeSession()
        try await service.save(session)

        let fetched = try await service.fetchMostRecentSession(forProgramWithID: session.programID)
        #expect(
            fetched.map(makeSnapshot(session:)) == makeSnapshot(session: session),
            "Every nested value, ID, and position round-trips in order."
        )
    }

    @Test
    func fetchMostRecentSession_returnsLatestByDate_whenMultipleSessionsExist() async throws {
        let programID = UUID()

        let older = makeSession(programID: programID, date: Date(timeIntervalSinceReferenceDate: 0))
        let newer = makeSession(programID: programID, date: Date(timeIntervalSinceReferenceDate: 1_000))

        let service = try makeService()

        try await service.save(older)
        try await service.save(newer)

        let fetched = try await service.fetchMostRecentSession(forProgramWithID: programID)
        #expect(fetched?.id == newer.id, "The session with the latest date is returned.")
    }

    @Test
    func fetchMostRecentSession_ignoresOtherPrograms_whenFetching() async throws {
        let service = try makeService()

        let session = makeSession()
        try await service.save(session)

        let fetched = try await service.fetchMostRecentSession(forProgramWithID: UUID())
        #expect(fetched == nil, "Sessions belonging to other programs aren't returned.")
    }

    @Test(
        arguments: [
            false,
            true
        ]
    )
    func save_repeatedCalls_persistsSingleGraph(concurrently: Bool) async throws {
        let container = try makeContainer()
        let service = WorkoutSessionPersistenceService(modelContainer: container)

        let session = makeSession()

        if concurrently {
            async let firstSave = service.save(session)
            async let secondSave = service.save(session)

            _ = try await (firstSave, secondSave)
        } else {
            try await service.save(session)
            try await service.save(session)
        }

        #expect(
            try persistedIdentifiers(in: ModelContext(container)) == identifiers(session: session),
            "Repeated saves through the same actor retain exactly one session, each exercise, and each set."
        )
    }

    @Test
    func save_changedSession_replacesValuesAndReturnsPositionOrder() async throws {
        let original = makeSession()

        var expected = original

        expected.programID = UUID()
        expected.date = Date(timeIntervalSinceReferenceDate: 2_000)
        expected.dayName = "Upper"
        expected.dayPosition = 2
        expected.dayTemplateID = UUID()
        expected.loggedExercises.removeLast()

        expected.loggedExercises[0].exerciseName = "Incline Bench Press"
        expected.loggedExercises[0].position = 1
        expected.loggedExercises[0].increaseNextTime = false
        expected.loggedExercises[0].loggedSets.removeLast()
        expected.loggedExercises[0].loggedSets[0].kind = .working
        expected.loggedExercises[0].loggedSets[0].weight = 82.5
        expected.loggedExercises[0].loggedSets[0].reps = 8
        expected.loggedExercises[0].loggedSets[0].position = 1

        expected.loggedExercises[0].loggedSets.insert(
            LoggedSet(kind: .warmUp, weight: 25.5, reps: 10, position: 0), at: 0
        )
        expected.loggedExercises.insert(
            LoggedExercise(
                exerciseName: "Row",
                position: 0,
                loggedSets: [LoggedSet(kind: .working, weight: 60, reps: 6, position: 0)],
                increaseNextTime: true
            ),
            at: 0
        )

        var replacement = expected
        replacement.loggedExercises.reverse()

        for exerciseIndex in replacement.loggedExercises.indices {
            replacement.loggedExercises[exerciseIndex].loggedSets.reverse()
        }

        let container = try makeContainer()
        let service = WorkoutSessionPersistenceService(modelContainer: container)

        try await service.save(original)
        try await service.save(replacement)

        let fetched = try await service.fetchMostRecentSession(forProgramWithID: expected.programID)
        let persistedIDs = try persistedIdentifiers(in: ModelContext(container))

        #expect(
            (fetched.map(makeSnapshot(session:)) == makeSnapshot(session: expected))
                && (persistedIDs == identifiers(session: expected)),
            "Replacement preserves existing IDs, updates values, removes old descendants, and sorts by position."
        )
    }

    @Test
    func save_emptyReplacement_removesAllDescendants() async throws {
        let original = makeSession()

        var replacement = original
        replacement.loggedExercises.removeAll()

        let container = try makeContainer()
        let service = WorkoutSessionPersistenceService(modelContainer: container)

        try await service.save(original)
        try await service.save(replacement)

        #expect(
            try persistedIdentifiers(in: ModelContext(container)) == [replacement.id],
            "Replacing a session with no exercises leaves no orphaned exercises or sets."
        )
    }

    @Test
    func save_replacingSession_preservesOtherSessions() async throws {
        let original = makeSession()
        let older = makeSession(programID: original.programID, date: Date(timeIntervalSinceReferenceDate: .zero))
        let otherProgram = makeSession()

        var replacement = original
        replacement.dayName = "Upper"

        let container = try makeContainer()

        let service = WorkoutSessionPersistenceService(modelContainer: container)
        try await service.save(older)
        try await service.save(original)
        try await service.save(otherProgram)
        try await service.save(replacement)

        let fetched = try await service.fetchMostRecentSession(forProgramWithID: otherProgram.programID)
        let expectedIDs = [
            replacement,
            older,
            otherProgram
        ]
            .flatMap(identifiers(session:)).sorted(by: compareIdentifiers)
        let persistedIDs = try persistedIdentifiers(in: ModelContext(container))

        #expect(
            (fetched.map(makeSnapshot(session:)) == makeSnapshot(session: otherProgram))
                && (persistedIDs == expectedIDs),
            "Replacing one session preserves history in the same program and every other program's session graph."
        )
    }

    @Test
    func save_rejectedOnDiskReplacement_preservesHistoryAndAllowsRetry() async throws {
        let storeURL = try makeStoreURL()
        let service = WorkoutSessionPersistenceService(modelContainer: try makeContainer(storeURL: storeURL))

        let original = makeSession()
        try await service.save(original)

        var replacement = original
        replacement.dayName = "Upper"
        replacement.loggedExercises.removeLast()

        let readOnlyService = WorkoutSessionPersistenceService(
            modelContainer: try makeContainer(storeURL: storeURL, allowsSave: false)
        )

        var didFail = false
        do {
            try await readOnlyService.save(replacement)
        } catch {
            didFail = true
        }

        let preserved = try await readOnlyService.fetchMostRecentSession(forProgramWithID: original.programID)

        let retryContainer = try makeContainer(storeURL: storeURL)
        let retryService = WorkoutSessionPersistenceService(modelContainer: retryContainer)

        try await retryService.save(replacement)
        let retried = try await retryService.fetchMostRecentSession(forProgramWithID: original.programID)

        let persistedIDs = try persistedIdentifiers(in: ModelContext(retryContainer))
        #expect(
            didFail
                && (preserved.map(makeSnapshot(session:)) == makeSnapshot(session: original))
                && (retried.map(makeSnapshot(session:)) == makeSnapshot(session: replacement))
                && (persistedIDs == identifiers(session: replacement)),
            "A rejected write preserves history on disk. Retrying with a writable store saves one replacement graph."
        )
    }

    @Test
    func save_onDiskReplacement_keepsOldGraphUntilCommit() async throws {
        let container = try makeContainer(storeURL: makeStoreURL())
        let service = WorkoutSessionPersistenceService(modelContainer: container)

        let original = makeSession()
        try await service.save(original)

        let expectedIDs = try persistedIdentifiers(in: ModelContext(container))
        let observedIDs = Mutex<Result<[UUID], any Error>?>(nil)

        let observer = NotificationCenter.default.addObserver(
            forName: ModelContext.willSave, object: nil, queue: nil
        ) { notification in
            guard let context = notification.object as? ModelContext,
                  context.container === container else {
                return
            }
            observedIDs.withLock {
                $0 = Result { try persistedIdentifiers(in: ModelContext(container)) }
            }
        }
        defer { NotificationCenter.default.removeObserver(observer) }

        try await service.save(makeSession(id: original.id))
        #expect(
            try observedIDs.withLock { try $0?.get() } == expectedIDs,
            "A separate on-disk context sees the complete old graph until the replacement commits."
        )
    }

    @Test
    func save_workoutAndProgramOnDisk_commitsBothReplacementsTogether() async throws {
        let container = try makeContainer(storeURL: makeStoreURL())
        let service = WorkoutSessionPersistenceService(modelContainer: container)

        let session = makeSession()
        let program = makeProgram(for: session)

        try await service.save(session, updating: program)

        let commits = Mutex([Set<UUID>]())
        let observer = NotificationCenter.default.addObserver(forName: ModelContext.willSave, object: nil, queue: nil) {
            guard let context = $0.object as? ModelContext,
                  context.container === container else {
                return
            }

            let rootIDs = context.insertedModelsArray.compactMap {
                ($0 as? WorkoutSessionEntity)?.id ?? ($0 as? ProgramEntity)?.id
            }
            commits.withLock { $0.append(Set(rootIDs)) }
        }

        defer { NotificationCenter.default.removeObserver(observer) }

        try await service.save(session, updating: program)

        let expectedIDs = Set(
            [
                session.id,
                program.id
            ]
        )
        #expect(
            commits.withLock { $0 } == [expectedIDs],
            "One context must submit both replacements in a single on-disk save."
        )
    }

    @Test
    func save_rejectedCombinedSaveOnDisk_preservesHistoryAndDefaultsUntilRetry() async throws {
        let storeURL = try makeStoreURL()
        let service = WorkoutSessionPersistenceService(modelContainer: try makeContainer(storeURL: storeURL))

        let session = makeSession()
        let program = makeProgram(for: session)

        try await service.save(session, updating: program)

        var replacement = session
        replacement.loggedExercises[0].loggedSets[0].weight = 25.5
        replacement.loggedExercises[0].loggedSets[1].weight = 84.0
        replacement.loggedExercises[0].loggedSets[1].reps = 6

        var updated = program
        updated.dayTemplates[0].exerciseTemplates[0].max = 105.0
        updated.dayTemplates[0].exerciseTemplates[0].setTemplates[0].warmUpWeight = 25.5
        updated.dayTemplates[0].exerciseTemplates[0].setTemplates[1].targetReps = 6

        let readOnlyService = WorkoutSessionPersistenceService(
            modelContainer: try makeContainer(storeURL: storeURL, allowsSave: false)
        )

        var rejected = false
        do {
            try await readOnlyService.save(replacement, updating: updated)
        } catch {
            rejected = true
        }

        let preserved = try await storedValuesMatch(session: session, program: program, at: storeURL)

        let retryService = WorkoutSessionPersistenceService(modelContainer: try makeContainer(storeURL: storeURL))
        try await retryService.save(replacement, updating: updated)

        let retried = try await storedValuesMatch(session: replacement, program: updated, at: storeURL)
        #expect(
            rejected
                && preserved
                && retried,
            "Reopening shows the original workout and program after failure, then one updated copy of each after retry."
        )
    }

    @Test
    func save_historyOnlyOnDisk_preservesStoredDefaults() async throws {
        let storeURL = try makeStoreURL()
        let service = WorkoutSessionPersistenceService(modelContainer: try makeContainer(storeURL: storeURL))

        var session = makeSession()
        let program = makeProgram(for: session)

        try await service.save(session, updating: program)

        session.loggedExercises[0].loggedSets[0].weight = 25.5
        session.loggedExercises[0].loggedSets[1].reps = 6

        try await service.save(session)
        let matches = try await storedValuesMatch(session: session, program: program, at: storeURL)

        #expect(matches, "Saving history alone keeps the program's original weight and rep targets on disk.")
    }

    @Test(
        arguments: [
            false,
            true
        ]
    )
    func save_invalidProgram_writesNeitherRecord(mismatchedID: Bool) async throws {
        let container = try makeContainer()
        let service = WorkoutSessionPersistenceService(modelContainer: container)

        let session = makeSession()
        let program = mismatchedID
            ? Program(name: "Other")
            : Program(name: "   ", id: session.programID)

        var rejected = false
        do {
            try await service.save(session, updating: program)
        } catch {
            rejected = true
        }

        let context = ModelContext(container)
        let programs = try context.fetchCount(FetchDescriptor<ProgramEntity>())
        let sessions = try context.fetchCount(FetchDescriptor<WorkoutSessionEntity>())

        #expect(
            rejected
                && (programs == .zero)
                && (sessions == .zero),
            "Supplying an unnamed or unrelated program rejects the whole save."
        )
    }

    // MARK: Private methods

    private func makeSession(programID: UUID = UUID(), date: Date = Date(), id: UUID = UUID()) -> WorkoutSession {
        WorkoutSession(
            programID: programID,
            date: date,
            dayName: "Push",
            dayPosition: 0,
            dayTemplateID: UUID(),
            loggedExercises: [
                LoggedExercise(
                    exerciseName: "Bench Press",
                    position: 0,
                    loggedSets: [
                        LoggedSet(kind: .warmUp, weight: 20.5, reps: 10, position: 0),
                        LoggedSet(kind: .working, weight: 80, reps: 5, position: 1)
                    ],
                    increaseNextTime: true
                ),
                LoggedExercise(
                    exerciseName: "Overhead Press",
                    position: 1,
                    loggedSets: [LoggedSet(kind: .working, weight: 40, reps: 8, position: 0)]
                )
            ],
            id: id
        )
    }

    private func makeProgram(for session: WorkoutSession) -> Program {
        let exercise = ExerciseTemplate(
            name: "Bench Press",
            position: 0,
            max: 100.0,
            setTemplates: [
                SetTemplate(kind: .warmUp, targetReps: 10, position: 0, warmUpWeight: 20.5),
                SetTemplate(kind: .working, targetReps: 5, position: 1, percentOfMax: 80)
            ]
        )
        let day = DayTemplate(
            name: session.dayName,
            position: session.dayPosition,
            exerciseTemplates: [exercise],
            id: session.dayTemplateID ?? UUID()
        )

        return Program(name: "Strength", dayTemplates: [day], id: session.programID)
    }

    private func storedValuesMatch(session: WorkoutSession, program: Program, at url: URL) async throws -> Bool {
        let container = try makeContainer(storeURL: url)

        let programService = ProgramPersistenceService(modelContainer: container)
        let workoutService = WorkoutSessionPersistenceService(modelContainer: container)

        async let fetchedPrograms = programService.fetchPrograms()
        async let fetchedSession = workoutService.fetchMostRecentSession(forProgramWithID: program.id)
        let (programs, workout) = try await (fetchedPrograms, fetchedSession)

        let day = programs.first?.dayTemplates.first
        let exercise = day?.exerciseTemplates.first

        let expected = program.dayTemplates[0].exerciseTemplates[0]

        let loggedIDs = try persistedIdentifiers(in: ModelContext(container))

        return (workout.map(makeSnapshot(session:)) == makeSnapshot(session: session))
            && (loggedIDs == identifiers(session: session))
            && (programs.map(\.id) == [program.id])
            && (day?.id == session.dayTemplateID)
            && (exercise?.id == expected.id)
            && (exercise?.max == expected.max)
            && (exercise?.setTemplates.map(\.id) == expected.setTemplates.map(\.id))
            && (exercise?.setTemplates.first?.warmUpWeight == expected.setTemplates.first?.warmUpWeight)
            && (exercise?.setTemplates.last?.targetReps == expected.setTemplates.last?.targetReps)
            && (exercise?.setTemplates.last?.percentOfMax == expected.setTemplates.last?.percentOfMax)
    }

    private func makeService() throws -> WorkoutSessionPersistenceService {
        WorkoutSessionPersistenceService(modelContainer: try makeContainer())
    }

    private func makeContainer(storeURL: URL? = nil, allowsSave: Bool = true) throws -> ModelContainer {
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
        let configuration = if let storeURL {
            ModelConfiguration(schema: schema, url: storeURL, allowsSave: allowsSave, cloudKitDatabase: .none)
        } else {
            ModelConfiguration(schema: schema, isStoredInMemoryOnly: true, allowsSave: allowsSave)
        }

        return try ModelContainer(for: schema, configurations: configuration)
    }

    private func makeStoreURL() throws -> URL {
        let directory = FileManager.default.temporaryDirectory.appendingPathComponent("Rat-R3-\(UUID().uuidString)")
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)

        return directory.appendingPathComponent("WorkoutSessions.store")
    }

    private func persistedIdentifiers(in context: ModelContext) throws -> [UUID] {
        let sessions = try context.fetch(FetchDescriptor<WorkoutSessionEntity>()).map(\.id)
        let exercises = try context.fetch(FetchDescriptor<LoggedExerciseEntity>()).map(\.id)

        let sets = try context.fetch(FetchDescriptor<LoggedSetEntity>()).map(\.id)

        return (sessions + exercises + sets).sorted(by: compareIdentifiers)
    }

    private func identifiers(session: WorkoutSession) -> [UUID] {
        ([session.id] + session.loggedExercises.flatMap { [$0.id] + $0.loggedSets.map(\.id) })
            .sorted(by: compareIdentifiers)
    }

    private func compareIdentifiers(_ lhs: UUID, _ rhs: UUID) -> Bool {
        lhs.uuidString < rhs.uuidString
    }

    private func makeSnapshot(session: WorkoutSession) -> [SessionValue] {
        [
            .session(
                session.id,
                programID: session.programID,
                session.date,
                dayName: session.dayName,
                dayPosition: session.dayPosition,
                dayTemplateID: session.dayTemplateID
            )
        ]
            + session.loggedExercises.flatMap { exercise in
                [
                    .exercise(
                        exercise.id,
                        exerciseName: exercise.exerciseName,
                        position: exercise.position,
                        increaseNextTime: exercise.increaseNextTime
                    )
                ]
                    + exercise.loggedSets.map {
                        .set($0.id, $0.kind, weight: $0.weight, reps: $0.reps, position: $0.position)
                    }
            }
    }

    // MARK: -

    private enum SessionValue: Equatable {

        case session(UUID, programID: UUID, Date, dayName: String, dayPosition: Int, dayTemplateID: UUID?)
        case exercise(UUID, exerciseName: String, position: Int, increaseNextTime: Bool)
        case set(UUID, SetKind, weight: Double, reps: Int, position: Int)

    }

}
