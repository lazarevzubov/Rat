import Observation

/// Owns the state, business logic, and persistence calls behind `ActiveWorkoutView`.
@MainActor
@Observable
final class ActiveWorkoutViewModel {

    // MARK: - Properties

    /// Whether the Cancel button is disabled.
    var cancelButtonDisabled: Bool {
        saving
            || shouldDismiss
    }
    /// Whether the current day has no sets to log.
    var dayHasNoSets: Bool {
        session?.loggedExercises.allSatisfy { $0.loggedSets.isEmpty } ?? false
    }
    /// Whether the workout's editing controls are disabled.
    var editingDisabled: Bool {
        saving
            || shouldDismiss
    }
    /// Whether interactive sheet dismissal is blocked to protect the current workout.
    var interactiveDismissDisabled: Bool {
        saving
            || ((session != nil)
                    && !shouldDismiss)
    }
    /// Whether the Save button is disabled.
    var saveButtonDisabled: Bool {
        guard let session else {
            return true
        }
        return editingDisabled
            || !session.loggedExercises.contains(where: hasCompletedSets(in:))
    }
    /// The session being logged today.
    var session: WorkoutSession?
    /// Whether the view should dismiss after saving or cancellation.
    var shouldDismiss: Bool {
        didSave
            || didDiscard
    }
    /// The IDs of sets marked complete in the current workout.
    private(set) var completedSetIDs = Set<LoggedSet.ID>()
    /// Set to `true` once the session has been saved, telling the view it should dismiss itself.
    private(set) var didSave = false
    /// The names of exercises flagged for a working max increase the last time each was logged in this program.
    private(set) var flaggedExerciseNames = Set<String>()
    /// The error from the most recently failed load or save, if any.
    private(set) var presentedError: Error?
    /// Whether the session is currently being saved.
    private(set) var saving = false
    /// Whether the view should ask before discarding the workout.
    private(set) var showingDiscardConfirmation = false

    // MARK: Private properties

    private let program: Program
    private let weightSuggestionModel = WeightSuggestionModel()
    private let workoutSessionService: WorkoutSessionService
    private var didDiscard = false
    @ObservationIgnored
    private var templatesByLoggedSetID = [LoggedSet.ID : (exerciseID: ExerciseTemplate.ID, set: SetTemplate)]()

    // MARK: - Initialization

    /// Creates an active workout view model.
    /// - Parameters:
    ///   - program: The program being worked out against.
    ///   - workoutSessionService: The service used to fetch workout history and persist this session.
    init(program: Program, workoutSessionService: WorkoutSessionService) {
        self.program = program
        self.workoutSessionService = workoutSessionService
    }

    // MARK: - Methods

    /// Loads exercise reminders and uses the program's most recent session to seed the next day in the cycle.
    func handleAppear() async {
        guard !shouldDismiss,
              session == nil,
              let sortedDayTemplates else {
            return
        }
        do {
            async let fetchedSession = workoutSessionService.fetchMostRecentSession(forProgramWithID: program.id)
            async let fetchedNames = workoutSessionService.fetchFlaggedExerciseNames(forProgramWithID: program.id)
            let (mostRecentSession, names) = try await (fetchedSession, fetchedNames)

            guard !shouldDismiss,
                  session == nil else {
                return
            }

            flaggedExerciseNames = names
            session = makeSession(dayTemplate: nextDayTemplate(in: sortedDayTemplates, after: mostRecentSession))
        } catch {
            if !shouldDismiss,
               session == nil {
                presentedError = error
            }
        }
    }

    /// Dismisses the current error, if any.
    func dismissPresentedError() {
        presentedError = nil
    }

    /// Determines whether the Increase Next Time toggle is disabled.
    /// - Parameter exercise: The exercise whose reminder the toggle controls.
    /// - Returns: `true` if editing is disabled or the exercise has no completed sets.
    func increaseNextTimeToggleDisabled(for exercise: LoggedExercise) -> Bool {
        editingDisabled
            || !hasCompletedSets(in: exercise)
    }

    /// Marks a set complete or undoes its completion without changing its weight or reps.
    /// - Parameter set: The set whose completion button was tapped.
    func handleCompletionButtonTap(for set: LoggedSet) {
        guard !editingDisabled else {
            return
        }
        if completedSetIDs.contains(set.id) {
            completedSetIDs.remove(set.id)
        } else {
            completedSetIDs.insert(set.id)
        }
    }

    /// Handles a tap on Cancel, asking for confirmation when a workout has been seeded.
    func handleCancelButtonTap() {
        guard !cancelButtonDisabled else {
            return
        }
        if session == nil {
            didDiscard = true
        } else {
            showingDiscardConfirmation = true
        }
    }

    /// Handles keeping the workout or dismissing its discard confirmation.
    func handleKeepWorkingOutButtonTap() {
        showingDiscardConfirmation = false
    }

    /// Handles confirmed discard without saving the workout.
    func handleDiscardWorkoutButtonTap() {
        guard session != nil,
              !cancelButtonDisabled else {
            return
        }

        showingDiscardConfirmation = false
        didDiscard = true
    }

    /// Captures the completed sets and their proposed template edits together.
    /// - Returns: The snapshot, or `nil` if the workout can't be saved.
    func makeSaveSnapshot() -> WorkoutSaveSnapshot? {
        guard var session,
              !saveButtonDisabled else {
            return nil
        }

        session.loggedExercises = session.loggedExercises.compactMap { exercise in
            var exercise = exercise
            exercise.loggedSets = exercise.loggedSets.filter { completedSetIDs.contains($0.id) }

            return exercise.loggedSets.isEmpty
                ? nil
                : exercise
        }

        let setEdits = session.loggedExercises.flatMap { $0.loggedSets.compactMap(makeSetTemplateEdit) }

        return WorkoutSaveSnapshot(
            session: session, setEdits: setEdits, workingMaxEdits: makeWorkingMaxEdits(for: session)
        )
    }

    /// Saves a snapshot of the completed sets, leaving the full workout available if the save fails.
    func handleSaveButtonTap() {
        guard let snapshot = makeSaveSnapshot() else {
            return
        }

        saving = true
        presentedError = nil
        showingDiscardConfirmation = false

        Task {
            defer { saving = false }
            do {
                try await workoutSessionService.save(snapshot.session)
                didSave = true
            } catch {
                presentedError = error
            }
        }
    }

    // MARK: Private methods

    private var sortedDayTemplates: [DayTemplate]? {
        program.dayTemplates.isEmpty
            ? nil
            : program.dayTemplates.sorted { $0.position < $1.position }
    }

    private func hasCompletedSets(in exercise: LoggedExercise) -> Bool {
        exercise.loggedSets.contains { completedSetIDs.contains($0.id) }
    }

    private func nextDayTemplate(
        in sortedDays: [DayTemplate], after mostRecentSession: WorkoutSession?
    ) -> DayTemplate {
        guard let mostRecentSession else {
            return sortedDays[0]
        }
        if let dayTemplateID = mostRecentSession.dayTemplateID {
            guard let index = sortedDays.firstIndex(where: { $0.id == dayTemplateID }) else {
                guard mostRecentSession.dayPosition >= 0 else {
                    return sortedDays[0]
                }
                return sortedDays[mostRecentSession.dayPosition % sortedDays.count]
            }
            return sortedDays[(index + 1) % sortedDays.count]
        }

        guard let index = sortedDays.firstIndex(where: { $0.position == mostRecentSession.dayPosition }) else {
            return sortedDays[0]
        }

        return sortedDays[(index + 1) % sortedDays.count]
    }

    private func makeSession(dayTemplate: DayTemplate) -> WorkoutSession {
        WorkoutSession(
            programID: program.id,
            date: .now,
            dayName: dayTemplate.name,
            dayPosition: dayTemplate.position,
            dayTemplateID: dayTemplate.id,
            loggedExercises: dayTemplate
                .exerciseTemplates
                .sorted { $0.position < $1.position }
                .map(makeLoggedExercise(exerciseTemplate:))
        )
    }

    private func makeLoggedExercise(exerciseTemplate: ExerciseTemplate) -> LoggedExercise {
        LoggedExercise(
            exerciseName: exerciseTemplate.name,
            position: exerciseTemplate.position,
            loggedSets: exerciseTemplate
                .setTemplates
                .sorted { $0.position < $1.position }
                .map { makeLoggedSet(setTemplate: $0, exerciseTemplate: exerciseTemplate) }
        )
    }

    private func makeLoggedSet(setTemplate: SetTemplate, exerciseTemplate: ExerciseTemplate) -> LoggedSet {
        let weight = weightSuggestionModel.suggestedWeight(for: setTemplate, exerciseMax: exerciseTemplate.max)
            ?? setTemplate.warmUpWeight ?? 0
        let loggedSet = LoggedSet(
            kind: setTemplate.kind, weight: weight, reps: setTemplate.targetReps, position: setTemplate.position
        )
        templatesByLoggedSetID[loggedSet.id] = (exerciseTemplate.id, setTemplate)

        return loggedSet
    }

    private func makeSetTemplateEdit(for loggedSet: LoggedSet) -> SetTemplateEdit? {
        guard let templates = templatesByLoggedSetID[loggedSet.id] else {
            return nil
        }
        return SetTemplateEdit(loggedSet: loggedSet, exerciseTemplateID: templates.exerciseID, original: templates.set)
    }

    private func makeWorkingMaxEdits(for session: WorkoutSession) -> [WorkingMaxEdit] {
        guard let day = program.dayTemplates.first(where: { $0.id == session.dayTemplateID }) else {
            return []
        }

        var weightsByExerciseID = [ExerciseTemplate.ID : [SetTemplate.ID : Double]]()
        for exercise in session.loggedExercises {
            for set in exercise.loggedSets where set.kind == .working {
                if let source = templatesByLoggedSetID[set.id] {
                    weightsByExerciseID[source.exerciseID, default: [:]][source.set.id] = set.weight
                }
            }
        }

        return day.exerciseTemplates.compactMap {
            guard let weights = weightsByExerciseID[$0.id] else {
                return nil
            }
            return weightSuggestionModel.workingMaxEdit(for: $0, weightsBySetID: weights)
        }
    }

}
