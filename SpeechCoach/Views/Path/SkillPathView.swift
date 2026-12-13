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
    @State private var selectionHapticCount = 0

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
            .background(AtmosphericBackground())
            .navigationTitle("Skill Path")
            .hapticSelection(trigger: selectionHapticCount)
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
                    .singleLinePill()
            }
            .padding(.horizontal, DS.Spacing.md)
            .frame(minHeight: DS.Metrics.minTouchTarget)
            .glassCapsule()

            HStack(spacing: 6) {
                Image(systemName: "sparkles")
                    .foregroundStyle(DS.Colors.masteryGold)
                Text("\(profile?.totalXP ?? 0) XP")
                    .font(DS.Typography.hudTimer)
                    .singleLinePill()
            }
            .padding(.horizontal, DS.Spacing.md)
            .frame(minHeight: DS.Metrics.minTouchTarget)
            .glassCapsule()

            Spacer(minLength: 4)

            if let track = profile?.selectedTrack {
                Label(track.shortTitle, systemImage: track.systemImage)
                    .font(DS.Typography.caption.weight(.semibold))
                    .foregroundStyle(DS.Colors.cobalt)
                    .singleLinePill()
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
                        selectionHapticCount += 1
                        selectedDrill = DrillLaunchRequest(warmUp: warmUp)
                    } label: {
                        VStack(spacing: DS.Spacing.sm) {
                            ZStack {
                                Circle()
                                    .fill(
                                        RadialGradient(
                                            colors: [warmUp.tint.opacity(0.30), warmUp.tint.opacity(0.08)],
                                            center: .center,
                                            startRadius: 4,
                                            endRadius: 34
                                        )
                                    )
                                    .frame(width: 64, height: 64)
                                Circle()
                                    .strokeBorder(
                                        LinearGradient(
                                            colors: [warmUp.tint.opacity(0.85), warmUp.tint.opacity(0.28)],
                                            startPoint: .top,
                                            endPoint: .bottom
                                        ),
                                        lineWidth: 2
                                    )
                                    .frame(width: 64, height: 64)
                                Image(systemName: warmUp.systemImage)
                                    .font(.title2.weight(.semibold))
                                    .foregroundStyle(warmUp.tint)
                            }
                            .shadow(color: warmUp.tint.opacity(0.22), radius: 8, y: 3)

                            Text(warmUp.shortName)
                                .font(DS.Typography.subheadline.weight(.medium))
                                .foregroundStyle(.primary)
                                .singleLinePill()
                        }
                        .frame(maxWidth: .infinity, minHeight: DS.Metrics.minTouchTarget)
                    }
                    .buttonStyle(TactilePressButtonStyle())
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
                    .font(DS.Typography.eyebrow)
                    .tracking(0.8)
                    .foregroundStyle(DS.Colors.cobalt)
                Spacer()
                Text(focus.weakestMetric.displayName)
                    .font(DS.Typography.pillLabel)
                    .foregroundStyle(DS.Colors.cobalt)
                    .singleLinePill()
                    .padding(.horizontal, DS.Spacing.sm)
                    .padding(.vertical, 5)
                    .glassCapsule()
            }

            Text(focus.title)
                .font(DS.Typography.title2)

            Text(focus.rationale)
                .font(DS.Typography.subheadline)
                .foregroundStyle(.secondary)

            Button {
                selectionHapticCount += 1
                selectedDrill = DrillLaunchRequest(adaptiveFocus: focus)
            } label: {
                HStack(spacing: DS.Spacing.xs) {
                    Image(systemName: "play.fill")
                    Text("Practice Now")
                }
                .font(DS.Typography.headline)
                .foregroundStyle(.white)
                .frame(maxWidth: .infinity, minHeight: 48)
                .primaryCapsuleFill()
            }
            .buttonStyle(TactilePressButtonStyle())
            .padding(.top, DS.Spacing.xs)
        }
        .padding(DS.Spacing.md)
        .glassSurface(tint: DS.Colors.accent)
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

            // Winding Nodes with Connecting Trail
            ZStack {
                windingTrailConnector(nodeCount: nodes.count)

                VStack(spacing: DS.Spacing.lg) {
                    ForEach(Array(nodes.enumerated()), id: \.element.id) { idx, node in
                        let xOffset = windingOffset(for: idx)
                        skillNodeRow(node: node, xOffset: xOffset)
                    }
                }
                .frame(maxWidth: .infinity)
            }
        }
    }

    private func windingTrailConnector(nodeCount: Int) -> some View {
        GeometryReader { geo in
            if nodeCount > 1 {
                let midX = geo.size.width / 2
                let stepY = geo.size.height / CGFloat(nodeCount)
                Path { path in
                    for idx in 0..<(nodeCount - 1) {
                        let start = CGPoint(
                            x: midX + windingOffset(for: idx),
                            y: stepY * (CGFloat(idx) + 0.35)
                        )
                        let end = CGPoint(
                            x: midX + windingOffset(for: idx + 1),
                            y: stepY * (CGFloat(idx + 1) + 0.35)
                        )
                        let controlY = (start.y + end.y) / 2
                        if idx == 0 {
                            path.move(to: start)
                        }
                        path.addCurve(
                            to: end,
                            control1: CGPoint(x: start.x, y: controlY),
                            control2: CGPoint(x: end.x, y: controlY)
                        )
                    }
                }
                .stroke(
                    Color.white.opacity(0.14),
                    style: StrokeStyle(lineWidth: 2.5, lineCap: .round, dash: [5, 7])
                )
            }
        }
        .allowsHitTesting(false)
    }

    private func skillNodeRow(node: LessonNode, xOffset: CGFloat) -> some View {
        let isActiveCurrent = node.isUnlocked && !node.isPassed

        return Button {
            selectionHapticCount += 1
            selectedDrill = DrillLaunchRequest(lesson: node)
        } label: {
            VStack(spacing: DS.Spacing.xs) {
                ZStack {
                    if isActiveCurrent {
                        Circle()
                            .stroke(DS.Colors.cobalt.opacity(0.38), lineWidth: 6)
                            .frame(width: 84, height: 84)
                            .scaleEffect(pulseActiveNode ? 1.08 : 0.96)
                    } else if node.isMastered {
                        Circle()
                            .fill(DS.Colors.masteryGold.opacity(0.16))
                            .frame(width: 84, height: 84)
                            .blur(radius: 4)
                    }

                    Circle()
                        .fill(nodeFillColor(for: node))
                        .frame(width: 72, height: 72)
                        .overlay(
                            Circle()
                                .strokeBorder(nodeBorderStyle(for: node), lineWidth: 3)
                        )
                        .shadow(color: nodeShadowColor(for: node), radius: 8, y: 3)

                    Image(systemName: nodeIcon(for: node))
                        .font(.title2.weight(.semibold))
                        .foregroundStyle(nodeIconColor(for: node))

                    if let best = node.bestScore {
                        Text("\(best)")
                            .font(.caption2.weight(.bold).monospacedDigit())
                            .foregroundStyle(node.isMastered ? Color.black.opacity(0.88) : .white)
                            .singleLinePill()
                            .padding(.horizontal, 8)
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
        .buttonStyle(TactilePressButtonStyle())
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

    private func nodeBorderStyle(for node: LessonNode) -> AnyShapeStyle {
        if !node.isUnlocked {
            return AnyShapeStyle(DS.Colors.subtleBorder)
        }
        if node.isMastered {
            return AnyShapeStyle(DS.Colors.goldGradient)
        }
        if node.isPassed {
            return AnyShapeStyle(DS.Colors.optimalGreen)
        }
        return AnyShapeStyle(DS.Colors.accentGradient)
    }

    private func nodeShadowColor(for node: LessonNode) -> Color {
        if !node.isUnlocked { return .clear }
        if node.isMastered { return DS.Colors.masteryGold.opacity(0.32) }
        if node.isPassed { return DS.Colors.optimalGreen.opacity(0.24) }
        return DS.Colors.accent.opacity(0.32)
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
