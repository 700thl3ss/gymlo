import SwiftUI
import UIKit

struct RoutineManagerView: View {
    @Environment(AppState.self) private var appState
    @Environment(\.palette) private var palette

    @State private var showNewRoutineSheet: Bool = false
    @State private var editingRoutine: RoutineItem?
    @State private var showImportSheet: Bool = false
    @State private var isReordering: Bool = false
    @State private var reorderDraft: [RoutineItem] = []

    @State private var startingRoutineId: String?
    @State private var isQuickStarting: Bool = false
    @State private var sharingRoutineId: String?
    @State private var copiedRoutineId: String?
    @State private var copiedResetTask: Task<Void, Never>?
    @State private var confirmDeleteId: String?
    @State private var deleteResetTask: Task<Void, Never>?
    @State private var deletingRoutineId: String?
    @State private var inlineError: String?

    var body: some View {
        Group {
            if !appState.isAuthenticated {
                loggedOutView
            } else {
                authenticatedView
            }
        }
        .background(palette.background.ignoresSafeArea())
        .sheet(isPresented: $showNewRoutineSheet) {
            RoutineEditorSheet(editingRoutine: nil)
        }
        .sheet(item: $editingRoutine) { routine in
            RoutineEditorSheet(editingRoutine: routine)
        }
        .sheet(isPresented: $showImportSheet) {
            ImportRoutineSheet()
        }
        .onDisappear {
            copiedResetTask?.cancel()
            deleteResetTask?.cancel()
        }
    }

    private var loggedOutView: some View {
        VStack {
            Spacer()
            VStack(spacing: 14) {
                Image(systemName: "calendar.badge.plus")
                    .font(.largeTitle)
                    .foregroundStyle(palette.accent)

                Text("Log in to manage your routines")
                    .font(.headline.weight(.bold))
                    .foregroundStyle(palette.foreground)
                    .multilineTextAlignment(.center)

                Text("Create custom workout splits, reorder your training days, and share routines with friends.")
                    .font(.subheadline)
                    .foregroundStyle(palette.mutedForeground)
                    .multilineTextAlignment(.center)

                Button {
                    appState.showAuthModal = true
                } label: {
                    Text("Log In / Sign Up")
                        .font(.subheadline.weight(.semibold))
                        .foregroundStyle(palette.accentForeground)
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 12)
                        .background(palette.accent)
                        .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
                }
                .buttonStyle(.plain)
                .padding(.top, 4)
            }
            .frame(maxWidth: 360)
            .gymloCard(cornerRadius: 16, padding: 24)
            .padding(20)
            Spacer()
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }

    private var authenticatedView: some View {
        VStack(spacing: 0) {
            headerBar
                .padding(.horizontal, 16)
                .padding(.top, 16)
                .padding(.bottom, 12)

            if let inlineError {
                HStack(alignment: .top, spacing: 8) {
                    Image(systemName: "exclamationmark.triangle.fill")
                        .font(.caption)
                        .foregroundStyle(palette.destructive)
                    Text(inlineError)
                        .font(.caption)
                        .foregroundStyle(palette.destructive)
                    Spacer(minLength: 0)
                    Button {
                        self.inlineError = nil
                    } label: {
                        Image(systemName: "xmark")
                            .font(.caption2.weight(.bold))
                            .foregroundStyle(palette.destructive)
                    }
                    .buttonStyle(.plain)
                }
                .padding(10)
                .background(palette.destructive.opacity(0.12))
                .clipShape(RoundedRectangle(cornerRadius: 10, style: .continuous))
                .overlay(
                    RoundedRectangle(cornerRadius: 10, style: .continuous)
                        .stroke(palette.destructive.opacity(0.45), lineWidth: 1)
                )
                .padding(.horizontal, 16)
                .padding(.bottom, 10)
            }

            if isReordering {
                reorderListView
            } else {
                normalListView
            }
        }
    }

    private var headerBar: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack(alignment: .center, spacing: 10) {
                HStack(spacing: 8) {
                    Image(systemName: "calendar")
                        .font(.title3.weight(.semibold))
                        .foregroundStyle(palette.accent)
                    Text("Workout Routines")
                        .font(.title2.weight(.bold))
                        .foregroundStyle(palette.foreground)
                }

                Spacer(minLength: 8)

                Button {
                    isReordering = false
                    showNewRoutineSheet = true
                } label: {
                    HStack(spacing: 4) {
                        Image(systemName: "plus")
                            .font(.caption.weight(.bold))
                        Text("New")
                            .font(.caption.weight(.semibold))
                    }
                    .foregroundStyle(palette.accentForeground)
                    .padding(.horizontal, 12)
                    .padding(.vertical, 8)
                    .background(palette.accent)
                    .clipShape(RoundedRectangle(cornerRadius: 10, style: .continuous))
                }
                .buttonStyle(.plain)
            }

            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 8) {
                    // Quick Start
                    Button {
                        Task {
                            isQuickStarting = true
                            await appState.startWorkout()
                            isQuickStarting = false
                        }
                    } label: {
                        HStack(spacing: 5) {
                            if isQuickStarting {
                                ProgressView()
                                    .controlSize(.mini)
                                    .tint(palette.foreground)
                            } else {
                                Image(systemName: "bolt.fill")
                                    .font(.caption2.weight(.bold))
                                    .foregroundStyle(palette.amber)
                            }
                            Text("Quick Start")
                                .font(.caption.weight(.semibold))
                                .foregroundStyle(palette.foreground)
                        }
                        .padding(.horizontal, 11)
                        .padding(.vertical, 8)
                        .background(palette.card)
                        .clipShape(RoundedRectangle(cornerRadius: 10, style: .continuous))
                        .overlay(
                            RoundedRectangle(cornerRadius: 10, style: .continuous)
                                .stroke(palette.border, lineWidth: 1)
                        )
                    }
                    .buttonStyle(.plain)
                    .disabled(isQuickStarting)

                    // Import
                    Button {
                        isReordering = false
                        showImportSheet = true
                    } label: {
                        HStack(spacing: 5) {
                            Image(systemName: "square.and.arrow.down")
                                .font(.caption2.weight(.semibold))
                            Text("Import")
                                .font(.caption.weight(.semibold))
                        }
                        .foregroundStyle(palette.foreground)
                        .padding(.horizontal, 11)
                        .padding(.vertical, 8)
                        .background(palette.card)
                        .clipShape(RoundedRectangle(cornerRadius: 10, style: .continuous))
                        .overlay(
                            RoundedRectangle(cornerRadius: 10, style: .continuous)
                                .stroke(palette.border, lineWidth: 1)
                        )
                    }
                    .buttonStyle(.plain)

                    // Reorder toggle
                    Button {
                        if isReordering {
                            isReordering = false
                        } else {
                            reorderDraft = appState.routines
                            isReordering = true
                        }
                    } label: {
                        HStack(spacing: 5) {
                            Image(systemName: isReordering ? "checkmark" : "line.3.horizontal")
                                .font(.caption2.weight(.bold))
                            Text(isReordering ? "Done Reordering" : "Reorder")
                                .font(.caption.weight(.semibold))
                        }
                        .foregroundStyle(isReordering ? palette.accentForeground : palette.foreground)
                        .padding(.horizontal, 11)
                        .padding(.vertical, 8)
                        .background(isReordering ? palette.accent : palette.card)
                        .clipShape(RoundedRectangle(cornerRadius: 10, style: .continuous))
                        .overlay(
                            RoundedRectangle(cornerRadius: 10, style: .continuous)
                                .stroke(isReordering ? palette.accent : palette.border, lineWidth: 1)
                        )
                    }
                    .buttonStyle(.plain)
                    .disabled(appState.routines.count < 2 && !isReordering)
                    .opacity(appState.routines.count < 2 && !isReordering ? 0.5 : 1)
                }
                .padding(.vertical, 1)
            }
        }
    }

    private var normalListView: some View {
        ScrollView {
            VStack(spacing: 12) {
                if appState.routines.isEmpty {
                    emptyRoutinesCard
                } else {
                    ForEach(appState.routines) { routine in
                        routineCard(routine)
                    }
                }
            }
            .padding(.horizontal, 16)
            .padding(.top, 4)
            .padding(.bottom, 28)
        }
        .refreshable {
            await appState.refreshRoutines()
        }
    }

    private var reorderListView: some View {
        VStack(spacing: 8) {
            HStack(spacing: 8) {
                Image(systemName: "hand.draw")
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(palette.accent)
                Text("Drag the grip handle on the right to reorder your routines.")
                    .font(.caption)
                    .foregroundStyle(palette.mutedForeground)
                Spacer()
            }
            .padding(.horizontal, 16)

            List {
                ForEach(reorderDraft) { routine in
                    let count = routine.exercises?.count ?? 0
                    HStack(spacing: 10) {
                        VStack(alignment: .leading, spacing: 3) {
                            Text(routine.name)
                                .font(.subheadline.weight(.semibold))
                                .foregroundStyle(palette.foreground)
                            Text("\(count) \(count == 1 ? "exercise" : "exercises")")
                                .font(.caption)
                                .foregroundStyle(palette.mutedForeground)
                        }
                        Spacer()
                    }
                    .gymloCard(cornerRadius: 12, padding: 14)
                    .deleteDisabled(true)
                    .listRowInsets(EdgeInsets(top: 5, leading: 16, bottom: 5, trailing: 8))
                    .listRowBackground(Color.clear)
                    .listRowSeparator(.hidden)
                }
                .onMove(perform: handleReorderMove)
            }
            .listStyle(.plain)
            .scrollContentBackground(.hidden)
            .background(palette.background)
            .environment(\.editMode, .constant(.active))
        }
    }

    private func routineCard(_ routine: RoutineItem) -> some View {
        let sortedExercises = (routine.exercises ?? []).sorted { $0.orderIndex < $1.orderIndex }
        let previewExercises = Array(sortedExercises.prefix(5))
        let overflowCount = max(0, sortedExercises.count - 5)
        let isCopied = copiedRoutineId == routine.id
        let isSharing = sharingRoutineId == routine.id
        let isConfirmingDelete = confirmDeleteId == routine.id
        let isDeleting = deletingRoutineId == routine.id
        let isStarting = startingRoutineId == routine.id

        return VStack(alignment: .leading, spacing: 12) {
            // Top row: grip handle icon, routine name, Share button, 2-tap Delete button
            HStack(alignment: .center, spacing: 8) {
                Button {
                    editingRoutine = routine
                } label: {
                    HStack(spacing: 8) {
                        Image(systemName: "line.3.horizontal")
                            .font(.caption.weight(.semibold))
                            .foregroundStyle(palette.mutedForeground)

                        Text(routine.name)
                            .font(.headline.weight(.bold))
                            .foregroundStyle(palette.foreground)
                            .lineLimit(2)
                            .multilineTextAlignment(.leading)
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)

                // Share button
                Button {
                    Task { await handleShare(routine) }
                } label: {
                    HStack(spacing: 4) {
                        if isSharing {
                            ProgressView()
                                .controlSize(.mini)
                                .tint(palette.foreground)
                        } else if isCopied {
                            Image(systemName: "checkmark")
                                .font(.caption2.weight(.bold))
                            Text("Copied!")
                                .font(.caption2.weight(.semibold))
                        } else {
                            Image(systemName: "square.and.arrow.up")
                                .font(.caption.weight(.semibold))
                        }
                    }
                    .foregroundStyle(isCopied ? palette.emerald : palette.mutedForeground)
                    .padding(.horizontal, isCopied ? 9 : 8)
                    .frame(height: 32)
                    .background(isCopied ? palette.emerald.opacity(0.14) : palette.secondary)
                    .clipShape(RoundedRectangle(cornerRadius: 8, style: .continuous))
                    .overlay(
                        RoundedRectangle(cornerRadius: 8, style: .continuous)
                            .stroke(isCopied ? palette.emerald.opacity(0.45) : palette.border, lineWidth: 1)
                    )
                }
                .buttonStyle(.plain)
                .disabled(isSharing)
                .accessibilityLabel("Share \(routine.name)")

                // 2-tap Delete button
                Button {
                    handleDeleteTap(routine)
                } label: {
                    HStack(spacing: 4) {
                        if isDeleting {
                            ProgressView()
                                .controlSize(.mini)
                                .tint(palette.destructiveForeground)
                        } else if isConfirmingDelete {
                            Text("Delete?")
                                .font(.caption2.weight(.bold))
                        } else {
                            Image(systemName: "trash")
                                .font(.caption.weight(.semibold))
                        }
                    }
                    .foregroundStyle(isConfirmingDelete ? palette.destructiveForeground : palette.destructive)
                    .padding(.horizontal, isConfirmingDelete ? 10 : 8)
                    .frame(height: 32)
                    .background(isConfirmingDelete ? palette.destructive : palette.destructive.opacity(0.12))
                    .clipShape(RoundedRectangle(cornerRadius: 8, style: .continuous))
                    .overlay(
                        RoundedRectangle(cornerRadius: 8, style: .continuous)
                            .stroke(palette.destructive.opacity(isConfirmingDelete ? 1.0 : 0.35), lineWidth: 1)
                    )
                }
                .buttonStyle(.plain)
                .disabled(isDeleting)
                .accessibilityLabel("Delete \(routine.name)")
            }

            // Tappable card body (description + exercise preview pills) opens editor directly
            Button {
                editingRoutine = routine
            } label: {
                VStack(alignment: .leading, spacing: 10) {
                    if let desc = routine.description?.trimmingCharacters(in: .whitespacesAndNewlines), !desc.isEmpty {
                        Text(desc)
                            .font(.subheadline)
                            .foregroundStyle(palette.mutedForeground)
                            .lineLimit(2)
                            .multilineTextAlignment(.leading)
                    }

                    if sortedExercises.isEmpty {
                        Text("No exercises yet — tap to edit")
                            .font(.caption)
                            .foregroundStyle(palette.mutedForeground)
                    } else {
                        RoutineWrapPillLayout(horizontalSpacing: 6, verticalSpacing: 6) {
                            ForEach(previewExercises) { re in
                                let exName = resolvedExerciseName(for: re)
                                Text("\(exName) (\(re.targetSets) sets)")
                                    .font(.caption2.weight(.medium))
                                    .foregroundStyle(palette.foreground)
                                    .lineLimit(1)
                                    .padding(.horizontal, 9)
                                    .padding(.vertical, 5)
                                    .background(palette.secondary)
                                    .clipShape(RoundedRectangle(cornerRadius: 7, style: .continuous))
                                    .overlay(
                                        RoundedRectangle(cornerRadius: 7, style: .continuous)
                                            .stroke(palette.border, lineWidth: 1)
                                    )
                            }

                            if overflowCount > 0 {
                                Text("+\(overflowCount) more")
                                    .font(.caption2.weight(.semibold))
                                    .foregroundStyle(palette.accent)
                                    .padding(.horizontal, 9)
                                    .padding(.vertical, 5)
                                    .background(palette.accent.opacity(0.14))
                                    .clipShape(RoundedRectangle(cornerRadius: 7, style: .continuous))
                                    .overlay(
                                        RoundedRectangle(cornerRadius: 7, style: .continuous)
                                            .stroke(palette.accent.opacity(0.4), lineWidth: 1)
                                    )
                            }
                        }
                    }
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)

            // Bottom full-width accent Start Routine button
            Button {
                Task {
                    startingRoutineId = routine.id
                    await appState.startWorkout(routineId: routine.id)
                    startingRoutineId = nil
                }
            } label: {
                HStack(spacing: 7) {
                    if isStarting {
                        ProgressView()
                            .tint(palette.accentForeground)
                    } else {
                        Image(systemName: "play.fill")
                            .font(.caption.weight(.bold))
                    }
                    Text(isStarting ? "Starting..." : "Start Routine")
                        .font(.subheadline.weight(.semibold))
                }
                .foregroundStyle(palette.accentForeground)
                .frame(maxWidth: .infinity)
                .padding(.vertical, 11)
                .background(isStarting ? palette.accent.opacity(0.6) : palette.accent)
                .clipShape(RoundedRectangle(cornerRadius: 10, style: .continuous))
            }
            .buttonStyle(.plain)
            .disabled(startingRoutineId != nil)
        }
        .gymloCard(cornerRadius: 14, padding: 14)
    }

    private var emptyRoutinesCard: some View {
        VStack(spacing: 12) {
            Image(systemName: "list.bullet.rectangle.portrait")
                .font(.title)
                .foregroundStyle(palette.mutedForeground)

            Text("No routines yet")
                .font(.headline.weight(.bold))
                .foregroundStyle(palette.foreground)

            Text("Build your own custom training split or import a shared routine link.")
                .font(.subheadline)
                .foregroundStyle(palette.mutedForeground)
                .multilineTextAlignment(.center)

            HStack(spacing: 10) {
                Button {
                    showImportSheet = true
                } label: {
                    Text("Import")
                        .font(.subheadline.weight(.semibold))
                        .foregroundStyle(palette.foreground)
                        .padding(.horizontal, 16)
                        .padding(.vertical, 10)
                        .background(palette.secondary)
                        .clipShape(RoundedRectangle(cornerRadius: 10, style: .continuous))
                        .overlay(
                            RoundedRectangle(cornerRadius: 10, style: .continuous)
                                .stroke(palette.border, lineWidth: 1)
                        )
                }
                .buttonStyle(.plain)

                Button {
                    isReordering = false
                    showNewRoutineSheet = true
                } label: {
                    HStack(spacing: 5) {
                        Image(systemName: "plus")
                            .font(.caption.weight(.bold))
                        Text("New Routine")
                            .font(.subheadline.weight(.semibold))
                    }
                    .foregroundStyle(palette.accentForeground)
                    .padding(.horizontal, 16)
                    .padding(.vertical, 10)
                    .background(palette.accent)
                    .clipShape(RoundedRectangle(cornerRadius: 10, style: .continuous))
                }
                .buttonStyle(.plain)
            }
            .padding(.top, 4)
        }
        .frame(maxWidth: .infinity)
        .gymloCard(cornerRadius: 14, padding: 26)
    }

    private func resolvedExerciseName(for item: RoutineExerciseItem) -> String {
        if let name = item.exercise?.name, !name.isEmpty {
            return name
        }
        if let found = appState.exercises.first(where: { $0.id == item.exerciseId }) {
            return found.name
        }
        return "Exercise"
    }

    private func handleShare(_ routine: RoutineItem) async {
        sharingRoutineId = routine.id
        inlineError = nil

        do {
            let updated = try await APIClient.shared.updateRoutine(
                id: routine.id,
                payload: UpdateRoutinePayload(ensureShareCode: true)
            )
            let code = updated.shareCode ?? routine.shareCode
            sharingRoutineId = nil

            guard let code, !code.isEmpty else {
                inlineError = "Could not generate a share link for this routine."
                return
            }

            let shareURL = "\(GymloConstants.appBaseURL)/?importRoutine=\(code)"
            UIPasteboard.general.string = shareURL

            copiedResetTask?.cancel()
            copiedRoutineId = routine.id
            copiedResetTask = Task {
                try? await Task.sleep(nanoseconds: 2_500_000_000)
                if !Task.isCancelled && copiedRoutineId == routine.id {
                    copiedRoutineId = nil
                }
            }

            if let idx = appState.routines.firstIndex(where: { $0.id == updated.id }) {
                appState.routines[idx] = updated
            }
        } catch {
            sharingRoutineId = nil
            inlineError = error.localizedDescription
        }
    }

    private func handleDeleteTap(_ routine: RoutineItem) {
        if confirmDeleteId == routine.id {
            deleteResetTask?.cancel()
            confirmDeleteId = nil
            Task { await performDelete(routine) }
        } else {
            deleteResetTask?.cancel()
            confirmDeleteId = routine.id
            deleteResetTask = Task {
                try? await Task.sleep(nanoseconds: 3_000_000_000)
                if !Task.isCancelled && confirmDeleteId == routine.id {
                    confirmDeleteId = nil
                }
            }
        }
    }

    private func performDelete(_ routine: RoutineItem) async {
        deletingRoutineId = routine.id
        inlineError = nil

        do {
            try await APIClient.shared.deleteRoutine(id: routine.id)
            await appState.refreshRoutines()
            deletingRoutineId = nil
        } catch {
            deletingRoutineId = nil
            inlineError = error.localizedDescription
        }
    }

    private func handleReorderMove(from source: IndexSet, to destination: Int) {
        reorderDraft.move(fromOffsets: source, toOffset: destination)
        let orderedIds = reorderDraft.map { $0.id }
        appState.routines = reorderDraft

        Task {
            do {
                try await APIClient.shared.reorderRoutines(orderedIds: orderedIds)
            } catch {
                inlineError = error.localizedDescription
                await appState.refreshRoutines()
                reorderDraft = appState.routines
            }
        }
    }
}

private struct RoutineWrapPillLayout: Layout {
    var horizontalSpacing: CGFloat = 6
    var verticalSpacing: CGFloat = 6

    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
        let maxWidth = proposal.width ?? .infinity
        let childProposal = ProposedViewSize(width: maxWidth.isFinite ? maxWidth : nil, height: nil)
        var currentX: CGFloat = 0
        var currentY: CGFloat = 0
        var lineHeight: CGFloat = 0
        var maxLineWidth: CGFloat = 0

        for subview in subviews {
            let size = subview.sizeThatFits(childProposal)
            if currentX > 0 && currentX + size.width > maxWidth {
                currentX = 0
                currentY += lineHeight + verticalSpacing
                lineHeight = 0
            }
            currentX += size.width
            maxLineWidth = max(maxLineWidth, currentX)
            currentX += horizontalSpacing
            lineHeight = max(lineHeight, size.height)
        }

        return CGSize(
            width: maxWidth.isFinite ? maxWidth : maxLineWidth,
            height: currentY + lineHeight
        )
    }

    func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
        let maxWidth = bounds.width
        var currentX: CGFloat = bounds.minX
        var currentY: CGFloat = bounds.minY
        var lineHeight: CGFloat = 0

        for subview in subviews {
            let size = subview.sizeThatFits(ProposedViewSize(width: maxWidth, height: nil))
            if currentX > bounds.minX && (currentX - bounds.minX) + size.width > maxWidth {
                currentX = bounds.minX
                currentY += lineHeight + verticalSpacing
                lineHeight = 0
            }
            subview.place(
                at: CGPoint(x: currentX, y: currentY),
                proposal: ProposedViewSize(width: min(size.width, maxWidth), height: size.height)
            )
            currentX += size.width + horizontalSpacing
            lineHeight = max(lineHeight, size.height)
        }
    }
}
