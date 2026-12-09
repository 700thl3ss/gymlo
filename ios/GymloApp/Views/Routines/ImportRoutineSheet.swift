import SwiftUI

struct ImportRoutineSheet: View {
    @Environment(AppState.self) private var appState
    @Environment(\.palette) private var palette
    @Environment(\.dismiss) private var dismiss

    var initialCode: String = ""

    @State private var codeInput: String
    @State private var activeShareCode: String = ""
    @State private var preview: SharedRoutinePreview?
    @State private var isLoadingPreview: Bool = false
    @State private var isImporting: Bool = false
    @State private var didImportSuccess: Bool = false
    @State private var errorMessage: String?

    init(initialCode: String = "") {
        self.initialCode = initialCode
        _codeInput = State(initialValue: initialCode)
    }

    private var extractedInputCode: String {
        Self.extractShareCode(from: codeInput)
    }

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 16) {
                    // Input & Preview section
                    VStack(alignment: .leading, spacing: 10) {
                        Text("Share Code or Link")
                            .font(.caption.weight(.semibold))
                            .foregroundStyle(palette.mutedForeground)

                        HStack(spacing: 8) {
                            HStack(spacing: 8) {
                                Image(systemName: "link")
                                    .font(.caption)
                                    .foregroundStyle(palette.mutedForeground)

                                TextField("Paste code or Gymlo share link...", text: $codeInput)
                                    .textInputAutocapitalization(.never)
                                    .autocorrectionDisabled(true)
                                    .font(.subheadline)
                                    .foregroundStyle(palette.foreground)
                                    .onSubmit {
                                        Task { await loadPreview() }
                                    }

                                if !codeInput.isEmpty {
                                    Button {
                                        codeInput = ""
                                        preview = nil
                                        errorMessage = nil
                                        didImportSuccess = false
                                    } label: {
                                        Image(systemName: "xmark.circle.fill")
                                            .font(.subheadline)
                                            .foregroundStyle(palette.mutedForeground)
                                    }
                                    .buttonStyle(.plain)
                                }
                            }
                            .padding(.horizontal, 12)
                            .padding(.vertical, 10)
                            .background(palette.input)
                            .clipShape(RoundedRectangle(cornerRadius: 10, style: .continuous))
                            .overlay(
                                RoundedRectangle(cornerRadius: 10, style: .continuous)
                                    .stroke(palette.border, lineWidth: 1)
                            )

                            Button {
                                Task { await loadPreview() }
                            } label: {
                                Text("Preview")
                                    .font(.subheadline.weight(.semibold))
                                    .foregroundStyle(palette.accentForeground)
                                    .padding(.horizontal, 14)
                                    .padding(.vertical, 10)
                                    .background(
                                        extractedInputCode.isEmpty || isLoadingPreview
                                            ? palette.accent.opacity(0.45)
                                            : palette.accent
                                    )
                                    .clipShape(RoundedRectangle(cornerRadius: 10, style: .continuous))
                            }
                            .buttonStyle(.plain)
                            .disabled(extractedInputCode.isEmpty || isLoadingPreview)
                        }
                    }
                    .gymloCard(cornerRadius: 14, padding: 14)

                    if let errorMessage {
                        HStack(alignment: .top, spacing: 10) {
                            Image(systemName: "exclamationmark.triangle.fill")
                                .font(.subheadline)
                                .foregroundStyle(palette.destructive)
                            Text(errorMessage)
                                .font(.subheadline)
                                .foregroundStyle(palette.destructive)
                            Spacer(minLength: 0)
                        }
                        .padding(12)
                        .background(palette.destructive.opacity(0.12))
                        .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
                        .overlay(
                            RoundedRectangle(cornerRadius: 12, style: .continuous)
                                .stroke(palette.destructive.opacity(0.45), lineWidth: 1)
                        )
                    }

                    if isLoadingPreview {
                        HStack(spacing: 10) {
                            ProgressView()
                                .tint(palette.accent)
                            Text("Loading shared routine...")
                                .font(.subheadline)
                                .foregroundStyle(palette.mutedForeground)
                        }
                        .frame(maxWidth: .infinity)
                        .gymloCard(cornerRadius: 14, padding: 24)
                    } else if let preview {
                        previewCard(preview)
                    } else {
                        VStack(spacing: 8) {
                            Image(systemName: "square.and.arrow.down")
                                .font(.title2)
                                .foregroundStyle(palette.mutedForeground)
                            Text("Preview a Shared Routine")
                                .font(.subheadline.weight(.semibold))
                                .foregroundStyle(palette.foreground)
                            Text("Enter a share code or full https://gymlo-three.vercel.app/?importRoutine=... link to inspect exercises before importing.")
                                .font(.caption)
                                .foregroundStyle(palette.mutedForeground)
                                .multilineTextAlignment(.center)
                        }
                        .frame(maxWidth: .infinity)
                        .gymloCard(cornerRadius: 14, padding: 24)
                    }
                }
                .padding(16)
            }
            .background(palette.background.ignoresSafeArea())
            .navigationTitle("Import Routine")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Close") {
                        dismiss()
                    }
                    .foregroundStyle(palette.mutedForeground)
                }
            }
            .task {
                let code = Self.extractShareCode(from: initialCode)
                if !code.isEmpty {
                    codeInput = initialCode
                    await loadPreview(explicitCode: code)
                }
            }
        }
    }

    private func previewCard(_ routine: SharedRoutinePreview) -> some View {
        VStack(alignment: .leading, spacing: 14) {
            // Header row
            VStack(alignment: .leading, spacing: 8) {
                HStack(alignment: .top, spacing: 8) {
                    Text(routine.name)
                        .font(.title3.weight(.bold))
                        .foregroundStyle(palette.foreground)
                        .fixedSize(horizontal: false, vertical: true)

                    Spacer(minLength: 6)

                    Text("Shared Routine")
                        .font(.caption2.weight(.bold))
                        .foregroundStyle(palette.accent)
                        .padding(.horizontal, 8)
                        .padding(.vertical, 4)
                        .background(palette.accent.opacity(0.15))
                        .clipShape(Capsule())
                        .overlay(
                            Capsule()
                                .stroke(palette.accent.opacity(0.45), lineWidth: 1)
                        )
                }

                if let desc = routine.description?.trimmingCharacters(in: .whitespacesAndNewlines), !desc.isEmpty {
                    Text(desc)
                        .font(.subheadline)
                        .foregroundStyle(palette.mutedForeground)
                        .fixedSize(horizontal: false, vertical: true)
                }

                HStack(spacing: 6) {
                    Image(systemName: "person.fill")
                        .font(.caption2)
                        .foregroundStyle(palette.mutedForeground)
                    Text("Created by: \(routine.creatorName)")
                        .font(.caption.weight(.medium))
                        .foregroundStyle(palette.mutedForeground)
                }
            }

            Divider()
                .overlay(palette.border)

            // Exercises list
            VStack(alignment: .leading, spacing: 8) {
                Text("Exercises (\(routine.exercises.count))")
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(palette.mutedForeground)

                if routine.exercises.isEmpty {
                    Text("No exercises in this routine.")
                        .font(.subheadline)
                        .foregroundStyle(palette.mutedForeground)
                        .padding(.vertical, 8)
                } else {
                    ScrollView {
                        VStack(spacing: 8) {
                            ForEach(Array(routine.exercises.enumerated()), id: \.offset) { _, ex in
                                HStack(spacing: 10) {
                                    Image(systemName: "dumbbell.fill")
                                        .font(.caption.weight(.semibold))
                                        .foregroundStyle(palette.accent)
                                        .frame(width: 24, height: 24)
                                        .background(palette.accent.opacity(0.14))
                                        .clipShape(RoundedRectangle(cornerRadius: 6, style: .continuous))

                                    VStack(alignment: .leading, spacing: 2) {
                                        Text(ex.name)
                                            .font(.subheadline.weight(.semibold))
                                            .foregroundStyle(palette.foreground)
                                            .fixedSize(horizontal: false, vertical: true)

                                        Text("\(ex.primaryMuscle) • \(ex.category)")
                                            .font(.caption2)
                                            .foregroundStyle(palette.mutedForeground)
                                    }

                                    Spacer(minLength: 8)

                                    Text("\(ex.targetSets) sets")
                                        .font(.caption.weight(.semibold))
                                        .foregroundStyle(palette.foreground)
                                        .padding(.horizontal, 9)
                                        .padding(.vertical, 4)
                                        .background(palette.secondary)
                                        .clipShape(Capsule())
                                        .overlay(
                                            Capsule()
                                                .stroke(palette.border, lineWidth: 1)
                                        )
                                }
                                .padding(.horizontal, 10)
                                .padding(.vertical, 9)
                                .background(palette.input)
                                .clipShape(RoundedRectangle(cornerRadius: 10, style: .continuous))
                                .overlay(
                                    RoundedRectangle(cornerRadius: 10, style: .continuous)
                                        .stroke(palette.border, lineWidth: 1)
                                )
                            }
                        }
                    }
                    .frame(maxHeight: 280)
                }
            }

            // Success banner or CTA button
            if didImportSuccess {
                HStack(spacing: 8) {
                    Image(systemName: "checkmark.circle.fill")
                        .font(.subheadline.weight(.bold))
                    Text("Added to Your Routines!")
                        .font(.subheadline.weight(.semibold))
                }
                .foregroundStyle(Color.white)
                .frame(maxWidth: .infinity)
                .padding(.vertical, 13)
                .background(palette.emerald)
                .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
            } else if appState.isAuthenticated {
                Button {
                    Task { await importRoutine(routine) }
                } label: {
                    HStack(spacing: 8) {
                        if isImporting {
                            ProgressView()
                                .tint(palette.accentForeground)
                        } else {
                            Image(systemName: "plus.circle.fill")
                                .font(.subheadline.weight(.semibold))
                        }
                        Text(isImporting ? "Adding..." : "Add to My Routines")
                            .font(.subheadline.weight(.semibold))
                    }
                    .foregroundStyle(palette.accentForeground)
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 13)
                    .background(isImporting ? palette.accent.opacity(0.6) : palette.accent)
                    .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
                }
                .buttonStyle(.plain)
                .disabled(isImporting)
            } else {
                Button {
                    dismiss()
                    Task { @MainActor in
                        try? await Task.sleep(nanoseconds: 250_000_000)
                        appState.showAuthModal = true
                    }
                } label: {
                    HStack(spacing: 8) {
                        Image(systemName: "person.badge.key.fill")
                            .font(.subheadline.weight(.semibold))
                        Text("Sign In to Import Routine")
                            .font(.subheadline.weight(.semibold))
                    }
                    .foregroundStyle(palette.accentForeground)
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 13)
                    .background(palette.accent)
                    .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
                }
                .buttonStyle(.plain)
            }
        }
        .gymloCard(cornerRadius: 14, padding: 16)
    }

    private func loadPreview(explicitCode: String? = nil) async {
        let code = explicitCode ?? extractedInputCode
        guard !code.isEmpty else {
            errorMessage = "Enter a valid share code or Gymlo routine link."
            return
        }

        isLoadingPreview = true
        errorMessage = nil
        didImportSuccess = false

        do {
            let loaded = try await APIClient.shared.previewSharedRoutine(shareCode: code)
            activeShareCode = loaded.shareCode ?? code
            preview = loaded
            isLoadingPreview = false
        } catch {
            preview = nil
            isLoadingPreview = false
            errorMessage = error.localizedDescription
        }
    }

    private func importRoutine(_ routine: SharedRoutinePreview) async {
        let code = routine.shareCode ?? activeShareCode
        guard !code.isEmpty else { return }

        isImporting = true
        errorMessage = nil

        do {
            _ = try await APIClient.shared.importSharedRoutine(shareCode: code)
            didImportSuccess = true
            isImporting = false
            await appState.refreshRoutines()
            appState.activeTab = .routines
            try? await Task.sleep(nanoseconds: 1_000_000_000)
            dismiss()
        } catch let err as APIError {
            isImporting = false
            if case .unauthorized = err {
                dismiss()
                Task { @MainActor in
                    try? await Task.sleep(nanoseconds: 250_000_000)
                    appState.showAuthModal = true
                }
            } else {
                errorMessage = err.localizedDescription
            }
        } catch {
            isImporting = false
            errorMessage = error.localizedDescription
        }
    }

    static func extractShareCode(from raw: String) -> String {
        let trimmed = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return "" }

        if let components = URLComponents(string: trimmed) {
            if let value = components.queryItems?.first(where: {
                $0.name == "importRoutine" || $0.name == "code"
            })?.value {
                let clean = value.trimmingCharacters(in: .whitespacesAndNewlines)
                if !clean.isEmpty { return clean }
            }
        }

        if let url = URL(string: trimmed) {
            if url.scheme?.lowercased() == "gymlo", url.host?.lowercased() == "import" {
                let pathCode = url.path.trimmingCharacters(in: CharacterSet(charactersIn: "/"))
                if !pathCode.isEmpty { return pathCode }
            }
            if url.path.contains("/api/routines/share/") {
                let last = url.lastPathComponent.trimmingCharacters(in: .whitespacesAndNewlines)
                if !last.isEmpty && last != "share" { return last }
            }
        }

        if let range = trimmed.range(of: "importRoutine=") {
            let suffix = trimmed[range.upperBound...]
            let token = suffix.split(whereSeparator: { $0 == "&" || $0 == "#" }).first
            if let token {
                let clean = String(token).removingPercentEncoding ?? String(token)
                let finalCode = clean.trimmingCharacters(in: .whitespacesAndNewlines)
                if !finalCode.isEmpty { return finalCode }
            }
        }

        return trimmed
    }
}
