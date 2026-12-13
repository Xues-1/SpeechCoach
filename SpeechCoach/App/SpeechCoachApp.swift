import SwiftData
import SwiftUI

@main
struct SpeechCoachApp: App {
    var body: some Scene {
        WindowGroup {
            RootTabView()
                .preferredColorScheme(.light)
        }
        .modelContainer(for: [UserProfile.self, LessonNode.self, PracticeSession.self, NotecardDeck.self])
    }
}
