import SwiftUI

struct SettingsView: View {
    @Bindable var model: LedgerAppModel
    @Environment(\.dismiss) private var dismiss
    @State private var deepLxDraft = ""
    @State private var showClearWebConfirm = false
    @State private var showClearTransConfirm = false
    @State private var showFileImporter = false

    var body: some View {
        NavigationStack {
            Form {
                webLoadingSection
                navigationSection
                translationSection
                originSection
                appearanceAndIconSection
                backupAndCacheSection
                aboutSection
            }
            .formStyle(.grouped)
            .navigationTitle(model.t("title_settings"))
            .navigationBarTitleDisplayMode(.large)
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button(model.t("action_done")) { dismiss() }
                        .fontWeight(.semibold)
                }
            }
            .onAppear {
                deepLxDraft = model.customDeepLxUrl
                model.refreshStats()
                model.refreshGlossary()
            }
            .confirmationDialog(
                model.t("confirm_clear_web_title"),
                isPresented: $showClearWebConfirm,
                titleVisibility: .visible
            ) {
                Button(model.t("action_clear_all"), role: .destructive) {
                    model.clearWebCache()
                }
                Button(model.t("action_cancel"), role: .cancel) {}
            } message: {
                Text(model.t("confirm_clear_web_msg"))
            }
            .confirmationDialog(
                model.t("confirm_clear_trans_title"),
                isPresented: $showClearTransConfirm,
                titleVisibility: .visible
            ) {
                Button(model.t("action_clear"), role: .destructive) {
                    model.clearTranslationCache()
                }
                Button(model.t("action_cancel"), role: .cancel) {}
            } message: {
                Text(model.t("confirm_clear_trans_msg"))
            }
            .fileImporter(
                isPresented: $showFileImporter,
                allowedContentTypes: [.json],
                allowsMultipleSelection: false
            ) { result in
                if case .success(let urls) = result, let url = urls.first {
                    model.handleImportURL(url)
                }
            }
            .fileExporter(
                isPresented: $model.isPresentingExporter,
                document: model.exportDocument,
                contentType: .json,
                defaultFilename: LedgerBackupPayload.suggestedFileName()
            ) { result in
                switch result {
                case .success:
                    model.showToast(model.t("msg_backup_exported"))
                    model.triggerHaptic()
                case .failure:
                    model.showToast(model.t("msg_backup_failed"))
                }
            }
            .alert(
                model.t("confirm_import_title"),
                isPresented: Binding(
                    get: { model.pendingImportBackup != nil },
                    set: { if !$0 { model.pendingImportBackup = nil } }
                )
            ) {
                Button(model.t("action_cancel"), role: .cancel) {
                    model.pendingImportBackup = nil
                }
                Button(model.t("action_restore")) {
                    model.confirmImportBackup()
                }
            } message: {
                if let backup = model.pendingImportBackup {
                    Text(
                        model.t(
                            "confirm_import_msg",
                            backup.formattedDate,
                            backup.localStorage.count,
                            backup.customGlossary.count
                        )
                    )
                }
            }
        }
    }

    // MARK: - 1. Web Loading

    private var webLoadingSection: some View {
        Section {
            Picker(model.t("label_web_load_mode"), selection: Binding(
                get: { model.webLoadMode },
                set: { model.setWebLoadMode($0) }
            )) {
                Text(model.t("mode_local_snapshot")).tag(WebLoadMode.localSnapshot)
                Text(model.t("mode_live_online")).tag(WebLoadMode.liveOnline)
            }
            .pickerStyle(.segmented)

            Toggle(model.t("label_auto_sync"), isOn: Binding(
                get: { model.autoSyncOnLaunch },
                set: { model.setAutoSyncOnLaunch($0) }
            ))
        } header: {
            Text(model.t("sec_web_loading"))
        } footer: {
            Text(model.webLoadMode == .localSnapshot ? model.t("desc_local_snapshot") : model.t("desc_live_online"))
        }
    }

    // MARK: - 2. Navigation

    private var navigationSection: some View {
        Section(model.t("sec_navigation")) {
            Picker(model.t("label_nav_position"), selection: Binding(
                get: { model.navPlacement },
                set: { model.setNavPlacement($0) }
            )) {
                Text(model.t("nav_pos_top")).tag(NavPlacement.top)
                Text(model.t("nav_pos_bottom")).tag(NavPlacement.bottom)
            }
            .pickerStyle(.segmented)

            Toggle(model.t("label_nav_floating"), isOn: Binding(
                get: { model.isNavFloating },
                set: { model.setNavFloating($0) }
            ))
        }
    }

    // MARK: - 3. Language & Translation

    private var translationSection: some View {
        Section {
            Picker(model.t("label_language"), selection: Binding(
                get: { model.language },
                set: { model.setLanguage($0) }
            )) {
                ForEach(AppLanguage.allCases) { lang in
                    Text(lang.nativeLabel).tag(lang)
                }
            }

            Toggle(model.t("label_enable_translation"), isOn: Binding(
                get: { model.isTranslationEnabled },
                set: { model.setTranslationEnabled($0) }
            ))

            if model.isTranslationEnabled {
                Picker(model.t("label_bilingual_mode"), selection: Binding(
                    get: { model.bilingualMode },
                    set: { model.setBilingualMode($0) }
                )) {
                    Text(model.t("mode_direct_trans")).tag(BilingualMode.direct)
                    Text(model.t("mode_bilingual_dual")).tag(BilingualMode.dual)
                }

                NavigationLink {
                    GlossarySheet(model: model)
                } label: {
                    HStack {
                        Label(model.t("title_glossary"), systemImage: "character.book.closed")
                        Spacer()
                        Text("\(model.customGlossary.count)")
                            .foregroundStyle(.secondary)
                    }
                }

                Button {
                    model.probeEngines()
                } label: {
                    HStack {
                        Label(model.t("action_probe_engines"), systemImage: "speedometer")
                        Spacer()
                        if model.isProbingEngines {
                            ProgressView()
                        }
                    }
                }
                .disabled(model.isProbingEngines)

                ForEach(TranslationEngine.allCases) { engine in
                    engineRow(engine)
                }

                if model.translationEngine == .deepLX {
                    VStack(alignment: .leading, spacing: 8) {
                        TextField(model.t("placeholder_deeplx_url"), text: $deepLxDraft)
                            .keyboardType(.URL)
                            .textInputAutocapitalization(.never)
                            .autocorrectionDisabled()
                        Button(model.t("action_save_deeplx")) {
                            model.saveDeepLxUrl(deepLxDraft)
                        }
                        .buttonStyle(.bordered)
                        .tint(model.accentPreset.color)
                    }
                    .padding(.vertical, 4)
                }
            }
        } header: {
            Text(model.t("sec_translation"))
        } footer: {
            Text(model.t("desc_translation_priority"))
        }
    }

    private func engineRow(_ engine: TranslationEngine) -> some View {
        let isSelected = model.translationEngine == engine
        let probe = model.engineProbes[engine]
        return Button {
            model.setTranslationEngine(engine)
        } label: {
            HStack(spacing: 10) {
                Image(systemName: isSelected ? "checkmark.circle.fill" : "circle")
                    .foregroundStyle(isSelected ? model.accentPreset.color : .secondary.opacity(0.6))
                Text(engineTitle(engine))
                    .foregroundStyle(.primary)
                Spacer()
                if let probe {
                    latencyBadge(reachable: probe.reachable, ms: probe.latencyMs)
                }
            }
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
    }

    private func engineTitle(_ engine: TranslationEngine) -> String {
        switch engine {
        case .auto: return model.t("engine_auto")
        case .builtin: return model.t("engine_builtin")
        case .google: return model.t("engine_google")
        case .youdao: return model.t("engine_youdao")
        case .myMemory: return model.t("engine_mymemory")
        case .deepLX: return model.t("engine_deeplx")
        case .off: return model.t("engine_off")
        }
    }

    private func latencyBadge(reachable: Bool, ms: Int) -> some View {
        Text(reachable ? "\(ms) ms" : model.t("status_unreachable"))
            .font(.caption2.monospacedDigit().weight(.semibold))
            .foregroundStyle(reachable ? (ms < 800 ? Color.green : Color.orange) : Color.red)
            .padding(.horizontal, 8)
            .padding(.vertical, 3)
            .background(
                (reachable ? (ms < 800 ? Color.green : Color.orange) : Color.red).opacity(0.14),
                in: Capsule()
            )
    }

    // MARK: - 4. Origin & Mirror

    private var originSection: some View {
        Section {
            Picker(model.t("label_source_mode"), selection: Binding(
                get: { model.webSourceMode },
                set: { model.setWebSourceMode($0) }
            )) {
                Text(model.t("source_auto")).tag(WebSourceMode.auto)
                Text(model.t("source_primary")).tag(WebSourceMode.primaryVercel)
                Text(model.t("source_mirror")).tag(WebSourceMode.chinaMirror)
            }

            ForEach(model.originProbes) { probe in
                HStack {
                    VStack(alignment: .leading, spacing: 2) {
                        Text(probe.host)
                            .font(.subheadline.weight(.medium))
                        Text("HTTP \(probe.httpCode)")
                            .font(.caption2)
                            .foregroundStyle(.secondary)
                    }
                    Spacer()
                    latencyBadge(reachable: probe.reachable, ms: probe.latencyMs)
                }
            }

            Button {
                model.probeOrigins()
            } label: {
                HStack {
                    Label(model.t("action_probe_origins"), systemImage: "network")
                    Spacer()
                    if model.isProbingOrigins {
                        ProgressView()
                    }
                }
            }
            .disabled(model.isProbingOrigins)

            updateStatusRow
        } header: {
            Text(model.t("sec_origin"))
        }
    }

    @ViewBuilder
    private var updateStatusRow: some View {
        switch model.updateCheckState {
        case .idle:
            Button {
                model.checkForUpdate()
            } label: {
                Label(model.t("action_check_update"), systemImage: "arrow.down.circle")
            }
        case .checking:
            HStack {
                Label(model.t("status_checking_update"), systemImage: "arrow.down.circle")
                Spacer()
                ProgressView()
            }
        case .upToDate(_, let buildId):
            HStack {
                Label(model.t("status_up_to_date"), systemImage: "checkmark.seal.fill")
                    .foregroundStyle(.green)
                Spacer()
                Text(buildId.prefix(8))
                    .font(.caption.monospaced())
                    .foregroundStyle(.secondary)
            }
            Button(model.t("action_check_update")) {
                model.checkForUpdate()
            }
        case .updateAvailable(_, let remoteBuildId):
            VStack(alignment: .leading, spacing: 6) {
                Label(model.t("status_update_available", String(remoteBuildId.prefix(8))), systemImage: "sparkles")
                    .foregroundStyle(model.accentPreset.color)
                    .font(.subheadline.weight(.semibold))
                Button {
                    dismiss()
                    model.syncNow()
                } label: {
                    Text(model.t("action_sync_update"))
                        .frame(maxWidth: .infinity)
                }
                .buttonStyle(.borderedProminent)
                .tint(model.accentPreset.color)
            }
            .padding(.vertical, 2)
        case .error(let msg):
            VStack(alignment: .leading, spacing: 4) {
                Label(msg, systemImage: "exclamationmark.triangle.fill")
                    .foregroundStyle(.orange)
                    .font(.footnote)
                Button(model.t("action_retry")) {
                    model.checkForUpdate()
                }
            }
        }
    }

    // MARK: - 5. Appearance & iOS 26 Glass Icons

    private var appearanceAndIconSection: some View {
        Section {
            Picker(model.t("label_appearance"), selection: Binding(
                get: { model.appearance },
                set: { model.setAppearance($0) }
            )) {
                Text(model.t("appearance_system")).tag(AppAppearance.system)
                Text(model.t("appearance_light")).tag(AppAppearance.light)
                Text(model.t("appearance_dark")).tag(AppAppearance.dark)
            }
            .pickerStyle(.segmented)

            VStack(alignment: .leading, spacing: 10) {
                Text(model.t("label_accent_tint"))
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
                ScrollView(.horizontal, showsIndicators: false) {
                    HStack(spacing: 12) {
                        ForEach(AccentPreset.allCases) { preset in
                            let selected = model.accentPreset == preset
                            Button {
                                model.setAccentPreset(preset)
                            } label: {
                                VStack(spacing: 4) {
                                    ZStack {
                                        Circle()
                                            .fill(preset.color)
                                            .frame(width: 34, height: 34)
                                        if selected {
                                            Image(systemName: "checkmark")
                                                .font(.caption.weight(.bold))
                                                .foregroundStyle(.white)
                                        }
                                    }
                                    .frame(width: 44, height: 44)
                                    .overlay {
                                        if selected {
                                            Circle()
                                                .strokeBorder(preset.color.opacity(0.45), lineWidth: 2)
                                        }
                                    }
                                    Text(preset.title(for: model.language))
                                        .font(.caption2)
                                        .foregroundStyle(selected ? .primary : .secondary)
                                }
                            }
                            .buttonStyle(.plain)
                            .accessibilityLabel(preset.title(for: model.language))
                        }
                    }
                    .padding(.vertical, 2)
                }
            }

            VStack(alignment: .leading, spacing: 10) {
                HStack {
                    Text(model.t("label_app_icon"))
                        .font(.subheadline)
                        .foregroundStyle(.secondary)
                    Spacer()
                    Text("iOS 26")
                        .font(.caption2.weight(.semibold))
                        .foregroundStyle(model.accentPreset.color)
                        .padding(.horizontal, 6)
                        .padding(.vertical, 2)
                        .background(model.accentPreset.color.opacity(0.14), in: Capsule())
                }

                LazyVGrid(columns: [GridItem(.flexible()), GridItem(.flexible())], spacing: 10) {
                    ForEach(LedgerAppIcon.allCases) { icon in
                        let selected = model.selectedIcon == icon
                        Button {
                            model.setAppIcon(icon)
                        } label: {
                            HStack(spacing: 10) {
                                ZStack {
                                    RoundedRectangle(cornerRadius: 11, style: .continuous)
                                        .fill(
                                            LinearGradient(
                                                colors: icon.previewGradient,
                                                startPoint: .topLeading,
                                                endPoint: .bottomTrailing
                                            )
                                        )
                                        .frame(width: 42, height: 42)
                                        .overlay {
                                            RoundedRectangle(cornerRadius: 11, style: .continuous)
                                                .strokeBorder(
                                                    Color.white.opacity(0.35),
                                                    lineWidth: 0.75
                                                )
                                        }
                                    Image(systemName: "safari.fill")
                                        .font(.system(size: 20))
                                        .foregroundStyle(icon.previewSymbolColor)
                                        .shadow(color: .black.opacity(0.25), radius: 2, y: 1)
                                }

                                VStack(alignment: .leading, spacing: 2) {
                                    Text(icon.displayName(for: model.language))
                                        .font(.caption.weight(.semibold))
                                        .foregroundStyle(.primary)
                                        .lineLimit(1)
                                        .minimumScaleFactor(0.85)
                                    Text(selected ? model.t("status_selected") : model.t("icon_style_glass"))
                                        .font(.caption2)
                                        .foregroundStyle(selected ? model.accentPreset.color : .secondary)
                                }
                                Spacer(minLength: 0)
                            }
                            .padding(8)
                            .background(
                                RoundedRectangle(cornerRadius: 14, style: .continuous)
                                    .fill(selected ? model.accentPreset.color.opacity(0.12) : Color.secondary.opacity(0.08))
                            )
                            .overlay {
                                RoundedRectangle(cornerRadius: 14, style: .continuous)
                                    .strokeBorder(
                                        selected ? model.accentPreset.color : Color.clear,
                                        lineWidth: 1.5
                                    )
                            }
                            .contentShape(RoundedRectangle(cornerRadius: 14, style: .continuous))
                        }
                        .buttonStyle(.plain)
                        .accessibilityLabel(icon.displayName(for: model.language))
                    }
                }
            }
            .padding(.vertical, 4)
        } header: {
            Text(model.t("sec_appearance"))
        } footer: {
            Text(model.t("desc_icon_ios26"))
        }
    }

    // MARK: - 6. Backup & Cache

    private var backupAndCacheSection: some View {
        Section {
            Button {
                model.prepareBackupExport(openFilePicker: true)
            } label: {
                Label(model.t("action_export_backup"), systemImage: "square.and.arrow.up")
            }

            if let shareURL = model.exportShareURL {
                ShareLink(item: shareURL) {
                    Label(model.t("action_share_backup"), systemImage: "paperplane")
                }
            } else {
                Button {
                    model.prepareBackupExport(openFilePicker: false)
                } label: {
                    Label(model.t("action_prepare_share"), systemImage: "doc.badge.arrow.up")
                }
            }

            Button {
                showFileImporter = true
            } label: {
                Label(model.t("action_import_backup"), systemImage: "square.and.arrow.down")
            }

            LabeledContent(model.t("label_web_cache"), value: model.cacheSizeFormatted)

            Button(role: .destructive) {
                showClearWebConfirm = true
            } label: {
                Label(model.t("action_clear_web_cache"), systemImage: "trash")
            }

            LabeledContent(
                model.t("label_trans_cache"),
                value: "\(model.translationCacheCount) · \(model.translationCacheSizeFormatted)"
            )

            Button(role: .destructive) {
                showClearTransConfirm = true
            } label: {
                Label(model.t("action_clear_trans_cache"), systemImage: "eraser")
            }

            Toggle(model.t("label_autoplay_audio"), isOn: Binding(
                get: { model.autoplayAudio },
                set: { model.setAutoplayAudio($0) }
            ))
        } header: {
            Text(model.t("sec_backup_cache"))
        } footer: {
            Text(model.t("desc_backup_cross_platform"))
        }
    }

    // MARK: - 7. About

    private var aboutSection: some View {
        Section(model.t("sec_about")) {
            LabeledContent(
                model.t("label_app_version"),
                value: "\(Bundle.main.infoDictionary?["CFBundleShortVersionString"] as? String ?? "1.2.0") (iOS)"
            )
            LabeledContent(
                model.t("label_visual_engine"),
                value: GlassPlatformInfo.isLiquidGlassAvailable ? model.t("engine_liquid_glass") : model.t("engine_frosted_glass")
            )
            LabeledContent(
                model.t("label_active_origin"),
                value: URL(string: model.activeBaseURL)?.host ?? LedgerCacheService.primaryHost
            )
        }
    }
}
