import SwiftUI

struct ContentView: View {
    @Bindable var model: LedgerAppModel

    private var isSyncing: Bool {
        if case .syncing = model.syncPhase { return true }
        return false
    }

    var body: some View {
        ZStack {
            LedgerWebView(model: model)
                .id(model.autoplayAudio)
                .ignoresSafeArea(edges: model.isFullscreen ? .all : .bottom)

            if model.isPageLoading {
                ProgressView()
                    .progressViewStyle(.circular)
                    .padding(14)
                    .adaptiveGlassRoundedRect(cornerRadius: 16, prominent: true)
                    .allowsHitTesting(false)
            }

            if !model.isFullscreen {
                VStack(spacing: 0) {
                    if model.navPlacement == .top {
                        LedgerNavBar(model: model, onScrollTop: scrollToTop)
                            .padding(.top, model.isNavFloating ? 6 : 0)
                        Spacer()
                    } else {
                        Spacer()
                        LedgerNavBar(model: model, onScrollTop: scrollToTop)
                            .padding(.bottom, model.isNavFloating ? 6 : 0)
                    }
                }
                .transition(.opacity.combined(with: .move(edge: model.navPlacement == .top ? .top : .bottom)))
            } else {
                VStack {
                    HStack {
                        Spacer()
                        ExitFullscreenPill(
                            label: model.t("action_exit_fullscreen"),
                            accent: model.accentPreset.color
                        ) {
                            withAnimation(.spring(response: 0.3, dampingFraction: 0.85)) {
                                model.isFullscreen = false
                            }
                            model.triggerHaptic()
                        }
                        .padding(.trailing, 10)
                        .padding(.top, 4)
                    }
                    Spacer()
                }
                .transition(.opacity)
            }

            if case .syncing(let step, let progress) = model.syncPhase {
                syncOverlayCard(step: step, progress: progress)
                    .transition(.scale(scale: 0.94).combined(with: .opacity))
            }

            if let toast = model.toastMessage {
                VStack {
                    toastBanner(toast)
                        .padding(.top, model.isFullscreen ? 52 : (model.navPlacement == .top ? 88 : 12))
                    Spacer()
                }
                .transition(.move(edge: .top).combined(with: .opacity))
                .allowsHitTesting(false)
            }
        }
        .animation(.spring(response: 0.32, dampingFraction: 0.84), value: model.isFullscreen)
        .animation(.spring(response: 0.3, dampingFraction: 0.86), value: model.toastMessage)
        .animation(.easeInOut(duration: 0.22), value: isSyncing)
        .sheet(isPresented: $model.showSettings) {
            SettingsView(model: model)
                .tint(model.accentPreset.color)
                .preferredColorScheme(model.appearance.colorScheme)
        }
        .sheet(isPresented: $model.showSnapshots) {
            SnapshotsSheet(model: model)
                .tint(model.accentPreset.color)
                .preferredColorScheme(model.appearance.colorScheme)
        }
        .sensoryFeedback(.selection, trigger: model.hapticTrigger)
        .preferredColorScheme(model.appearance.colorScheme)
        .tint(model.accentPreset.color)
        .statusBarHidden(model.isFullscreen)
    }

    private func scrollToTop() {
        model.evaluateJS("window.scrollTo({top: 0, behavior: 'smooth'});")
    }

    private func syncOverlayCard(step: String, progress: Double) -> some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack {
                Label(model.t("title_syncing"), systemImage: "arrow.triangle.2.circlepath")
                    .font(.subheadline.weight(.semibold))
                Spacer()
                Button {
                    model.cancelSync()
                } label: {
                    Image(systemName: "xmark")
                        .font(.caption.weight(.bold))
                        .foregroundStyle(.secondary)
                        .frame(width: 28, height: 28)
                        .background(Color.secondary.opacity(0.16), in: Circle())
                        .frame(width: 44, height: 44)
                        .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .accessibilityLabel(model.t("action_cancel"))
            }

            ProgressView(value: min(max(progress, 0.02), 1.0))
                .tint(model.accentPreset.color)

            HStack {
                Text(step)
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .lineLimit(1)
                Spacer()
                Text("\(Int(progress * 100))%")
                    .font(.caption.monospacedDigit().weight(.semibold))
                    .foregroundStyle(model.accentPreset.color)
            }
        }
        .padding(.horizontal, 18)
        .padding(.vertical, 14)
        .frame(maxWidth: 320)
        .adaptiveGlassRoundedRect(cornerRadius: 22, prominent: true)
        .padding(.horizontal, 24)
    }

    private func toastBanner(_ message: String) -> some View {
        Text(message)
            .font(.subheadline.weight(.medium))
            .foregroundStyle(.primary)
            .padding(.horizontal, 16)
            .padding(.vertical, 10)
            .adaptiveGlassCapsule(prominent: true)
            .padding(.horizontal, 20)
    }
}
