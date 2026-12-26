import SwiftUI

@main
struct FlashlightApp: App {
    @StateObject private var controller = FlashlightController()

    var body: some Scene {
        WindowGroup {
            ContentView()
                .environmentObject(controller)
                .preferredColorScheme(.dark)
        }
    }
}
