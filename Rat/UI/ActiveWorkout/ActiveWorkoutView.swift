import SwiftUI

/// Logs a workout session: shows today's exercises and sets, grouped by exercise, and saves the result.
struct ActiveWorkoutView: View {

    /// The fields that share keyboard focus across the workout's set rows.
    enum Field: Hashable {

        /// A specific set's weight field, identified by that set's stable ID.
        case setWeight(UUID)

    }

    // MARK: - Properties

    // MARK: View protocol properties

    var body: some View {
        Form {
            if let sessionBinding {
                if viewModel.dayHasNoSets {
                    Text("This day has no sets. Cancel this workout and add sets in the program editor.")
                }
                ForEach(sessionBinding.loggedExercises) { $exercise in
                    let name = exercise.exerciseName.isEmpty
                        ? "Untitled Exercise"
                        : exercise.exerciseName
                    Section {
                        if viewModel.flaggedExerciseNames.contains(exercise.exerciseName) {
                            increaseReminder
                        }
                        ForEach($exercise.loggedSets) { $set in
                            LoggedSetRowView(
                                set: $set,
                                exerciseName: name,
                                completed: viewModel.completedSetIDs.contains(set.id),
                                focusedField: $focusedField
                            ) { viewModel.handleCompletionButtonTap(for: set) }
                        }

                        Toggle("Increase Next Time", isOn: $exercise.increaseNextTime)
                            .accessibilityLabel("Increase Next Time for \(name)")
                            .disabled(viewModel.increaseNextTimeToggleDisabled(for: exercise))
                            .contentShape(Rectangle())
                            .simultaneousGesture(TapGesture().onEnded { focusedField = nil })
                            .onChange(of: exercise.increaseNextTime) { focusedField = nil }
                    } header: {
                        Text(exercise.exerciseName)
                    }
                }
            }
        }
            .disabled(viewModel.editingDisabled)
            .interactiveDismissDisabled(viewModel.interactiveDismissDisabled)
            .scrollDismissesKeyboard(.immediately)
            .onTouchBelowContent { focusedField = nil }
            .navigationTitle(viewModel.session?.dayName ?? "Workout")
            .onDisappear { focusedField = nil }
            .onChange(of: viewModel.shouldDismiss) {
                if $1 {
                    dismiss()
                }
            }
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Cancel") {
                        focusedField = nil
                        viewModel.handleCancelButtonTap()
                    }
                        .disabled(viewModel.cancelButtonDisabled)
                        .confirmationDialog(
                            "Discard Workout?", isPresented: discardConfirmationBinding, titleVisibility: .visible
                        ) {
                            Button("Discard Workout", role: .destructive) { viewModel.handleDiscardWorkoutButtonTap() }
                            Button("Keep Working Out", role: .cancel) { viewModel.handleKeepWorkingOutButtonTap() }
                        } message: {
                            Text("This workout hasn't been saved.")
                        }
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button(
                        viewModel.saving
                            ? "Saving…"
                            : "Save"
                    ) {
                        focusedField = nil
                        viewModel.handleSaveButtonTap()
                    }
                        .disabled(viewModel.saveButtonDisabled)
                }
            }
            .task { await viewModel.handleAppear() }
            .alert("Couldn't log workout", isPresented: errorBinding) {
                // No custom actions—the default "OK" button just dismisses the alert.
            } message: {
                Text(viewModel.presentedError?.localizedDescription ?? "")
            }
    }

    // MARK: Private properties

    private var discardConfirmationBinding: Binding<Bool> {
        Binding { viewModel.showingDiscardConfirmation } set: {
            if !$0 {
                viewModel.handleKeepWorkingOutButtonTap()
            }
        }
    }
    @Environment(\.dismiss)
    private var dismiss
    private var errorBinding: Binding<Bool> {
        Binding { viewModel.presentedError != nil } set: {
            if !$0 {
                viewModel.dismissPresentedError()
            }
        }
    }
    @FocusState
    private var focusedField: Field?
    private var increaseReminder: some View {
        Label {
            Text("Increase today – flagged last time")
        } icon: {
            Image(systemName: "arrow.up.circle.fill")
                .foregroundStyle(.orange)
                .accessibilityHidden(true)
        }
            .font(.subheadline.weight(.semibold))
            .frame(maxWidth: .infinity, alignment: .leading)
            .listRowBackground(Color.orange.opacity(0.15))
            .contentShape(Rectangle())
            .simultaneousGesture(TapGesture().onEnded { focusedField = nil })
    }
    private var sessionBinding: Binding<WorkoutSession>? { Binding($viewModel.session) }
    @State
    private var viewModel: ActiveWorkoutViewModel

    // MARK: - Initialization

    /// Creates an active workout view.
    /// - Parameter viewModel: The view model managing the workout, saving, and dismissal.
    init(viewModel: ActiveWorkoutViewModel) {
        _viewModel = State(initialValue: viewModel)
    }

}

// MARK: -

#if DEBUG
#Preview {
    NavigationStack {
        ActiveWorkoutView(
            viewModel: PreviewSupport.makeActiveWorkoutViewModel(
                program: Program(
                    name: "Push Pull Legs",
                    dayTemplates: [
                        DayTemplate(
                            name: "Push",
                            position: 0,
                            exerciseTemplates: [
                                ExerciseTemplate(
                                    name: "Bench Press",
                                    position: 0,
                                    max: 100,
                                    setTemplates: [
                                        SetTemplate(kind: .working, targetReps: 5, position: 0, percentOfMax: 80)
                                    ]
                                )
                            ]
                        )
                    ]
                )
            )
        )
    }
}
#endif
