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
        (session == nil)
            || editingDisabled
    }
    /// The session being logged today.
    var session: WorkoutSession?
    /// Whether the view should dismiss after saving or cancellation.
    var shouldDismiss: Bool {
        didSave
            || didDiscard
    }
    /// Set to `true` once the session has been saved, telling the view it should dismiss itself.
    private(set) var didSave = false
    /// The exercise names the view should show an "increase next time" banner for.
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

    // MARK: - Initialization

    /// Creates an active workout view model.
    /// - Parameters:
    ///   - program: The program being worked out against.
    ///   - workoutSessionService: The service used to fetch the most recent session and persist this one.
    init(program: Program, workoutSessionService: WorkoutSessionService) {
        self.program = program
        self.workoutSessionService = workoutSessionService
    }

    // MARK: - Methods

    /// Handles this view appearing: loads the most recently logged session, then seeds today's session from the next day template in the program's
    /// cycle.
    func handleAppear() async {
        guard !shouldDismiss,
              let sortedDayTemplates else {
            return
        }
        do {
            let mostRecentSession = try await workoutSessionService.fetchMostRecentSession(forProgramWithID: program.id)
            guard !shouldDismiss else {
                return
            }

            flaggedExerciseNames = Set(
                (mostRecentSession?.loggedExercises ?? [])
                    .filter { $0.loggedSets.contains { $0.increaseNextTime } }
                    .map(\.exerciseName)
            )

            session = makeSession(dayTemplate: nextDayTemplate(in: sortedDayTemplates, after: mostRecentSession))
        } catch {
            if !shouldDismiss {
                presentedError = error
            }
        }
    }

    /// Dismisses the current error, if any.
    func dismissPresentedError() {
        presentedError = nil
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

    /// Handles a tap on the Save button.
    func handleSaveButtonTap() {
        guard let session,
              !saveButtonDisabled else {
            return
        }

        saving = true
        presentedError = nil
        showingDiscardConfirmation = false

        Task {
            defer { saving = false }
            do {
                try await workoutSessionService.save(session)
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
                .map { makeLoggedSet(setTemplate: $0, exerciseMax: exerciseTemplate.max) }
        )
    }

    private func makeLoggedSet(setTemplate: SetTemplate, exerciseMax: Double) -> LoggedSet {
        let weight = weightSuggestionModel.suggestedWeight(for: setTemplate, exerciseMax: exerciseMax)
            ?? setTemplate.warmUpWeight
            ?? 0
        return LoggedSet(
            kind: setTemplate.kind, weight: weight, reps: setTemplate.targetReps, position: setTemplate.position
        )
    }

}
