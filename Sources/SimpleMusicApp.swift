import SwiftUI

@main
struct SimpleMusicApp: App {
    @StateObject private var audio = AudioManager()

    var body: some Scene {
        WindowGroup {
            LibraryView()
                .environmentObject(audio)
        }
    }
}
