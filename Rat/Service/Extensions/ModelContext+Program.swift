import Foundation
import SwiftData

extension ModelContext {

    // MARK: - Methods

    /// Inserts a program or replaces one with the same ID, leaving the caller to save the context.
    /// - Parameter program: The program to store.
    /// - Throws: An error if the existing program couldn't be fetched.
    func replace(_ program: Program) throws {
        let id = program.id
        let descriptor = FetchDescriptor<ProgramEntity>(predicate: #Predicate { $0.id == id })

        for entity in try fetch(descriptor) {
            delete(entity)
        }

        insert(makeEntity(program: program))
    }

    // MARK: Private methods

    private func makeEntity(program: Program) -> ProgramEntity {
        let entity = ProgramEntity(name: program.name, id: program.id)
        entity.dayTemplates = program.dayTemplates.map(makeEntity(day:))

        return entity
    }

    private func makeEntity(day: DayTemplate) -> DayTemplateEntity {
        let entity = DayTemplateEntity(name: day.name, position: day.position, id: day.id)
        entity.exerciseTemplates = day.exerciseTemplates.map(makeEntity(exercise:))

        return entity
    }

    private func makeEntity(exercise: ExerciseTemplate) -> ExerciseTemplateEntity {
        let entity = ExerciseTemplateEntity(
            name: exercise.name, position: exercise.position, max: exercise.max, id: exercise.id
        )
        entity.setTemplates = exercise.setTemplates.map(makeEntity(set:))

        return entity
    }

    private func makeEntity(set: SetTemplate) -> SetTemplateEntity {
        SetTemplateEntity(
            kind: set.kind,
            targetReps: set.targetReps,
            position: set.position,
            warmUpWeight: set.warmUpWeight,
            percentOfMax: set.percentOfMax,
            id: set.id
        )
    }

}
