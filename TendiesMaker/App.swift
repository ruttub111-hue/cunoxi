import SwiftUI

@main
struct TendiesMakerApp: App {
    var body: some Scene {
        WindowGroup {
            ProjectsListView()
                .preferredColorScheme(.dark)
        }
    }
}
