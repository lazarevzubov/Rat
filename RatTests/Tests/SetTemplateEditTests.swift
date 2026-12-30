import Foundation
@testable
import Rat
import Testing

struct SetTemplateEditTests {

    // MARK: - Methods

    @Test
    func init_warmUpWithoutWeight_changesOnlyReps() {
        let template = SetTemplate(kind: .warmUp, targetReps: 10, position: 0)
        let set = LoggedSet(kind: .warmUp, weight: 0, reps: 12, position: 0)

        let edit = SetTemplateEdit(loggedSet: set, exerciseTemplateID: UUID(), original: template)
        #expect(
            (edit?.targetReps == 12)
                && (edit?.warmUpWeight == nil),
            "The zero shown for an unspecified warm-up weight leaves the stored weight unspecified."
        )
    }

    @Test
    func init_warmUpWeightReducedToZero_changesOnlyWeight() {
        let template = SetTemplate(kind: .warmUp, targetReps: 10, position: 0, warmUpWeight: 20)
        let set = LoggedSet(kind: .warmUp, weight: 0, reps: 10, position: 0)

        let edit = SetTemplateEdit(loggedSet: set, exerciseTemplateID: UUID(), original: template)
        #expect(
            (edit?.targetReps == nil)
                && (edit?.warmUpWeight == 0),
            "Explicitly reducing a non-zero warm-up weight to zero preserves the original rep target."
        )
    }

    @Test
    func init_editedWorkingSet_changesRepsWithoutAssigningWarmUpWeight() {
        let template = SetTemplate(kind: .working, targetReps: 5, position: 0, percentOfMax: 80)
        let set = LoggedSet(kind: .working, weight: 84, reps: 6, position: 0)

        let edit = SetTemplateEdit(loggedSet: set, exerciseTemplateID: UUID(), original: template)
        #expect(
            (edit?.targetReps == 6)
                && (edit?.warmUpWeight == nil),
            "A working set can update its rep target without acquiring a fixed weight."
        )
    }

    @Test
    func init_workingWeightOnly_leavesSetDefaultsUnchanged() {
        let template = SetTemplate(kind: .working, targetReps: 5, position: 0, percentOfMax: 80)
        let set = LoggedSet(kind: .working, weight: 84, reps: 5, position: 0)

        #expect(
            SetTemplateEdit(loggedSet: set, exerciseTemplateID: UUID(), original: template) == nil,
            "A working weight alone changes neither the set's rep target nor its percentage."
        )
    }

    @Test
    func init_mismatchedSetKinds_ignoresChanges() {
        let template = SetTemplate(kind: .warmUp, targetReps: 10, position: 0, warmUpWeight: 20)
        let set = LoggedSet(kind: .working, weight: 84, reps: 6, position: 0)

        #expect(
            SetTemplateEdit(loggedSet: set, exerciseTemplateID: UUID(), original: template) == nil,
            "A logged set of a different kind cannot change the original template."
        )
    }

}
