import SwiftUI

struct GlossarySheet: View {
    @Bindable var model: LedgerAppModel
    @State private var searchText = ""
    @State private var sourceInput = ""
    @State private var targetInput = ""
    @State private var isEditingExisting = false

    private var filteredEntries: [(source: String, target: String)] {
        let sorted = model.customGlossary.sorted { $0.key.localizedCaseInsensitiveCompare($1.key) == .orderedAscending }
        let query = searchText.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !query.isEmpty else {
            return sorted.map { ($0.key, $0.value) }
        }
        return sorted
            .filter { $0.key.localizedCaseInsensitiveContains(query) || $0.value.localizedCaseInsensitiveContains(query) }
            .map { ($0.key, $0.value) }
    }

    var body: some View {
        List {
            Section {
                TextField(model.t("glossary_source_placeholder"), text: $sourceInput)
                    .textInputAutocapitalization(.never)
                    .autocorrectionDisabled()
                TextField(model.t("glossary_target_placeholder"), text: $targetInput)
                HStack {
                    if isEditingExisting {
                        Button(model.t("action_cancel"), role: .cancel) {
                            sourceInput = ""
                            targetInput = ""
                            isEditingExisting = false
                        }
                    }
                    Spacer()
                    Button(isEditingExisting ? model.t("action_update") : model.t("action_add")) {
                        let s = sourceInput.trimmingCharacters(in: .whitespacesAndNewlines)
                        let t = targetInput.trimmingCharacters(in: .whitespacesAndNewlines)
                        guard !s.isEmpty, !t.isEmpty else { return }
                        model.saveGlossaryEntry(source: s, target: t)
                        sourceInput = ""
                        targetInput = ""
                        isEditingExisting = false
                    }
                    .buttonStyle(.borderedProminent)
                    .tint(model.accentPreset.color)
                    .disabled(
                        sourceInput.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty ||
                        targetInput.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
                    )
                }
            } header: {
                Text(model.t("glossary_add_header"))
            } footer: {
                Text(model.t("glossary_priority_note"))
            }

            Section(model.t("glossary_entries_header", filteredEntries.count)) {
                if filteredEntries.isEmpty {
                    ContentUnavailableView(
                        model.t("glossary_empty_title"),
                        systemImage: "text.book.closed",
                        description: Text(model.t("glossary_empty_desc"))
                    )
                    .listRowBackground(Color.clear)
                } else {
                    ForEach(filteredEntries, id: \.source) { entry in
                        Button {
                            sourceInput = entry.source
                            targetInput = entry.target
                            isEditingExisting = true
                        } label: {
                            VStack(alignment: .leading, spacing: 2) {
                                Text(entry.source)
                                    .font(.subheadline.weight(.medium))
                                    .foregroundStyle(.secondary)
                                Text(entry.target)
                                    .font(.body.weight(.semibold))
                                    .foregroundStyle(.primary)
                            }
                            .frame(maxWidth: .infinity, alignment: .leading)
                            .contentShape(Rectangle())
                        }
                        .buttonStyle(.plain)
                        .swipeActions(edge: .trailing, allowsFullSwipe: true) {
                            Button(role: .destructive) {
                                model.deleteGlossaryEntry(source: entry.source)
                            } label: {
                                Label(model.t("action_delete"), systemImage: "trash")
                            }
                        }
                    }
                }
            }
        }
        .listStyle(.insetGrouped)
        .navigationTitle(model.t("title_glossary"))
        .navigationBarTitleDisplayMode(.inline)
        .searchable(text: $searchText, prompt: model.t("glossary_search_placeholder"))
        .onAppear {
            model.refreshGlossary()
        }
    }
}
