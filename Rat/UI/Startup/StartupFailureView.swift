import SwiftUI

/// Explains that saved data could not be opened and lets the user retry startup.
struct StartupFailureView: View {

    // MARK: - Properties

    // MARK: View protocol properties

    var body: some View {
        ScrollView {
            VStack(spacing: 20.0) {
                Image(systemName: "exclamationmark.triangle")
                    .font(.largeTitle)
                    .accessibilityHidden(true)
                Text("Couldn't Open Saved Workout Data")
                    .font(.title2)
                    .accessibilityAddTraits(.isHeader)
                Text("Rat has not reset or replaced your store. Review the details below, then try again.")
                    .multilineTextAlignment(.center)
                Text(errorMessage)
                    .font(.footnote)
                    .foregroundStyle(.secondary)
                    .textSelection(.enabled)
                Button("Try Again") { onRetry() }
                    .buttonStyle(.borderedProminent)
            }
                .frame(maxWidth: 480.0)
                .frame(maxWidth: .infinity)
                .padding()
        }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
    }

    // MARK: Private properties

    private let errorMessage: String
    private let onRetry: () -> Void

    // MARK: - Initialization

    /// Creates a startup failure screen.
    /// - Parameters:
    ///   - errorMessage: The latest error details, which can help diagnose why startup failed.
    ///   - onRetry: The action to run when the user requests another startup attempt.
    init(errorMessage: String, onRetry: @escaping () -> Void) {
        self.errorMessage = errorMessage
        self.onRetry = onRetry
    }

}
