import SwiftUI
import NotchBoardCore

struct AgendaCard: View {
    let agenda: AgendaService

    private static let maxEvents = 4
    private static let maxReminders = 3

    /// Events still to come or running, as of the service's clock.
    private var upcoming: [AgendaService.EventItem] {
        agenda.events.filter { $0.end > agenda.now }
    }

    var body: some View {
        let hidden = agenda.eventAccess == .granted ? max(upcoming.count - Self.maxEvents, 0) : 0
        Card(title: "Agenda", symbol: "calendar", note: hidden > 0 ? "+\(hidden) more" : nil,
             action: agenda.openCalendar) {
            if dayIsClear {
                NoticeView(text: "Your day is clear", symbol: "calendar",
                           detail: "No events or reminders due")
            } else {
                VStack(alignment: .leading, spacing: 0) {
                    events
                    // Reminders sit at the foot of the card, so a short day
                    // spreads out instead of leaving one empty block below.
                    Spacer(minLength: 8)
                    SectionRule(title: "Reminders", note: reminderNote, action: agenda.openReminders)
                        .padding(.bottom, 7)
                    reminders
                }
            }
        }
    }

    /// Both sections granted and empty: one centred state instead of two
    /// "nothing" lines.
    private var dayIsClear: Bool {
        agenda.eventAccess == .granted && agenda.reminderAccess == .granted
            && upcoming.isEmpty && agenda.reminders.isEmpty
    }

    private var reminderNote: String? {
        guard agenda.reminderAccess == .granted else { return nil }
        let hidden = agenda.reminders.count - Self.maxReminders
        return hidden > 0 ? "+\(hidden) more" : nil
    }

    @ViewBuilder private var events: some View {
        switch agenda.eventAccess {
        case .unknown:
            NoticeView(text: "Calendar access needed.", buttonTitle: "Allow", action: agenda.requestAccessIfNeeded)
        case .denied:
            NoticeView(text: "Calendar access is off.", buttonTitle: "Open Settings") { SystemSettings.open("Privacy_Calendars") }
        case .granted:
            let now = agenda.now
            let shown = Array(upcoming.prefix(Self.maxEvents))
            let today = shown.filter { Calendar.current.isDate($0.start, inSameDayAs: now) || $0.start <= now }
            let tomorrow = shown.filter { !today.contains($0) }
            // With room to spare, each event also shows when it ends, which
            // fills a short day with something useful instead of blank space.
            let detailed = shown.count <= 2
            VStack(alignment: .leading, spacing: detailed ? 8 : 6) {
                if today.isEmpty {
                    AllDoneLine(text: "Nothing left today")
                } else {
                    // Heading only needed when tomorrow is also listed.
                    if !tomorrow.isEmpty { DayHeading(title: "Today") }
                    ForEach(today) { EventRow(event: $0, now: now, detailed: detailed) }
                }
                if !tomorrow.isEmpty {
                    DayHeading(title: "Tomorrow")
                    ForEach(tomorrow) { EventRow(event: $0, now: now, detailed: detailed) }
                }
            }
        }
    }

    @ViewBuilder private var reminders: some View {
        switch agenda.reminderAccess {
        case .unknown:
            NoticeView(text: "Reminders access needed.", buttonTitle: "Allow", action: agenda.requestAccessIfNeeded)
        case .denied:
            NoticeView(text: "Reminders access is off.", buttonTitle: "Open Settings") { SystemSettings.open("Privacy_Reminders") }
        case .granted:
            if agenda.reminders.isEmpty {
                AllDoneLine(text: "None due")
            } else {
                VStack(alignment: .leading, spacing: 6) {
                    ForEach(agenda.reminders.prefix(Self.maxReminders)) { item in
                        ReminderRow(item: item) { agenda.complete(item) }
                    }
                }
            }
        }
    }
}

private struct EventRow: View {
    let event: AgendaService.EventItem
    let now: Date
    var detailed = false

    private var isNow: Bool { !event.isAllDay && event.start <= now && event.end > now }

    var body: some View {
        HStack(alignment: detailed ? .top : .center, spacing: 8) {
            RoundedRectangle(cornerRadius: 1.5)
                .fill(Color(red: event.color.r, green: event.color.g, blue: event.color.b))
                .frame(width: 3, height: detailed ? 34 : 16)
            Group {
                if isNow {
                    Text("Now")
                        .font(.system(size: 10, weight: .semibold))
                        .foregroundStyle(Theme.accent)
                        .padding(.horizontal, 6).padding(.vertical, 1.5)
                        .background(Theme.accent.opacity(0.2), in: Capsule())
                } else {
                    Text(event.isAllDay ? "All day" : event.start.formatted(date: .omitted, time: .shortened))
                        .font(.system(size: 11, weight: .medium).monospacedDigit())
                        .foregroundStyle(Theme.secondary)
                        .lineLimit(1)
                        .minimumScaleFactor(0.8)
                }
            }
            .frame(width: 44, alignment: .leading)
            VStack(alignment: .leading, spacing: 3) {
                Text(event.title).font(.system(size: 13)).lineLimit(1)
                if detailed, let span {
                    Text(span)
                        .font(.system(size: 11, weight: .medium).monospacedDigit())
                        .foregroundStyle(Theme.secondary)
                        .lineLimit(1)
                }
            }
            Spacer(minLength: 4)
            if let hint {
                Text(hint)
                    .font(.system(size: 11, weight: .medium).monospacedDigit())
                    .foregroundStyle(isSoon ? Theme.accent : Theme.secondary)
                    .lineLimit(1)
                    .fixedSize()
            }
        }
        .help(helpText)
    }

    /// "Until 18:00 · 4h", for the detailed row.
    private var span: String? {
        guard !event.isAllDay else { return nil }
        let end = event.end.formatted(date: .omitted, time: .shortened)
        return "Until \(end) · " + RelativeTime.compact(event.end.timeIntervalSince(event.start))
    }

    /// Running, or starting within 15 minutes: worth the accent colour.
    private var isSoon: Bool {
        isNow || (!event.isAllDay && event.start > now && event.start.timeIntervalSince(now) <= 15 * 60)
    }

    /// Time left on a running event; a countdown for one starting within two hours.
    private var hint: String? {
        guard !event.isAllDay else { return nil }
        if isNow { return RelativeTime.compact(event.end.timeIntervalSince(now)) + " left" }
        let wait = event.start.timeIntervalSince(now)
        return wait <= 2 * 3600 ? RelativeTime.until(wait) : nil
    }

    private var helpText: String {
        if event.isAllDay { return "\(event.title), all day" }
        let range = event.start.formatted(date: .omitted, time: .shortened) + " to "
            + event.end.formatted(date: .omitted, time: .shortened)
        return "\(event.title), \(range)"
    }
}

private struct DayHeading: View {
    let title: String

    var body: some View {
        Text(title)
            .font(.system(size: 10, weight: .semibold))
            .foregroundStyle(Theme.tertiary)
            .padding(.top, 1)
    }
}

/// A calm "nothing here" line with a teal check, for an empty section.
private struct AllDoneLine: View {
    let text: String

    var body: some View {
        HStack(spacing: 7) {
            Image(systemName: "checkmark.circle")
                .font(.system(size: 12, weight: .medium))
                .foregroundStyle(Theme.accent.opacity(0.7))
            Text(text)
                .font(.system(size: 12))
                .foregroundStyle(Theme.secondary)
        }
    }
}

/// A labelled hairline between the two halves of the card.
private struct SectionRule: View {
    let title: String
    var note: String? = nil
    var action: (() -> Void)? = nil

    var body: some View {
        HStack(spacing: 6) {
            Text(title)
                .font(.system(size: 10, weight: .semibold))
            Rectangle().fill(Theme.hairline).frame(height: 0.5)
            if let note, let action {
                Button(note, action: action)
                    .buttonStyle(.plain)
                    .font(.system(size: 10, weight: .medium))
                    .foregroundStyle(Theme.secondary)
            }
        }
        .foregroundStyle(Theme.tertiary)
    }
}

private struct ReminderRow: View {
    let item: AgendaService.ReminderItem
    let onComplete: () -> Void
    @State private var hovering = false

    var body: some View {
        HStack(spacing: 8) {
            Button(action: onComplete) {
                Image(systemName: hovering ? "checkmark.circle.fill" : "circle")
                    .font(.system(size: 13))
                    .foregroundStyle(hovering ? Theme.accent : Theme.secondary)
                    .contentTransition(.symbolEffect(.replace))
            }
            .buttonStyle(.plain)
            .onHover { hovering = $0 }
            .help("Mark complete")
            Text(item.title).font(.system(size: 13)).lineLimit(1)
            Spacer(minLength: 4)
            if item.isOverdue {
                Text("overdue")
                    .font(.system(size: 10, weight: .semibold))
                    .foregroundStyle(.orange)
                    .padding(.horizontal, 6).padding(.vertical, 1.5)
                    .background(Color.orange.opacity(0.16), in: Capsule())
            }
        }
    }
}
