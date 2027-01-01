import SwiftUI

struct SnapshotsSheet: View {
    @Bindable var model: LedgerAppModel
    @Environment(\.dismiss) private var dismiss
    @State private var newLabel = ""
    @State private var showCreateAlert = false

    private var activeID: String {
        model.activeSnapshotId ?? SnapshotStore.baselineID
    }

    var body: some View {
        NavigationStack {
            List {
                Section {
                    Button {
                        newLabel = ""
                        showCreateAlert = true
                    } label: {
                        Label(model.t("snapshot_create"), systemImage: "plus.circle.fill")
                            .fontWeight(.medium)
                    }
                    .tint(model.accentPreset.color)
                } footer: {
                    Text(model.t("snapshot_desc"))
                }

                Section(model.t("snapshot_saved_section")) {
                    ForEach(model.snapshots) { snapshot in
                        let isActive = snapshot.id == activeID
                        Button {
                            model.activateSnapshot(snapshot.id)
                            dismiss()
                        } label: {
                            HStack(spacing: 12) {
                                Image(systemName: snapshot.isBaseline ? "shield.lefthalf.filled" : "clock.badge.checkmark")
                                    .font(.title3)
                                    .foregroundStyle(isActive ? model.accentPreset.color : .secondary)
                                    .frame(width: 28)

                                VStack(alignment: .leading, spacing: 3) {
                                    HStack(spacing: 6) {
                                        Text(snapshot.label)
                                            .font(.body.weight(isActive ? .semibold : .regular))
                                            .foregroundStyle(.primary)
                                            .lineLimit(1)
                                        if snapshot.isBaseline {
                                            Text(model.t("snapshot_baseline_badge"))
                                                .font(.caption2.weight(.semibold))
                                                .foregroundStyle(model.accentPreset.color)
                                                .padding(.horizontal, 6)
                                                .padding(.vertical, 2)
                                                .background(model.accentPreset.color.opacity(0.14), in: Capsule())
                                        }
                                    }
                                    Text("\(snapshot.formattedDate) · \(snapshot.fileCount) · \(LedgerCacheService.formatBytes(snapshot.sizeBytes))")
                                        .font(.caption)
                                        .foregroundStyle(.secondary)
                                }

                                Spacer()

                                if isActive {
                                    Image(systemName: "checkmark.circle.fill")
                                        .foregroundStyle(model.accentPreset.color)
                                        .font(.body.weight(.semibold))
                                }
                            }
                            .contentShape(Rectangle())
                        }
                        .buttonStyle(.plain)
                        .swipeActions(edge: .trailing, allowsFullSwipe: true) {
                            if !snapshot.isBaseline {
                                Button(role: .destructive) {
                                    model.deleteSnapshot(snapshot.id)
                                } label: {
                                    Label(model.t("action_delete"), systemImage: "trash")
                                }
                            }
                        }
                    }
                }
            }
            .listStyle(.insetGrouped)
            .navigationTitle(model.t("title_snapshots"))
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button(model.t("action_done")) { dismiss() }
                }
            }
            .alert(model.t("snapshot_create_title"), isPresented: $showCreateAlert) {
                TextField(model.t("snapshot_name_placeholder"), text: $newLabel)
                Button(model.t("action_cancel"), role: .cancel) {}
                Button(model.t("action_save")) {
                    let trimmed = newLabel.trimmingCharacters(in: .whitespacesAndNewlines)
                    model.createSnapshot(label: trimmed.isEmpty ? model.t("snapshot_default_name") : trimmed)
                }
            } message: {
                Text(model.t("snapshot_create_msg"))
            }
        }
        .presentationDetents([.medium, .large])
        .presentationDragIndicator(.visible)
    }
}
