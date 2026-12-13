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
    @State private var selectedTab: AppTab = .path

    var body: some View {
        TabView(selection: $selectedTab) {
            ForEach(AppTab.allCases) { tab in
                Tab(tab.title, systemImage: tab.systemImage, value: tab) {
                    TabPlaceholderView(tab: tab)
                }
            }
        }
        .tint(DS.Colors.accent)
    }
}

private struct TabPlaceholderView: View {
    let tab: AppTab

    var body: some View {
        NavigationStack {
            ScrollView {
                GlassContainer(spacing: DS.Spacing.md) {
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
                                Text("Phase 1 Shell Ready")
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
                .padding(DS.Spacing.md)
            }
            .background(DS.Colors.surfaceBackground)
            .navigationTitle(tab.title)
        }
    }
}

#Preview {
    RootTabView()
}
