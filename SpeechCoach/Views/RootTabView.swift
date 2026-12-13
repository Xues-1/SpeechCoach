import SwiftData
import SwiftUI

/// Top-level four-tab navigation shell for SpeechCoach.
enum AppTab: String, CaseIterable, Identifiable, Sendable {
    case path
    case studio
    case notecards
    case progress

    var id: String { rawValue }

    var title: String {
        switch self {
        case .path: "Path"
        case .studio: "Studio"
        case .notecards: "Notecards"
        case .progress: "Progress"
        }
    }

    var systemImage: String {
        switch self {
        case .path: "point.topleft.down.to.point.bottomright.curvepath"
        case .studio: "mic.fill"
        case .notecards: "rectangle.stack.fill"
        case .progress: "chart.xyaxis.line"
        }
    }

    var subtitle: String {
        switch self {
        case .path: "16-node progressive skill tree and daily 2-minute focus."
        case .studio: "Live pace HUD, pitch waveform ring, and tap-to-hear scorecard."
        case .notecards: "Swipeable rehearsal cue cards and on-device outline builder."
        case .progress: "Day 1 vs. Today comparison, trends, and coach settings."
        }
    }
}

struct RootTabView: View {
    @Environment(\.modelContext) private var modelContext
    @Query private var profiles: [UserProfile]

    @State private var selectedTab: AppTab = .path
    @State private var activeDrill: DrillLaunchRequest?
    @State private var showOnboarding = false
    @State private var showSettings = false

    private var currentProfile: UserProfile? {
        profiles.first
    }

    var body: some View {
        TabView(selection: $selectedTab) {
            Tab(AppTab.path.title, systemImage: AppTab.path.systemImage, value: AppTab.path) {
                SkillPathView { drill in
                    activeDrill = drill
                    selectedTab = .studio
                }
            }

            Tab(AppTab.studio.title, systemImage: AppTab.studio.systemImage, value: AppTab.studio) {
                PracticeStudioView(activeDrill: $activeDrill)
            }

            Tab(AppTab.notecards.title, systemImage: AppTab.notecards.systemImage, value: AppTab.notecards) {
                NotecardsView()
            }

            Tab(AppTab.progress.title, systemImage: AppTab.progress.systemImage, value: AppTab.progress) {
                ProgressDashboardView(onOpenSettings: {
                    showSettings = true
                })
            }
        }
        .tint(DS.Colors.accent)
        .preferredColorScheme(.dark)
        .modifier(TabBarMinimizeModifier())
        .hapticSelection(trigger: selectedTab)
        .task {
            CurriculumSeeder.seedIfNeeded(context: modelContext)
            if let profile = profiles.first, !profile.hasCompletedOnboarding {
                showOnboarding = true
            }
        }
        .onChange(of: profiles.first?.hasCompletedOnboarding) { _, completed in
            if completed == false {
                showOnboarding = true
            }
        }
        .fullScreenCover(isPresented: $showOnboarding) {
            if let profile = currentProfile {
                OnboardingFlowView(profile: profile) {
                    showOnboarding = false
                }
            }
        }
        .sheet(isPresented: $showSettings) {
            SettingsView()
        }
    }
}

private struct TabBarMinimizeModifier: ViewModifier {
    func body(content: Content) -> some View {
        if #available(iOS 26, *) {
            content.tabBarMinimizeBehavior(.onScrollDown)
        } else {
            content
        }
    }
}

#Preview {
    RootTabView()
}
