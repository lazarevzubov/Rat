import Testing
@testable
import Rat

struct WeightSuggestionModelTests {

    // MARK: - Methods

    @Test
    func suggestedWeight_returnsNil_whenWarmUp() {
        let set = SetTemplate(kind: .warmUp, targetReps: 10, position: 0, warmUpWeight: 20.0)

        #expect(
            WeightSuggestionModel().suggestedWeight(for: set, exerciseMax: 100.0) == nil,
            "Warm-up sets have no suggested weight."
        )
    }

    @Test
    func suggestedWeight_returnsNil_whenPercentOfMaxMissing() {
        let set = SetTemplate(kind: .working, targetReps: 10, position: 0)

        #expect(
            WeightSuggestionModel().suggestedWeight(for: set, exerciseMax: 100.0) == nil,
            "A working set without a percent has no suggested weight."
        )
    }

    @Test
    func suggestedWeight_returnsExactValue_whenAlreadyRounded() {
        let set = SetTemplate(kind: .working, targetReps: 10, position: 0, percentOfMax: 50)

        #expect(WeightSuggestionModel().suggestedWeight(for: set, exerciseMax: 100.0) == 50.0, "50% of 100 kg is 50 kg.")
    }

    @Test
    func suggestedWeight_roundsDownToNearestHalfKilogram_whenBelowMidpoint() {
        let set = SetTemplate(kind: .working, targetReps: 10, position: 0, percentOfMax: 50)

        #expect(
            WeightSuggestionModel().suggestedWeight(for: set, exerciseMax: 90.2) == 45.0,
            "50% of 90.2 kg is 45.1 kg, which rounds down to 45 kg."
        )
    }

    @Test
    func suggestedWeight_roundsUpToNearestHalfKilogram_whenAboveMidpoint() {
        let set = SetTemplate(kind: .working, targetReps: 10, position: 0, percentOfMax: 80)

        #expect(
            WeightSuggestionModel().suggestedWeight(for: set, exerciseMax: 61.0) == 49.0,
            "80% of 61 kg is 48.8 kg, which rounds up to 49 kg."
        )
    }

    @Test(
        arguments: [
            49.0,
            48.8
        ]
    )
    func workingMaxEdit_roundedOrExactOriginalWeight_preservesOriginalMax(weight: Double) {
        let set = SetTemplate(kind: .working, targetReps: 5, position: 0, percentOfMax: 80)
        let exercise = ExerciseTemplate(name: "Bench Press", position: 0, max: 61, setTemplates: [set])

        let edit = WeightSuggestionModel().workingMaxEdit(for: exercise, weightsBySetID: [set.id : weight])
        #expect(edit == nil, "Logging the rounded or exact 80% weight must leave the 61 kg max unchanged.")
    }

    @Test
    func workingMaxEdit_fractionalWeight_usesExactLoggedValue() {
        let set = SetTemplate(kind: .working, targetReps: 5, position: 0, percentOfMax: 80)
        let exercise = ExerciseTemplate(name: "Bench Press", position: 0, max: 100, setTemplates: [set])

        let edit = WeightSuggestionModel().workingMaxEdit(for: exercise, weightsBySetID: [set.id : 84.1])
        #expect(edit?.proposedMax == 105.125, "A single edited weight determines the max before suggestion rounding.")
    }

    @Test
    func workingMaxEdit_weightAtRoundingBoundary_roundsNextSuggestionUp() {
        let set = SetTemplate(kind: .working, targetReps: 5, position: 0, percentOfMax: 60)
        let exercise = ExerciseTemplate(name: "Bench Press", position: 0, max: 60, setTemplates: [set])

        let model = WeightSuggestionModel()
        let edit = model.workingMaxEdit(for: exercise, weightsBySetID: [set.id : 38.75])

        let weight = edit?.proposedMax.flatMap { model.suggestedWeight(for: set, exerciseMax: $0) }
        #expect(weight == 39, "An edited 38.75 kg at 60% still rounds up after calculating the working max.")
    }

    @Test
    func workingMaxEdit_missingOrNonPositivePercentages_ignoresUnusableWeights() {
        let missing = SetTemplate(kind: .working, targetReps: 5, position: 0)
        let zero = SetTemplate(kind: .working, targetReps: 5, position: 1, percentOfMax: 0)
        let negative = SetTemplate(kind: .working, targetReps: 5, position: 2, percentOfMax: -10)

        let exercise = ExerciseTemplate(
            name: "Bench Press",
            position: 0,
            max: 100,
            setTemplates: [
                missing,
                zero,
                negative
            ]
        )

        let edit = WeightSuggestionModel().workingMaxEdit(
            for: exercise,
            weightsBySetID: [
                missing.id : 80,
                zero.id : 50,
                negative.id : 60
            ]
        )
        #expect(edit == nil, "Only sets with a positive percentage can imply a working max.")
    }

    @Test
    func workingMaxEdit_overlappingRanges_reproducesBothWeightsInEitherOrder() {
        let lighter = SetTemplate(kind: .working, targetReps: 8, position: 0, percentOfMax: 25)
        let heavier = SetTemplate(kind: .working, targetReps: 5, position: 1, percentOfMax: 100)

        var exercise = ExerciseTemplate(
            name: "Bench Press",
            position: 0,
            max: 90,
            setTemplates: [
                lighter,
                heavier
            ]
        )

        let weights = [
            lighter.id : 25.0,
            heavier.id : 101.0
        ]

        let model = WeightSuggestionModel()
        let proposedMax = model.workingMaxEdit(for: exercise, weightsBySetID: weights)?.proposedMax

        exercise.setTemplates.reverse()

        let reversedMax = model.workingMaxEdit(for: exercise, weightsBySetID: weights)?.proposedMax
        let suggestions = exercise.setTemplates.map { set in
            proposedMax.flatMap { model.suggestedWeight(for: set, exerciseMax: $0) }
        }

        #expect(
            (proposedMax == reversedMax)
                && (suggestions == [
                        101,
                        25
                    ]),
            "The common range gives the same max in either order even when neither individual max fits both sets."
        )
    }

    @Test
    func workingMaxEdit_adjacentWeightsAtSamePercentage_reportsConflict() {
        let first = SetTemplate(kind: .working, targetReps: 8, position: 0, percentOfMax: 80)
        let second = SetTemplate(kind: .working, targetReps: 5, position: 1, percentOfMax: 80)

        let exercise = ExerciseTemplate(
            name: "Bench Press",
            position: 0,
            max: 100,
            setTemplates: [
                first,
                second
            ]
        )
        let edit = WeightSuggestionModel().workingMaxEdit(
            for: exercise,
            weightsBySetID: [
                first.id : 64,
                second.id : 64.5
            ]
        )

        #expect(
            (edit != nil)
                && (edit?.proposedMax == nil),
            "Two different half-kilo suggestions at the same percentage cannot share a working max."
        )
    }

}
