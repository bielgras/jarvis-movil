import SwiftUI

@main
struct JarvisApp: App {
    @StateObject private var brain = Brain.shared

    var body: some Scene {
        WindowGroup {
            ContentView()
                .environmentObject(brain)
                .preferredColorScheme(.dark)
        }
    }
}
