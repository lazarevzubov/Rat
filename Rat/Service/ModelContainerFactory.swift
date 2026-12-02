import SwiftData

/// Creates model containers without replacing unreadable on-disk stores.
enum ModelContainerFactory {

    // MARK: - Methods

    /// Creates a model container for the given schema and configuration.
    ///
    /// - Parameters:
    ///   - schema: The schema of the container to create.
    ///   - configuration: The configuration of the container to create.
    /// - Returns: The created model container.
    /// - Throws: The error produced when SwiftData cannot create or open the model container.
    static func makeModelContainer(schema: Schema, configuration: ModelConfiguration) throws -> ModelContainer {
        try ModelContainer(for: schema, configurations: configuration)
    }

}
