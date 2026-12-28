import SwiftUI

/// A single row for logging a set's weight, reps, and completion.
struct LoggedSetRowView: View {

    // MARK: - Properties

    // MARK: View protocol properties

    var body: some View {
        VStack(alignment: .leading, spacing: 8.0) {
            HStack {
                completionButton
                Text(kindTitle)
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
            }
            Stepper("Reps: \(set.reps)", value: $set.reps, in: 1...50)
                .onChange(of: set.reps) { focusedField.wrappedValue = nil }
            HStack {
                Text("Weight")
                    .accessibilityHidden(true)
                TextField("Weight", value: $set.weight, format: .number)
                    .focused(focusedField, equals: .setWeight(set.id))
                    .keyboardType(.decimalPad)
                    .accessibilityLabel("Weight")
                    .accessibilityValue("\(set.weight.formatted()) kilograms")
                Text("kg")
                    .foregroundStyle(.secondary)
                    .accessibilityHidden(true)
            }
        }
            .contentShape(Rectangle())
            .onTapGesture { focusedField.wrappedValue = nil }
    }

    // MARK: Private properties

    private let completed: Bool
    private let exerciseName: String
    private let focusedField: FocusState<ActiveWorkoutView.Field?>.Binding
    private let onCompletionButtonTap: () -> Void
    private var completionButton: some View {
        Button {
            focusedField.wrappedValue = nil
            onCompletionButtonTap()
        } label: {
            Image(
                systemName: completed
                    ? "checkmark.circle.fill"
                    : "circle"
            )
                .font(.title2)
                .frame(width: 44.0, height: 44.0)
                .contentShape(Rectangle())
        }
            .buttonStyle(.borderless)
            .accessibilityLabel("\(exerciseName), \(kindTitle.lowercased()) set \(set.position + 1)")
            .accessibilityValue(
                completed
                    ? "Completed"
                    : "Not completed"
            )
            .accessibilityHint(
                completed
                    ? "Marks this set incomplete."
                    : "Marks this set complete."
            )
    }
    private var kindTitle: String {
        switch set.kind {
            case .warmUp:
                "Warm-up"
            case .working:
                "Working"
        }
    }
    @Binding
    private var set: LoggedSet

    // MARK: - Initialization

    /// Creates a logged set row view.
    /// - Parameters:
    ///   - set: A binding to the logged set being edited.
    ///   - exerciseName: The exercise name to announce with the set's completion state.
    ///   - completed: Whether the set is marked complete.
    ///   - focusedField: The workout's shared focus state, cleared when tapping outside the weight field.
    ///   - onCompletionButtonTap: Called when the user taps the completion button.
    init(
        set: Binding<LoggedSet>,
        exerciseName: String,
        completed: Bool,
        focusedField: FocusState<ActiveWorkoutView.Field?>.Binding,
        onCompletionButtonTap: @escaping () -> Void
    ) {
        self.exerciseName = exerciseName
        self.completed = completed
        self.focusedField = focusedField
        self.onCompletionButtonTap = onCompletionButtonTap

        _set = set
    }

}

// MARK: -

#Preview {
    @Previewable
    @FocusState
    var focusedField: ActiveWorkoutView.Field?
    @Previewable
    @State
    var set = LoggedSet(kind: .working, weight: 80, reps: 5, position: 0)
    @Previewable
    @State
    var completed = false

    Form {
        LoggedSetRowView(set: $set, exerciseName: "Bench Press", completed: completed, focusedField: $focusedField) {
            completed.toggle()
        }
    }
}
