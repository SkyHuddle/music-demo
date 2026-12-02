import SwiftUI

@main
@MainActor
struct PrototypeApp: App {

    /// Created once; owns the single player for the app's lifetime.
    @State private var model = AppModel()

    var body: some Scene {
        WindowGroup {
            RootView(model: model)
        }
    }
}
