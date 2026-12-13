import SwiftData
import SwiftUI

struct SkillPathView: View {
    @Query(sort: [
        SortDescriptor(\LessonNode.unitNumber),
        SortDescriptor(\LessonNode.orderIndex)
    ]) private var lessons: [LessonNode]

    @Query(sort: [
        SortDescriptor(\PracticeSession.timestamp, order: .reverse)
    ]) private var sessions: [PracticeSession]

    @Query private var profiles: [UserProfile]

    let onStartDrill: (DrillLaunchRequest) -> Void

    @State private var selectedDrill: DrillLaunchRequest?
    @State private var showWarmUpInfo = false
    @State private var pulseActiveNode = false

    private var profile: UserProfile? { profiles.first }

    private var adaptiveFocus: AdaptiveFocusDrill {
        let unlocked = lessons.filter(\.isUnlocked)
        return AdaptiveFocusService.recommend(sessions: sessions, unlockedNodes: unlocked)
    }

    var body: some View {
        NavigationStack {
            ScrollView {
                GlassContainer(spacing: DS.Spacing.lg) {
                    VStack(alignment: .leading, spacing: DS.Spacing.lg) {
                        statusHeaderStrip
                        warmUpStripCard
                        adaptiveFocusCard
                        windingSkillTree
                    }
                    .padding(DS.Spacing.md)
                }
            }
            .background(DS.Colors.surfaceBackground.ignoresSafeArea())
            .navigationTitle("Skill Path")
            .sheet(item: $selectedDrill) { drill in
                LessonDetailSheet(drill: drill) { launched in
                    onStartDrill(launched)
                }
            }
            .alert("Today's 60s Warm-Up", isPresented: $showWarmUpInfo) {
                Button("Got It", role: .cancel) {}
            } message: {
                Text("Short physical and vocal warm-ups release throat tension, engage diaphragmatic breath support, and wake up chest resonance before you speak.")
            }
            .onAppear {
                withAnimation(DS.Motion.bouncy.repeatForever(autoreverses: true)) {
                    pulseActiveNode = true
                }
            }
        }
    }

    // MARK: - Top Status Strip

    private var statusHeaderStrip: some View {
        HStack(spacing: DS.Spacing.sm) {
            HStack(spacing: 6) {
                Image(systemName: "flame.fill")
                    .foregroundStyle(DS.Colors.warningAmber)
                Text("\(profile?.currentStreak ?? 0)d")
                    .font(DS.Typography.hudTimer)
            }
            .padding(.horizontal, DS.Spacing.md)
            .frame(minHeight: DS.Metrics.minTouchTarget)
            .glassCapsule()

            HStack(spacing: 6) {
                Image(systemName: "sparkles")
                    .foregroundStyle(DS.Colors.accent)
                Text("\(profile?.totalXP ?? 0) XP")
                    .font(DS.Typography.hudTimer)
            }
            .padding(.horizontal, DS.Spacing.md)
            .frame(minHeight: DS.Metrics.minTouchTarget)
            .glassCapsule()

            Spacer()

            if let track = profile?.selectedTrack {
                Label(track.shortTitle, systemImage: track.systemImage)
                    .font(DS.Typography.caption.weight(.semibold))
                    .foregroundStyle(DS.Colors.cobalt)
                    .padding(.horizontal, DS.Spacing.md)
                    .frame(minHeight: DS.Metrics.minTouchTarget)
                    .glassCapsule()
            }
        }
    }

    // MARK: - 3-Circle Today's Warm-Up Strip

    private var warmUpStripCard: some View {
        VStack(alignment: .leading, spacing: DS.Spacing.md) {
            HStack {
                Text("Today's Warm-Up")
                    .font(DS.Typography.headline)
                Spacer()
                Button {
                    showWarmUpInfo = true
                } label: {
                    Image(systemName: "info.circle")
                        .font(.body)
                        .foregroundStyle(.secondary)
                        .frame(width: DS.Metrics.minTouchTarget, height: DS.Metrics.minTouchTarget)
                }
                .accessibilityLabel("About Today's Warm-Up")
            }

            HStack(spacing: DS.Spacing.md) {
                ForEach(WarmUpExercise.dailyStrip) { warmUp in
                    Button {
                        selectedDrill = DrillLaunchRequest(warmUp: warmUp)
                    } label: {
                        VStack(spacing: DS.Spacing.sm) {
                            ZStack {
                                Circle()
                                    .fill(warmUp.tint.opacity(0.18))
                                    .frame(width: 64, height: 64)
                                Circle()
                                    .strokeBorder(warmUp.tint.opacity(0.65), lineWidth: 2.5)
                                    .frame(width: 64, height: 64)
                                Image(systemName: warmUp.systemImage)
                                    .font(.title2.weight(.semibold))
                                    .foregroundStyle(warmUp.tint)
                            }

                            Text(warmUp.shortName)
                                .font(DS.Typography.subheadline.weight(.medium))
                                .foregroundStyle(.primary)
                        }
                        .frame(maxWidth: .infinity, minHeight: DS.Metrics.minTouchTarget)
                    }
                    .buttonStyle(.plain)
                }
            }
        }
        .padding(DS.Spacing.md)
        .glassSurface()
    }

    // MARK: - Pinned Adaptive Daily Focus Card

    private var adaptiveFocusCard: some View {
        let focus = adaptiveFocus
        return VStack(alignment: .leading, spacing: DS.Spacing.sm) {
            HStack {
                Label("TODAY'S 2-MINUTE FOCUS", systemImage: "target")
                    .font(.caption.weight(.bold))
                    .foregroundStyle(DS.Colors.accent)
                Spacer()
                Text(focus.weakestMetric.displayName)
                    .font(DS.Typography.caption.weight(.semibold))
                    .foregroundStyle(DS.Colors.cobalt)
                    .padding(.horizontal, DS.Spacing.sm)
                    .padding(.vertical, 4)
                    .glassCapsule()
            }

            Text(focus.title)
                .font(DS.Typography.title2)

            Text(focus.rationale)
                .font(DS.Typography.subheadline)
                .foregroundStyle(.secondary)

            Button {
                selectedDrill = DrillLaunchRequest(adaptiveFocus: focus)
            } label: {
                HStack {
                    Image(systemName: "play.fill")
                    Text("Practice Now")
                }
                .font(DS.Typography.headline)
                .foregroundStyle(.white)
                .frame(maxWidth: .infinity, minHeight: DS.Metrics.minTouchTarget)
                .background(DS.Colors.accent, in: Capsule())
            }
            .buttonStyle(.plain)
            .padding(.top, DS.Spacing.xs)
        }
        .padding(DS.Spacing.md)
        .glassSurface()
    }

    // MARK: - Winding 16-Node Skill Tree

    private var windingSkillTree: some View {
        VStack(spacing: DS.Spacing.xl) {
            ForEach(1...4, id: \.self) { unitNumber in
                let unitNodes = lessons.filter { $0.unitNumber == unitNumber }
                if !unitNodes.isEmpty {
                    unitSection(unitNumber: unitNumber, nodes: unitNodes)
                }
            }
        }
        .padding(.bottom, DS.Spacing.xl)
    }

    private func unitSection(unitNumber: Int, nodes: [LessonNode]) -> some View {
        let passedCount = nodes.filter(\.isPassed).count
        let unitTitle = nodes.first?.unitTitle ?? "Unit \(unitNumber)"

        return VStack(spacing: DS.Spacing.lg) {
            // Unit Banner
            HStack {
                VStack(alignment: .leading, spacing: 2) {
                    Text("UNIT \(unitNumber)")
                        .font(.caption.weight(.bold))
                        .foregroundStyle(DS.Colors.accent)
                    Text(unitTitle)
                        .font(DS.Typography.title2)
                }
                Spacer()
                Text("\(passedCount)/\(nodes.count)")
                    .font(DS.Typography.hudTimer)
                    .foregroundStyle(.secondary)
                    .padding(.horizontal, DS.Spacing.sm)
                    .padding(.vertical, 6)
                    .glassCapsule()
            }
            .padding(DS.Spacing.md)
            .glassSurface()

            // Winding Nodes
            VStack(spacing: DS.Spacing.lg) {
                ForEach(Array(nodes.enumerated()), id: \.element.id) { idx, node in
                    let xOffset = windingOffset(for: idx)
                    skillNodeRow(node: node, xOffset: xOffset)
                }
            }
            .frame(maxWidth: .infinity)
        }
    }

    private func skillNodeRow(node: LessonNode, xOffset: CGFloat) -> some View {
        let isActiveCurrent = node.isUnlocked && !node.isPassed

        return Button {
            selectedDrill = DrillLaunchRequest(lesson: node)
        } label: {
            VStack(spacing: DS.Spacing.xs) {
                ZStack {
                    if isActiveCurrent {
                        Circle()
                            .stroke(DS.Colors.accent.opacity(0.35), lineWidth: 6)
                            .frame(width: 82, height: 82)
                            .scaleEffect(pulseActiveNode ? 1.07 : 0.96)
                    }

                    Circle()
                        .fill(nodeFillColor(for: node))
                        .frame(width: 72, height: 72)
                        .overlay(
                            Circle()
                                .strokeBorder(nodeBorderColor(for: node), lineWidth: 3)
                        )

                    Image(systemName: nodeIcon(for: node))
                        .font(.title2.weight(.semibold))
                        .foregroundStyle(nodeIconColor(for: node))

                    if let best = node.bestScore {
                        Text("\(best)")
                            .font(.caption2.weight(.bold).monospacedDigit())
                            .foregroundStyle(.white)
                            .padding(.horizontal, 7)
                            .padding(.vertical, 2)
                            .background(node.isMastered ? DS.Colors.masteryGold : (node.isPassed ? DS.Colors.optimalGreen : DS.Colors.accent), in: Capsule())
                            .offset(y: 34)
                    }
                }
                .frame(minWidth: DS.Metrics.minTouchTarget, minHeight: DS.Metrics.minTouchTarget)

                Text(node.title)
                    .font(DS.Typography.caption.weight(.semibold))
                    .foregroundStyle(node.isUnlocked ? .primary : .secondary)
                    .multilineTextAlignment(.center)
                    .frame(maxWidth: 160)
                    .padding(.top, node.bestScore != nil ? 6 : 0)
            }
            .offset(x: xOffset)
        }
        .buttonStyle(.plain)
    }

    private func windingOffset(for index: Int) -> CGFloat {
        switch index % 4 {
        case 0: return 0
        case 1: return -48
        case 2: return -16
        default: return 46
        }
    }

    private func nodeFillColor(for node: LessonNode) -> Color {
        if !node.isUnlocked {
            return DS.Colors.surfaceElevated.opacity(0.6)
        }
        if node.isMastered {
            return DS.Colors.masteryGold.opacity(0.20)
        }
        if node.isPassed {
            return DS.Colors.optimalGreen.opacity(0.18)
        }
        return DS.Colors.accent.opacity(0.20)
    }

    private func nodeBorderColor(for node: LessonNode) -> Color {
        if !node.isUnlocked {
            return DS.Colors.subtleBorder
        }
        if node.isMastered {
            return DS.Colors.masteryGold
        }
        if node.isPassed {
            return DS.Colors.optimalGreen
        }
        return DS.Colors.accent
    }

    private func nodeIcon(for node: LessonNode) -> String {
        if !node.isUnlocked { return "lock.fill" }
        if node.isMastered { return "star.fill" }
        if node.isPassed { return "checkmark" }
        return node.drillType.systemImage
    }

    private func nodeIconColor(for node: LessonNode) -> Color {
        if !node.isUnlocked { return .secondary }
        if node.isMastered { return DS.Colors.masteryGold }
        if node.isPassed { return DS.Colors.optimalGreen }
        return DS.Colors.accent
    }
}
