/// Computes suggested weights for planned sets and working max changes from logged weights.
struct WeightSuggestionModel {

    // MARK: - Properties

    // MARK: Private properties

    private let weightIncrement = 0.5

    // MARK: - Methods

    /// The suggested weight for a working set, in kg, rounded to the nearest 0.5 kg.
    /// - Parameters:
    ///   - set: The set template to suggest a weight for.
    ///   - exerciseMax: The current working max for the exercise the set belongs to, in kg.
    /// - Returns: The suggested weight, or `nil` for a warm-up or a missing percentage.
    func suggestedWeight(for set: SetTemplate, exerciseMax: Double) -> Double? {
        guard set.kind == .working,
              let percentOfMax = set.percentOfMax else {
            return nil
        }
        return roundedWeight(exerciseMax * Double(percentOfMax) / 100.0)
    }

    /// Infers a working max from changed weights on completed sets with positive percentages.
    /// - Parameters:
    ///   - exercise: The exercise used to seed the workout.
    ///   - weightsBySetID: Logged weights in kg keyed by their original set template IDs.
    /// - Returns: A proposed change or conflict, or `nil` if no working max update is needed.
    func workingMaxEdit(
        for exercise: ExerciseTemplate, weightsBySetID: [SetTemplate.ID : Double]
    ) -> WorkingMaxEdit? {
        let edits = exercise.setTemplates.compactMap { set -> WeightEdit? in
            guard let weight = weightsBySetID[set.id],
                  weight.isFinite,
                  weight >= .zero,
                  let percent = set.percentOfMax,
                  percent > .zero,
                  let suggestion = suggestedWeight(for: set, exerciseMax: exercise.max),
                  weight != suggestion else {
                return nil
            }
            return (set, weight, Double(percent))
        }
        guard !edits.isEmpty else {
            return nil
        }

        let proposedMax = inferredMax(from: edits)
        guard proposedMax != exercise.max else {
            return nil
        }

        return WorkingMaxEdit(original: exercise, proposedMax: proposedMax, sourceSets: edits.map(\.source))
    }

    // MARK: Private methods

    private func inferredMax(from edits: [WeightEdit]) -> Double? {
        var lowestEstimate = Double.infinity
        var highestEstimate = Double.zero

        var lowerBound = Double.zero
        var upperBound = Double.infinity

        for edit in edits {
            let estimate = edit.weight * 100.0 / edit.percent

            lowestEstimate = min(lowestEstimate, estimate)
            highestEstimate = max(highestEstimate, estimate)

            let weight = roundedWeight(edit.weight)

            lowerBound = max(lowerBound, (weight - weightIncrement / 2.0) * 100.0 / edit.percent)
            upperBound = min(upperBound, (weight + weightIncrement / 2.0) * 100.0 / edit.percent)
        }
        guard lowerBound < upperBound else {
            return nil
        }

        let estimate = lowestEstimate + (highestEstimate - lowestEstimate) / 2.0
        let midpoint = lowerBound + (upperBound - lowerBound) / 2.0

        return [
            estimate,
            estimate.nextUp,
            estimate.nextDown,
            midpoint
        ]
            .first { candidate in
                candidate.isFinite
                    && edits.allSatisfy { roundedWeight(candidate * $0.percent / 100.0) == roundedWeight($0.weight) }
            }
    }

    private func roundedWeight(_ weight: Double) -> Double {
        (weight / weightIncrement).rounded() * weightIncrement
    }

    // MARK: -

    private typealias WeightEdit = (source: SetTemplate, weight: Double, percent: Double)

}
