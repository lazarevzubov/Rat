import SwiftUI

/// A single row for editing one set template's kind, reps, and weight.
struct SetRowView: View {

    // MARK: - Properties

    // MARK: View protocol properties

    var body: some View {
        VStack(alignment: .leading, spacing: 8.0) {
            Picker("Kind", selection: kindBinding) {
                Text("Warm-up")
                    .tag(SetKind.warmUp)
                Text("Working")
                    .tag(SetKind.working)
            }
                .pickerStyle(.segmented)
            Stepper("Reps: \(set.targetReps)", value: $set.targetReps, in: 1...50)
                .onChange(of: set.targetReps) { focusedField.wrappedValue = nil }
            if set.kind == .warmUp {
                HStack {
                    Text("Weight")
                        .accessibilityHidden(true)
                    TextField("Weight", value: clearableWarmUpWeightBinding, format: .number)
                        .focused(focusedField, equals: .setWeight(set.id))
                        .keyboardType(.decimalPad)
                        .accessibilityLabel("Weight")
                        .accessibilityValue(warmUpWeightAccessibilityValue)
                    Text("kg")
                        .foregroundStyle(.secondary)
                        .accessibilityHidden(true)
                }
            } else {
                HStack {
                    Text("% of Max")
                        .accessibilityHidden(true)
                    TextField("% of Max", value: clearablePercentOfMaxBinding, format: .number)
                        .focused(focusedField, equals: .setWeight(set.id))
                        .keyboardType(.numberPad)
                        .accessibilityLabel("Percent of Max")
                        .accessibilityValue(percentOfMaxAccessibilityValue)
                    if let suggestedWeight = weightSuggestionModel.suggestedWeight(for: set, exerciseMax: exerciseMax) {
                        Text("≈ \(suggestedWeight, format: .number) kg")
                            .foregroundStyle(.secondary)
                            .accessibilityHidden(true)
                    }
                }
            }
        }
            .contentShape(Rectangle())
            .onTapGesture { focusedField.wrappedValue = nil }
    }

    // MARK: Private properties

    private let exerciseMax: Double
    private let fieldValueStrategy: NumberFieldValueStrategy
    private let focusedField: FocusState<ExerciseEditorView.Field?>.Binding
    private let weightSuggestionModel = WeightSuggestionModel()
    private var clearablePercentOfMaxBinding: Binding<Int?> {
        Binding {
            fieldValueStrategy.displayedValue(for: percentOfMaxBinding.wrappedValue, isFocused: weightFieldFocused)
        } set: { percentOfMaxBinding.wrappedValue = $0 ?? 0 }
    }
    private var clearableWarmUpWeightBinding: Binding<Double?> {
        Binding {
            fieldValueStrategy.displayedValue(for: warmUpWeightBinding.wrappedValue, isFocused: weightFieldFocused)
        } set: { warmUpWeightBinding.wrappedValue = $0 ?? 0 }
    }
    private var kindBinding: Binding<SetKind> {
        Binding { set.kind } set: { set.setKind(to: $0) }
    }
    private var percentOfMaxAccessibilityValue: String {
        guard let percent = clearablePercentOfMaxBinding.wrappedValue else {
            return ""
        }

        var displayedSet = set
        displayedSet.percentOfMax = percent

        guard let suggestedWeight = weightSuggestionModel.suggestedWeight(
            for: displayedSet, exerciseMax: exerciseMax
        ) else {
            return "\(percent) percent"
        }

        return "\(percent) percent, approximately \(suggestedWeight.formatted()) kilograms"
    }
    private var percentOfMaxBinding: Binding<Int> {
        Binding { set.percentOfMax ?? 0 } set: { set.percentOfMax = $0 }
    }
    @Binding
    private var set: SetTemplate
    private var warmUpWeightAccessibilityValue: String {
        guard let displayedValue = clearableWarmUpWeightBinding.wrappedValue else {
            return ""
        }
        return "\(displayedValue.formatted()) kilograms"
    }
    private var warmUpWeightBinding: Binding<Double> {
        Binding { set.warmUpWeight ?? 0 } set: { set.warmUpWeight = $0 }
    }
    private var weightFieldFocused: Bool { focusedField.wrappedValue == .setWeight(set.id) }

    // MARK: - Initialization

    /// Creates a set row view.
    /// - Parameters:
    ///   - set: A binding to the set template being edited.
    ///   - exerciseMax: The exercise's current working max in kg, used to suggest a weight.
    ///   - focusedField: The enclosing exercise editor's shared focus state, which the row clears when anything but its weight field is touched.
    ///   - fieldValueStrategy: Decides what the weight/percent fields should currently display.
    init(
        set: Binding<SetTemplate>,
        exerciseMax: Double,
        focusedField: FocusState<ExerciseEditorView.Field?>.Binding,
        fieldValueStrategy: NumberFieldValueStrategy = NumberFieldValueStrategy()
    ) {
        self.exerciseMax = exerciseMax
        self.focusedField = focusedField
        self.fieldValueStrategy = fieldValueStrategy

        _set = set
    }

}

// MARK: -

#Preview {
    @Previewable
    @FocusState
    var focusedField: ExerciseEditorView.Field?
    @Previewable
    @State
    var set = SetTemplate(kind: .working, targetReps: 5, position: 0, percentOfMax: 80)

    Form {
        SetRowView(set: $set, exerciseMax: 100, focusedField: $focusedField)
    }
}
