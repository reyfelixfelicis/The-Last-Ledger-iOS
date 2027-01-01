import SwiftUI

struct LedgerNavBar: View {
    @Bindable var model: LedgerAppModel
    var onScrollTop: () -> Void
    @Namespace private var navNamespace
    @State private var dragOffsetY: CGFloat = 0

    private var isSyncing: Bool {
        if case .syncing = model.syncPhase { return true }
        return false
    }

    private var activeTab: NavTab {
        if model.showSettings { return .settings }
        if model.showSnapshots { return .snapshots }
        return .reader
    }

    var body: some View {
        AdaptiveGlassContainer(spacing: 10) {
            VStack(spacing: 8) {
                if model.navPlacement == .bottom, let status = model.translationStatus, !status.isEmpty {
                    translationStatusChip(status)
                        .transition(.move(edge: .bottom).combined(with: .opacity))
                }

                if model.isNavFloating {
                    barContent
                        .padding(.horizontal, 10)
                        .padding(.vertical, 6)
                        .adaptiveGlassCapsule(interactive: true, prominent: true)
                        .padding(.horizontal, 16)
                        .offset(y: dragOffsetY)
                        .gesture(floatingDragGesture)
                } else {
                    barContent
                        .padding(.horizontal, 12)
                        .padding(.vertical, 6)
                        .frame(maxWidth: .infinity)
                        .background(.regularMaterial)
                        .overlay(alignment: model.navPlacement == .top ? .bottom : .top) {
                            Divider()
                        }
                }

                if model.navPlacement == .top, let status = model.translationStatus, !status.isEmpty {
                    translationStatusChip(status)
                        .transition(.move(edge: .top).combined(with: .opacity))
                }
            }
        }
        .animation(.spring(response: 0.34, dampingFraction: 0.82), value: model.translationStatus)
        .animation(.spring(response: 0.34, dampingFraction: 0.82), value: model.isNavFloating)
        .animation(.spring(response: 0.34, dampingFraction: 0.82), value: model.navPlacement)
    }

    private var floatingDragGesture: some Gesture {
        DragGesture(minimumDistance: 12)
            .onChanged { value in
                dragOffsetY = max(-60, min(60, value.translation.height))
            }
            .onEnded { value in
                let shouldFlipToTop = model.navPlacement == .bottom && value.translation.height < -44
                let shouldFlipToBottom = model.navPlacement == .top && value.translation.height > 44
                withAnimation(.spring(response: 0.35, dampingFraction: 0.82)) {
                    dragOffsetY = 0
                    if shouldFlipToTop {
                        model.setNavPlacement(.top)
                    } else if shouldFlipToBottom {
                        model.setNavPlacement(.bottom)
                    }
                }
            }
    }

    private func translationStatusChip(_ text: String) -> some View {
        HStack(spacing: 6) {
            Image(systemName: "translate")
                .font(.caption2.weight(.semibold))
                .foregroundStyle(model.accentPreset.color)
            Text(text)
                .font(.caption2.weight(.medium))
                .foregroundStyle(.secondary)
                .lineLimit(1)
        }
        .padding(.horizontal, 12)
        .padding(.vertical, 6)
        .adaptiveGlassCapsule(interactive: false)
    }

    private var barContent: some View {
        HStack(spacing: 4) {
            navButton(
                id: NavTab.reader,
                icon: activeTab == .reader ? "book.fill" : "book",
                label: model.t("nav_reader"),
                isActive: activeTab == .reader
            ) {
                model.showSettings = false
                model.showSnapshots = false
                onScrollTop()
                model.triggerHaptic()
            }

            navButton(
                id: NavTab.snapshots,
                icon: activeTab == .snapshots ? "clock.arrow.circlepath" : "clock",
                label: model.t("nav_snapshots"),
                isActive: activeTab == .snapshots
            ) {
                model.refreshSnapshots()
                model.showSnapshots = true
                model.triggerHaptic()
            }

            syncButton

            navButton(
                id: NavTab.settings,
                icon: activeTab == .settings ? "gearshape.fill" : "gearshape",
                label: model.t("nav_settings"),
                isActive: activeTab == .settings
            ) {
                model.refreshStats()
                model.refreshGlossary()
                model.showSettings = true
                model.triggerHaptic()
            }

            fullscreenButton
        }
    }

    private func navButton(
        id: NavTab,
        icon: String,
        label: String,
        isActive: Bool,
        action: @escaping () -> Void
    ) -> some View {
        Button(action: action) {
            ZStack {
                if isActive {
                    Capsule()
                        .fill(model.accentPreset.color.opacity(0.18))
                        .adaptiveGlassID("active_nav_pill", in: navNamespace)
                }
                VStack(spacing: 2) {
                    Image(systemName: icon)
                        .font(.system(size: 17, weight: isActive ? .semibold : .regular))
                        .symbolRenderingMode(.hierarchical)
                    Text(label)
                        .font(.system(size: 10, weight: isActive ? .semibold : .medium))
                        .lineLimit(1)
                        .minimumScaleFactor(0.8)
                }
                .foregroundStyle(isActive ? model.accentPreset.color : .primary.opacity(0.78))
                .padding(.vertical, 6)
                .frame(maxWidth: .infinity)
            }
            .frame(minHeight: 44)
            .contentShape(Capsule())
        }
        .buttonStyle(.plain)
        .accessibilityLabel(label)
    }

    private var syncButton: some View {
        Button {
            if isSyncing {
                model.cancelSync()
            } else {
                model.syncNow()
            }
        } label: {
            VStack(spacing: 2) {
                ZStack(alignment: .topTrailing) {
                    Image(systemName: "arrow.triangle.2.circlepath")
                        .font(.system(size: 17, weight: .regular))
                        .symbolEffect(.rotate, options: .repeating, isActive: isSyncing)
                    Circle()
                        .fill(model.isOnline ? Color.green : Color.orange)
                        .frame(width: 7, height: 7)
                        .offset(x: 4, y: -2)
                }
                Text(model.t("nav_sync"))
                    .font(.system(size: 10, weight: .medium))
                    .lineLimit(1)
                    .minimumScaleFactor(0.8)
            }
            .foregroundStyle(isSyncing ? model.accentPreset.color : .primary.opacity(0.78))
            .padding(.vertical, 6)
            .frame(maxWidth: .infinity, minHeight: 44)
            .contentShape(Capsule())
        }
        .buttonStyle(.plain)
        .accessibilityLabel(isSyncing ? model.t("action_cancel") : model.t("nav_sync"))
    }

    private var fullscreenButton: some View {
        Button {
            withAnimation(.spring(response: 0.3, dampingFraction: 0.85)) {
                model.isFullscreen = true
            }
            model.triggerHaptic()
        } label: {
            VStack(spacing: 2) {
                Image(systemName: "arrow.up.left.and.arrow.down.right")
                    .font(.system(size: 16, weight: .regular))
                Text(model.t("nav_fullscreen"))
                    .font(.system(size: 10, weight: .medium))
                    .lineLimit(1)
                    .minimumScaleFactor(0.8)
            }
            .foregroundStyle(.primary.opacity(0.78))
            .padding(.vertical, 6)
            .frame(maxWidth: .infinity, minHeight: 44)
            .contentShape(Capsule())
        }
        .buttonStyle(.plain)
        .accessibilityLabel(model.t("nav_fullscreen"))
    }

    private enum NavTab: String, Hashable, Sendable {
        case reader
        case snapshots
        case settings
    }
}

struct ExitFullscreenPill: View {
    let label: String
    let accent: Color
    let onExit: () -> Void

    var body: some View {
        Button(action: onExit) {
            HStack(spacing: 5) {
                Image(systemName: "arrow.down.right.and.arrow.up.left")
                    .font(.system(size: 11, weight: .semibold))
                Text(label)
                    .font(.system(size: 11, weight: .semibold))
            }
            .foregroundStyle(.primary)
            .padding(.horizontal, 12)
            .frame(height: 28)
            .adaptiveGlassCapsule(tint: accent.opacity(0.35), interactive: true)
            .frame(minWidth: 48, minHeight: 48)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel(label)
    }
}
