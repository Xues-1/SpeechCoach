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
                StudioShellView(activeDrill: activeDrill) {
                    activeDrill = nil
                }
            }

            Tab(AppTab.notecards.title, systemImage: AppTab.notecards.systemImage, value: AppTab.notecards) {
                TabPlaceholderView(tab: .notecards)
            }

            Tab(AppTab.progress.title, systemImage: AppTab.progress.systemImage, value: AppTab.progress) {
                TabPlaceholderView(tab: .progress)
            }
        }
        .tint(DS.Colors.accent)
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
    }
}

private struct StudioShellView: View {
    let activeDrill: DrillLaunchRequest?
    let onClearDrill: () -> Void

    var body: some View {
        NavigationStack {
            ScrollView {
                GlassContainer(spacing: DS.Spacing.md) {
                    VStack(alignment: .leading, spacing: DS.Spacing.md) {
                        if let drill = activeDrill {
                            VStack(alignment: .leading, spacing: DS.Spacing.sm) {
                                HStack {
                                    Label(drill.drillType.displayName, systemImage: drill.drillType.systemImage)
                                        .font(DS.Typography.caption.weight(.semibold))
                                        .foregroundStyle(DS.Colors.accent)
                                    Spacer()
                                    Button("Clear") {
                                        onClearDrill()
                                    }
                                    .font(DS.Typography.caption)
                                }

                                Text(drill.title)
                                    .font(DS.Typography.title2)

                                Text(drill.cueText)
                                    .font(DS.Typography.subheadline)
                                    .foregroundStyle(.secondary)

                                Divider()

                                Text(drill.promptText)
                                    .font(DS.Typography.body)

                                Text("Phase 4 will wire the live PracticeStudioView & ScorecardView to this selected drill.")
                                    .font(DS.Typography.caption)
                                    .foregroundStyle(.secondary)
                                    .padding(.top, DS.Spacing.xs)
                            }
                            .frame(maxWidth: .infinity, alignment: .leading)
                            .padding(DS.Spacing.lg)
                            .glassSurface()
                        } else {
                            TabPlaceholderCard(tab: .studio)
                        }
                    }
                    .padding(DS.Spacing.md)
                }
            }
            .background(DS.Colors.surfaceBackground)
            .navigationTitle(AppTab.studio.title)
        }
    }
}

private struct TabPlaceholderView: View {
    let tab: AppTab

    var body: some View {
        NavigationStack {
            ScrollView {
                GlassContainer(spacing: DS.Spacing.md) {
                    TabPlaceholderCard(tab: tab)
                        .padding(DS.Spacing.md)
                }
            }
            .background(DS.Colors.surfaceBackground)
            .navigationTitle(tab.title)
        }
    }
}

private struct TabPlaceholderCard: View {
    let tab: AppTab

    var body: some View {
        VStack(alignment: .leading, spacing: DS.Spacing.md) {
            HStack(spacing: DS.Spacing.sm) {
                Image(systemName: tab.systemImage)
                    .font(.title2)
                    .foregroundStyle(DS.Colors.accent)
                    .frame(width: DS.Metrics.minTouchTarget, height: DS.Metrics.minTouchTarget)
                    .glassCapsule()

                VStack(alignment: .leading, spacing: DS.Spacing.xs) {
                    Text(tab.title)
                        .font(DS.Typography.title2)
                    Text("Ready for Next Phase")
                        .font(DS.Typography.caption)
                        .foregroundStyle(.secondary)
                }
            }

            Text(tab.subtitle)
                .font(DS.Typography.body)
                .foregroundStyle(.secondary)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(DS.Spacing.lg)
        .glassSurface()
    }
}

#Preview {
    RootTabView()
}
