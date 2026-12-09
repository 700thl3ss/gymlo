import SwiftUI

struct WorkoutCalendarView: View {
    @Environment(AppState.self) private var appState
    @Environment(SettingsStore.self) private var settingsStore
    @Environment(\.palette) private var palette

    @State private var displayedMonth: Date = WorkoutCalendarView.monthStart(for: Date())
    @State private var selectedDateKey: String = GymloHelpers.toLocalDateString(Date())

    private let weekdayHeaders = ["Sun", "Mon", "Tue", "Wed", "Thu", "Fri", "Sat"]
    private let gridColumns = Array(repeating: GridItem(.flexible(), spacing: 4), count: 7)

    private var unit: String {
        settingsStore.settings.weightUnit.rawValue
    }

    private var workoutsByDate: [String: [WorkoutSessionItem]] {
        Dictionary(grouping: appState.workouts) { GymloHelpers.toLocalDateString($0.displayDate) }
    }

    private var cardioByDate: [String: [CardioSessionItem]] {
        Dictionary(grouping: appState.cardioSessions) { GymloHelpers.toLocalDateString($0.displayDate) }
    }

    private var monthTitle: String {
        let formatter = DateFormatter()
        formatter.calendar = Calendar.current
        formatter.timeZone = TimeZone.current
        formatter.dateFormat = "MMMM yyyy"
        return formatter.string(from: displayedMonth)
    }

    private var calendarCells: [CalendarDayCell] {
        let calendar = Calendar.current
        let todayKey = GymloHelpers.toLocalDateString(Date())
        let monthComps = calendar.dateComponents([.year, .month], from: displayedMonth)
        guard let year = monthComps.year,
              let month = monthComps.month,
              let firstOfMonth = calendar.date(from: DateComponents(year: year, month: month, day: 1)),
              let dayRange = calendar.range(of: .day, in: .month, for: firstOfMonth) else {
            return []
        }

        // Calendar.current.component(.weekday, ...) is always 1 = Sunday ... 7 = Saturday in Gregorian.
        let firstWeekday = calendar.component(.weekday, from: firstOfMonth)
        let leadingDays = max(0, firstWeekday - 1)

        var cells: [CalendarDayCell] = []

        if leadingDays > 0 {
            for offset in stride(from: leadingDays, through: 1, by: -1) {
                if let date = calendar.date(byAdding: .day, value: -offset, to: firstOfMonth) {
                    let key = GymloHelpers.toLocalDateString(date)
                    cells.append(
                        CalendarDayCell(
                            id: key,
                            date: date,
                            dayNumber: calendar.component(.day, from: date),
                            isCurrentMonth: false,
                            isToday: key == todayKey
                        )
                    )
                }
            }
        }

        for day in dayRange {
            if let date = calendar.date(from: DateComponents(year: year, month: month, day: day)) {
                let key = GymloHelpers.toLocalDateString(date)
                cells.append(
                    CalendarDayCell(
                        id: key,
                        date: date,
                        dayNumber: day,
                        isCurrentMonth: true,
                        isToday: key == todayKey
                    )
                )
            }
        }

        let remainder = cells.count % 7
        let trailingDays = remainder == 0 ? 0 : (7 - remainder)
        if trailingDays > 0, let lastOfMonth = calendar.date(from: DateComponents(year: year, month: month, day: dayRange.count)) {
            for offset in 1...trailingDays {
                if let date = calendar.date(byAdding: .day, value: offset, to: lastOfMonth) {
                    let key = GymloHelpers.toLocalDateString(date)
                    cells.append(
                        CalendarDayCell(
                            id: key,
                            date: date,
                            dayNumber: calendar.component(.day, from: date),
                            isCurrentMonth: false,
                            isToday: key == todayKey
                        )
                    )
                }
            }
        }

        return cells
    }

    var body: some View {
        let groupedWorkouts = workoutsByDate
        let groupedCardio = cardioByDate
        let selectedWorkouts = groupedWorkouts[selectedDateKey] ?? []
        let selectedCardio = groupedCardio[selectedDateKey] ?? []
        let selectedTotalVolume = selectedWorkouts.reduce(0.0) { $0 + $1.computedVolume }

        VStack(alignment: .leading, spacing: 14) {
            calendarCard(groupedWorkouts: groupedWorkouts, groupedCardio: groupedCardio)
            selectedDayBreakdownCard(
                workouts: selectedWorkouts,
                cardio: selectedCardio,
                totalVolume: selectedTotalVolume
            )
        }
    }

    // MARK: - Month Grid Card

    private func calendarCard(
        groupedWorkouts: [String: [WorkoutSessionItem]],
        groupedCardio: [String: [CardioSessionItem]]
    ) -> some View {
        VStack(spacing: 12) {
            // Month Header
            HStack(spacing: 8) {
                Text(monthTitle)
                    .font(.system(size: 17, weight: .bold))
                    .foregroundStyle(palette.foreground)

                Spacer()

                Button {
                    jumpToToday()
                } label: {
                    Text("Today")
                        .font(.system(size: 12, weight: .semibold))
                        .foregroundStyle(palette.foreground)
                        .padding(.horizontal, 10)
                        .padding(.vertical, 6)
                        .background(palette.secondary)
                        .clipShape(RoundedRectangle(cornerRadius: 8, style: .continuous))
                        .overlay(
                            RoundedRectangle(cornerRadius: 8, style: .continuous)
                                .stroke(palette.border, lineWidth: 1)
                        )
                }
                .buttonStyle(.plain)

                HStack(spacing: 4) {
                    Button {
                        shiftMonth(by: -1)
                    } label: {
                        Image(systemName: "chevron.left")
                            .font(.system(size: 13, weight: .semibold))
                            .foregroundStyle(palette.foreground)
                            .frame(width: 30, height: 30)
                            .background(palette.secondary)
                            .clipShape(RoundedRectangle(cornerRadius: 8, style: .continuous))
                            .overlay(
                                RoundedRectangle(cornerRadius: 8, style: .continuous)
                                    .stroke(palette.border, lineWidth: 1)
                            )
                    }
                    .buttonStyle(.plain)
                    .accessibilityLabel("Previous Month")

                    Button {
                        shiftMonth(by: 1)
                    } label: {
                        Image(systemName: "chevron.right")
                            .font(.system(size: 13, weight: .semibold))
                            .foregroundStyle(palette.foreground)
                            .frame(width: 30, height: 30)
                            .background(palette.secondary)
                            .clipShape(RoundedRectangle(cornerRadius: 8, style: .continuous))
                            .overlay(
                                RoundedRectangle(cornerRadius: 8, style: .continuous)
                                    .stroke(palette.border, lineWidth: 1)
                            )
                    }
                    .buttonStyle(.plain)
                    .accessibilityLabel("Next Month")
                }
            }

            // Weekday Header Row
            LazyVGrid(columns: gridColumns, spacing: 4) {
                ForEach(weekdayHeaders, id: \.self) { label in
                    Text(label)
                        .font(.system(size: 11, weight: .semibold))
                        .foregroundStyle(palette.mutedForeground)
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 2)
                }
            }

            // Day Cells Grid
            LazyVGrid(columns: gridColumns, spacing: 4) {
                ForEach(calendarCells) { cell in
                    let dayWorkouts = groupedWorkouts[cell.id] ?? []
                    let dayCardio = groupedCardio[cell.id] ?? []
                    let isSelected = cell.id == selectedDateKey

                    dayCellView(
                        cell: cell,
                        workouts: dayWorkouts,
                        cardio: dayCardio,
                        isSelected: isSelected
                    )
                }
            }
        }
        .gymloCard(cornerRadius: 14, padding: 14)
    }

    private func dayCellView(
        cell: CalendarDayCell,
        workouts: [WorkoutSessionItem],
        cardio: [CardioSessionItem],
        isSelected: Bool
    ) -> some View {
        let extraCount = max(0, workouts.count - 1) + max(0, cardio.count - 1)

        return Button {
            selectedDateKey = cell.id
            if !cell.isCurrentMonth {
                displayedMonth = Self.monthStart(for: cell.date)
            }
        } label: {
            VStack(alignment: .leading, spacing: 3) {
                HStack(alignment: .top, spacing: 2) {
                    if cell.isToday {
                        Text("\(cell.dayNumber)")
                            .font(.system(size: 11, weight: .bold))
                            .foregroundStyle(palette.accentForeground)
                            .frame(width: 20, height: 20)
                            .background(palette.accent)
                            .clipShape(Circle())
                    } else {
                        Text("\(cell.dayNumber)")
                            .font(.system(size: 11, weight: isSelected ? .bold : .semibold))
                            .foregroundStyle(palette.foreground)
                            .frame(minWidth: 18, minHeight: 20, alignment: .leading)
                    }

                    Spacer(minLength: 1)

                    if !workouts.isEmpty || !cardio.isEmpty {
                        HStack(spacing: 2.5) {
                            if !workouts.isEmpty {
                                Circle()
                                    .fill(palette.accent)
                                    .frame(width: 5, height: 5)
                            }
                            if !cardio.isEmpty {
                                Circle()
                                    .fill(palette.amber)
                                    .frame(width: 5, height: 5)
                            }
                        }
                        .padding(.top, 2)
                    }
                }

                VStack(alignment: .leading, spacing: 2) {
                    if let firstWorkout = workouts.first {
                        Text(firstWorkout.name)
                            .font(.system(size: 8.5, weight: .semibold))
                            .foregroundStyle(palette.accentForeground)
                            .lineLimit(1)
                            .padding(.horizontal, 3.5)
                            .padding(.vertical, 1.5)
                            .frame(maxWidth: .infinity, alignment: .leading)
                            .background(palette.accent.opacity(0.88))
                            .clipShape(RoundedRectangle(cornerRadius: 4, style: .continuous))
                    }

                    if let firstCardio = cardio.first {
                        Text("\(firstCardio.resolvedActivity.emoji) \(firstCardio.activityType.capitalized)")
                            .font(.system(size: 8.5, weight: .semibold))
                            .foregroundStyle(palette.amber)
                            .lineLimit(1)
                            .padding(.horizontal, 3.5)
                            .padding(.vertical, 1.5)
                            .frame(maxWidth: .infinity, alignment: .leading)
                            .background(palette.amber.opacity(0.16))
                            .clipShape(RoundedRectangle(cornerRadius: 4, style: .continuous))
                            .overlay(
                                RoundedRectangle(cornerRadius: 4, style: .continuous)
                                    .stroke(palette.amber.opacity(0.4), lineWidth: 0.75)
                            )
                    }

                    if extraCount > 0 {
                        Text("+\(extraCount) more")
                            .font(.system(size: 8, weight: .semibold))
                            .foregroundStyle(palette.mutedForeground)
                            .lineLimit(1)
                    }
                }

                Spacer(minLength: 0)
            }
            .padding(4)
            .frame(maxWidth: .infinity, minHeight: 68, alignment: .topLeading)
            .background(isSelected ? palette.secondary : palette.background)
            .clipShape(RoundedRectangle(cornerRadius: 8, style: .continuous))
            .overlay(
                RoundedRectangle(cornerRadius: 8, style: .continuous)
                    .stroke(isSelected ? palette.accent : palette.border, lineWidth: isSelected ? 1.5 : 0.75)
            )
            .opacity(cell.isCurrentMonth ? 1.0 : 0.38)
        }
        .buttonStyle(.plain)
    }

    // MARK: - Selected Day Breakdown Card

    private func selectedDayBreakdownCard(
        workouts: [WorkoutSessionItem],
        cardio: [CardioSessionItem],
        totalVolume: Double
    ) -> some View {
        let totalSessionCount = workouts.count + cardio.count

        return VStack(alignment: .leading, spacing: 12) {
            HStack(alignment: .center, spacing: 8) {
                VStack(alignment: .leading, spacing: 2) {
                    Text("Workouts on \(selectedDateKey)")
                        .font(.system(size: 16, weight: .bold))
                        .foregroundStyle(palette.foreground)

                    Text("\(totalSessionCount) \(totalSessionCount == 1 ? "session" : "sessions")")
                        .font(.system(size: 12, weight: .medium))
                        .foregroundStyle(palette.mutedForeground)
                }

                Spacer()

                Text("\(Int(totalVolume.rounded())) \(unit) Total Vol")
                    .font(.system(size: 11.5, weight: .bold))
                    .foregroundStyle(palette.foreground)
                    .padding(.horizontal, 10)
                    .padding(.vertical, 5)
                    .background(palette.secondary)
                    .clipShape(Capsule())
                    .overlay(
                        Capsule()
                            .stroke(palette.border, lineWidth: 1)
                    )
            }

            if workouts.isEmpty && cardio.isEmpty {
                VStack(spacing: 6) {
                    Image(systemName: "calendar.badge.clock")
                        .font(.system(size: 22))
                        .foregroundStyle(palette.mutedForeground)
                    Text("No sessions logged on \(selectedDateKey)")
                        .font(.system(size: 13, weight: .medium))
                        .foregroundStyle(palette.mutedForeground)
                }
                .frame(maxWidth: .infinity)
                .padding(.vertical, 20)
                .background(palette.background)
                .clipShape(RoundedRectangle(cornerRadius: 10, style: .continuous))
                .overlay(
                    RoundedRectangle(cornerRadius: 10, style: .continuous)
                        .stroke(palette.border, lineWidth: 1)
                )
            } else {
                if !workouts.isEmpty {
                    VStack(spacing: 10) {
                        ForEach(workouts) { workout in
                            PastWorkoutCardView(workout: workout)
                        }
                    }
                }

                if !cardio.isEmpty {
                    VStack(alignment: .leading, spacing: 8) {
                        HStack(spacing: 6) {
                            Image(systemName: "flame.fill")
                                .font(.system(size: 13, weight: .semibold))
                                .foregroundStyle(palette.amber)
                            Text("Cardio Sessions (\(cardio.count))")
                                .font(.system(size: 14, weight: .bold))
                                .foregroundStyle(palette.foreground)
                        }
                        .padding(.top, workouts.isEmpty ? 0 : 4)

                        ForEach(cardio) { session in
                            CardioHistoryCardView(cardio: session)
                        }
                    }
                }
            }
        }
        .gymloCard(cornerRadius: 14, padding: 14)
    }

    // MARK: - Calendar Helpers

    private func jumpToToday() {
        let now = Date()
        displayedMonth = Self.monthStart(for: now)
        selectedDateKey = GymloHelpers.toLocalDateString(now)
    }

    private func shiftMonth(by delta: Int) {
        if let next = Calendar.current.date(byAdding: .month, value: delta, to: displayedMonth) {
            displayedMonth = Self.monthStart(for: next)
        }
    }

    private static func monthStart(for date: Date) -> Date {
        let comps = Calendar.current.dateComponents([.year, .month], from: date)
        return Calendar.current.date(from: DateComponents(year: comps.year, month: comps.month, day: 1)) ?? date
    }
}

private struct CalendarDayCell: Identifiable {
    let id: String
    let date: Date
    let dayNumber: Int
    let isCurrentMonth: Bool
    let isToday: Bool
}

// MARK: - Reusable Past Workout Card (Calendar Breakdown & History List)

struct PastWorkoutCardView: View {
    @Environment(AppState.self) private var appState
    @Environment(SettingsStore.self) private var settingsStore
    @Environment(\.palette) private var palette

    let workout: WorkoutSessionItem
    var showDateBadge: Bool = false

    @State private var isExpanded: Bool = false
    @State private var isEditing: Bool = false
    @State private var draftWeights: [String: String] = [:]
    @State private var draftReps: [String: String] = [:]
    @State private var isSaving: Bool = false
    @State private var isDeleting: Bool = false
    @State private var confirmDiscard: Bool = false
    @State private var confirmResetTask: Task<Void, Never>?
    @State private var inlineError: String?

    private var unit: String {
        settingsStore.settings.weightUnit.rawValue
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            // Header + Metadata
            VStack(alignment: .leading, spacing: 6) {
                HStack(alignment: .top, spacing: 8) {
                    Text(workout.name)
                        .font(.system(size: 15, weight: .bold))
                        .foregroundStyle(palette.foreground)
                        .frame(maxWidth: .infinity, alignment: .leading)

                    if showDateBadge {
                        Text(GymloHelpers.toLocalDateString(workout.displayDate))
                            .font(.system(size: 11, weight: .semibold, design: .monospaced))
                            .foregroundStyle(palette.mutedForeground)
                            .padding(.horizontal, 8)
                            .padding(.vertical, 3)
                            .background(palette.secondary)
                            .clipShape(RoundedRectangle(cornerRadius: 6, style: .continuous))
                            .overlay(
                                RoundedRectangle(cornerRadius: 6, style: .continuous)
                                    .stroke(palette.border, lineWidth: 1)
                            )
                    }
                }

                HStack(spacing: 12) {
                    Label(GymloHelpers.formatTime(workout.durationSeconds), systemImage: "clock")
                        .font(.system(size: 12, weight: .medium))
                        .foregroundStyle(palette.mutedForeground)

                    Text("\(Int(workout.computedVolume.rounded())) \(unit)")
                        .font(.system(size: 12, weight: .semibold))
                        .foregroundStyle(palette.foreground)

                    Text("\(workout.computedCompletedSetsCount) sets")
                        .font(.system(size: 12, weight: .medium))
                        .foregroundStyle(palette.mutedForeground)
                }

                if let notes = workout.notes?.trimmingCharacters(in: .whitespacesAndNewlines), !notes.isEmpty {
                    Text(notes)
                        .font(.system(size: 12.5))
                        .italic()
                        .foregroundStyle(palette.mutedForeground)
                }
            }

            // Action Buttons Row
            HStack(spacing: 8) {
                Button {
                    withAnimation(.easeInOut(duration: 0.18)) {
                        isExpanded.toggle()
                        if !isExpanded {
                            isEditing = false
                            inlineError = nil
                        }
                    }
                } label: {
                    HStack(spacing: 5) {
                        Image(systemName: isExpanded ? "chevron.up" : "chevron.down")
                            .font(.system(size: 10.5, weight: .bold))
                        Text(isExpanded ? "Hide Sets" : "View Sets (\(workout.sets.count))")
                            .font(.system(size: 12, weight: .semibold))
                    }
                    .foregroundStyle(palette.foreground)
                    .padding(.horizontal, 10)
                    .padding(.vertical, 6)
                    .background(palette.secondary)
                    .clipShape(RoundedRectangle(cornerRadius: 8, style: .continuous))
                    .overlay(
                        RoundedRectangle(cornerRadius: 8, style: .continuous)
                            .stroke(palette.border, lineWidth: 1)
                    )
                }
                .buttonStyle(.plain)

                if isExpanded && !isEditing && !workout.sets.isEmpty {
                    Button {
                        beginEditing()
                    } label: {
                        HStack(spacing: 4) {
                            Image(systemName: "pencil")
                                .font(.system(size: 11, weight: .semibold))
                            Text("Edit")
                                .font(.system(size: 12, weight: .semibold))
                        }
                        .foregroundStyle(palette.accentForeground)
                        .padding(.horizontal, 10)
                        .padding(.vertical, 6)
                        .background(palette.accent)
                        .clipShape(RoundedRectangle(cornerRadius: 8, style: .continuous))
                    }
                    .buttonStyle(.plain)
                }

                Spacer()

                Button {
                    handleDiscardTap()
                } label: {
                    HStack(spacing: 4) {
                        if isDeleting {
                            ProgressView()
                                .controlSize(.mini)
                                .tint(palette.destructiveForeground)
                        } else {
                            Image(systemName: "trash")
                                .font(.system(size: 11, weight: .semibold))
                        }
                        Text(confirmDiscard ? "Confirm?" : "Discard")
                            .font(.system(size: 12, weight: .semibold))
                    }
                    .foregroundStyle(confirmDiscard ? palette.destructiveForeground : palette.destructive)
                    .padding(.horizontal, 10)
                    .padding(.vertical, 6)
                    .background(confirmDiscard ? palette.destructive : palette.destructive.opacity(0.12))
                    .clipShape(RoundedRectangle(cornerRadius: 8, style: .continuous))
                    .overlay(
                        RoundedRectangle(cornerRadius: 8, style: .continuous)
                            .stroke(palette.destructive.opacity(confirmDiscard ? 1.0 : 0.4), lineWidth: 1)
                    )
                }
                .buttonStyle(.plain)
                .disabled(isDeleting || isSaving)
            }

            if let inlineError {
                Text(inlineError)
                    .font(.system(size: 12, weight: .medium))
                    .foregroundStyle(palette.destructive)
            }

            // Expanded Sets List
            if isExpanded {
                Divider()
                    .overlay(palette.border)

                if workout.sets.isEmpty {
                    Text("No sets recorded for this workout.")
                        .font(.system(size: 12.5))
                        .foregroundStyle(palette.mutedForeground)
                        .padding(.vertical, 4)
                } else {
                    VStack(spacing: 6) {
                        ForEach(workout.sets) { set in
                            setRowView(set)
                        }
                    }

                    if isEditing {
                        HStack(spacing: 8) {
                            Spacer()

                            Button {
                                isEditing = false
                                inlineError = nil
                            } label: {
                                Text("Cancel")
                                    .font(.system(size: 12.5, weight: .semibold))
                                    .foregroundStyle(palette.foreground)
                                    .padding(.horizontal, 12)
                                    .padding(.vertical, 7)
                                    .background(palette.secondary)
                                    .clipShape(RoundedRectangle(cornerRadius: 8, style: .continuous))
                                    .overlay(
                                        RoundedRectangle(cornerRadius: 8, style: .continuous)
                                            .stroke(palette.border, lineWidth: 1)
                                    )
                            }
                            .buttonStyle(.plain)
                            .disabled(isSaving)

                            Button {
                                Task { await saveChanges() }
                            } label: {
                                HStack(spacing: 6) {
                                    if isSaving {
                                        ProgressView()
                                            .controlSize(.mini)
                                            .tint(palette.accentForeground)
                                    }
                                    Text(isSaving ? "Saving..." : "Save Changes")
                                        .font(.system(size: 12.5, weight: .bold))
                                }
                                .foregroundStyle(palette.accentForeground)
                                .padding(.horizontal, 14)
                                .padding(.vertical, 7)
                                .background(palette.accent)
                                .clipShape(RoundedRectangle(cornerRadius: 8, style: .continuous))
                            }
                            .buttonStyle(.plain)
                            .disabled(isSaving)
                        }
                        .padding(.top, 4)
                    }
                }
            }
        }
        .padding(12)
        .background(palette.background)
        .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: 12, style: .continuous)
                .stroke(palette.border, lineWidth: 1)
        )
        .onDisappear {
            confirmResetTask?.cancel()
        }
    }

    private func setRowView(_ set: WorkoutSetItem) -> some View {
        HStack(alignment: .center, spacing: 8) {
            VStack(alignment: .leading, spacing: 2) {
                HStack(spacing: 5) {
                    Text(set.exercise?.name ?? "Exercise")
                        .font(.system(size: 13, weight: .semibold))
                        .foregroundStyle(palette.foreground)
                        .lineLimit(1)

                    if let badge = set.resolvedSetType.badgeText {
                        Text(badge)
                            .font(.system(size: 9.5, weight: .bold))
                            .foregroundStyle(palette.amber)
                            .padding(.horizontal, 5)
                            .padding(.vertical, 1)
                            .background(palette.amber.opacity(0.15))
                            .clipShape(RoundedRectangle(cornerRadius: 4, style: .continuous))
                    }
                }

                Text("Set \(set.setNumber)")
                    .font(.system(size: 11.5, weight: .medium))
                    .foregroundStyle(palette.mutedForeground)
            }

            Spacer(minLength: 6)

            if isEditing {
                HStack(spacing: 5) {
                    TextField("0", text: weightBinding(for: set))
                        .keyboardType(.decimalPad)
                        .multilineTextAlignment(.trailing)
                        .font(.system(size: 12.5, weight: .semibold, design: .monospaced))
                        .foregroundStyle(palette.foreground)
                        .padding(.horizontal, 6)
                        .padding(.vertical, 5)
                        .frame(width: 58)
                        .background(palette.input)
                        .clipShape(RoundedRectangle(cornerRadius: 6, style: .continuous))
                        .overlay(
                            RoundedRectangle(cornerRadius: 6, style: .continuous)
                                .stroke(palette.border, lineWidth: 1)
                        )

                    Text(unit)
                        .font(.system(size: 11, weight: .medium))
                        .foregroundStyle(palette.mutedForeground)

                    Text("×")
                        .font(.system(size: 12, weight: .semibold))
                        .foregroundStyle(palette.mutedForeground)

                    TextField("0", text: repsBinding(for: set))
                        .keyboardType(.numberPad)
                        .multilineTextAlignment(.trailing)
                        .font(.system(size: 12.5, weight: .semibold, design: .monospaced))
                        .foregroundStyle(palette.foreground)
                        .padding(.horizontal, 6)
                        .padding(.vertical, 5)
                        .frame(width: 44)
                        .background(palette.input)
                        .clipShape(RoundedRectangle(cornerRadius: 6, style: .continuous))
                        .overlay(
                            RoundedRectangle(cornerRadius: 6, style: .continuous)
                                .stroke(palette.border, lineWidth: 1)
                        )

                    Text("reps")
                        .font(.system(size: 11, weight: .medium))
                        .foregroundStyle(palette.mutedForeground)
                }
            } else {
                let baseText = "\(GymloHelpers.formatWeight(set.weight)) \(unit) × \(set.reps) reps"
                let rpeSuffix = set.rpe.map { " @RPE\(GymloHelpers.formatWeight($0))" } ?? ""
                Text(baseText + rpeSuffix)
                    .font(.system(size: 12.5, weight: .semibold, design: .monospaced))
                    .foregroundStyle(palette.foreground)
                    .lineLimit(1)
                    .minimumScaleFactor(0.85)
            }
        }
        .padding(.horizontal, 10)
        .padding(.vertical, 7)
        .background(palette.card)
        .clipShape(RoundedRectangle(cornerRadius: 8, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: 8, style: .continuous)
                .stroke(palette.border, lineWidth: 0.75)
        )
    }

    private func beginEditing() {
        var weights: [String: String] = [:]
        var reps: [String: String] = [:]
        for set in workout.sets {
            weights[set.id] = GymloHelpers.formatWeight(set.weight)
            reps[set.id] = "\(set.reps)"
        }
        draftWeights = weights
        draftReps = reps
        inlineError = nil
        isEditing = true
    }

    private func weightBinding(for set: WorkoutSetItem) -> Binding<String> {
        Binding(
            get: { draftWeights[set.id] ?? GymloHelpers.formatWeight(set.weight) },
            set: { draftWeights[set.id] = $0 }
        )
    }

    private func repsBinding(for set: WorkoutSetItem) -> Binding<String> {
        Binding(
            get: { draftReps[set.id] ?? "\(set.reps)" },
            set: { draftReps[set.id] = $0 }
        )
    }

    @MainActor
    private func saveChanges() async {
        isSaving = true
        inlineError = nil
        defer { isSaving = false }

        let updatedInputs: [PatchWorkoutSetInput] = workout.sets.map { set in
            var copy = set
            if let rawW = draftWeights[set.id]?.trimmingCharacters(in: .whitespacesAndNewlines),
               let parsedW = Double(rawW) {
                copy.weight = max(0, parsedW)
            }
            if let rawR = draftReps[set.id]?.trimmingCharacters(in: .whitespacesAndNewlines),
               let parsedR = Int(rawR) {
                copy.reps = max(0, parsedR)
            }
            return PatchWorkoutSetInput(from: copy)
        }

        var payload = PatchWorkoutPayload()
        payload.sets = updatedInputs

        do {
            _ = try await APIClient.shared.patchWorkout(id: workout.id, payload: payload)
            isEditing = false
            await appState.refreshHistoryAndCardio()
        } catch {
            inlineError = error.localizedDescription
        }
    }

    @MainActor
    private func handleDiscardTap() {
        if confirmDiscard {
            confirmResetTask?.cancel()
            confirmDiscard = false
            Task { await performDelete() }
        } else {
            confirmDiscard = true
            confirmResetTask?.cancel()
            confirmResetTask = Task {
                try? await Task.sleep(nanoseconds: 3_000_000_000)
                if !Task.isCancelled {
                    confirmDiscard = false
                }
            }
        }
    }

    @MainActor
    private func performDelete() async {
        isDeleting = true
        inlineError = nil
        defer { isDeleting = false }

        do {
            try await APIClient.shared.deleteWorkout(id: workout.id)
            await appState.refreshHistoryAndCardio()
        } catch {
            inlineError = error.localizedDescription
        }
    }
}

// MARK: - Cardio History Card

private struct CardioHistoryCardView: View {
    @Environment(AppState.self) private var appState
    @Environment(\.palette) private var palette

    let cardio: CardioSessionItem

    @State private var confirmDelete: Bool = false
    @State private var isDeleting: Bool = false
    @State private var confirmResetTask: Task<Void, Never>?
    @State private var inlineError: String?

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack(spacing: 8) {
                Text(cardio.resolvedActivity.emoji)
                    .font(.system(size: 16))

                Text(cardio.activityType.capitalized)
                    .font(.system(size: 14, weight: .bold))
                    .foregroundStyle(palette.foreground)

                Text(cardio.intensity.uppercased())
                    .font(.system(size: 10, weight: .bold))
                    .foregroundStyle(palette.amber)
                    .padding(.horizontal, 7)
                    .padding(.vertical, 2.5)
                    .background(palette.amber.opacity(0.15))
                    .clipShape(Capsule())
                    .overlay(
                        Capsule()
                            .stroke(palette.amber.opacity(0.45), lineWidth: 1)
                    )

                Spacer()

                Button {
                    handleDeleteTap()
                } label: {
                    HStack(spacing: 4) {
                        if isDeleting {
                            ProgressView()
                                .controlSize(.mini)
                                .tint(palette.destructiveForeground)
                        } else {
                            Image(systemName: "trash")
                                .font(.system(size: 11, weight: .semibold))
                        }
                        if confirmDelete {
                            Text("Confirm?")
                                .font(.system(size: 11.5, weight: .semibold))
                        }
                    }
                    .foregroundStyle(confirmDelete ? palette.destructiveForeground : palette.destructive)
                    .padding(.horizontal, confirmDelete ? 9 : 7)
                    .padding(.vertical, 5)
                    .background(confirmDelete ? palette.destructive : palette.destructive.opacity(0.12))
                    .clipShape(RoundedRectangle(cornerRadius: 7, style: .continuous))
                    .overlay(
                        RoundedRectangle(cornerRadius: 7, style: .continuous)
                            .stroke(palette.destructive.opacity(confirmDelete ? 1.0 : 0.4), lineWidth: 1)
                    )
                }
                .buttonStyle(.plain)
                .disabled(isDeleting)
                .accessibilityLabel(confirmDelete ? "Confirm delete cardio" : "Delete cardio session")
            }

            Text("\(GymloHelpers.formatWeight(cardio.distance)) \(cardio.distanceUnit) • \(cardio.durationMinutes) min (\(GymloHelpers.formatTime(cardio.durationSeconds)))")
                .font(.system(size: 12.5, weight: .medium))
                .foregroundStyle(palette.mutedForeground)

            if let notes = cardio.notes?.trimmingCharacters(in: .whitespacesAndNewlines), !notes.isEmpty {
                Text(notes)
                    .font(.system(size: 12))
                    .italic()
                    .foregroundStyle(palette.mutedForeground)
            }

            if let inlineError {
                Text(inlineError)
                    .font(.system(size: 11.5, weight: .medium))
                    .foregroundStyle(palette.destructive)
            }
        }
        .padding(12)
        .background(palette.background)
        .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: 12, style: .continuous)
                .stroke(palette.border, lineWidth: 1)
        )
        .onDisappear {
            confirmResetTask?.cancel()
        }
    }

    @MainActor
    private func handleDeleteTap() {
        if confirmDelete {
            confirmResetTask?.cancel()
            confirmDelete = false
            Task { await performDelete() }
        } else {
            confirmDelete = true
            confirmResetTask?.cancel()
            confirmResetTask = Task {
                try? await Task.sleep(nanoseconds: 3_000_000_000)
                if !Task.isCancelled {
                    confirmDelete = false
                }
            }
        }
    }

    @MainActor
    private func performDelete() async {
        isDeleting = true
        inlineError = nil
        defer { isDeleting = false }

        do {
            try await APIClient.shared.deleteCardio(id: cardio.id)
            await appState.refreshHistoryAndCardio()
        } catch {
            inlineError = error.localizedDescription
        }
    }
}
