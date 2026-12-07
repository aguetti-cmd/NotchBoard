import AppKit
import EventKit
import Observation
import NotchBoardCore

/// Today's and tomorrow's events, plus reminders due today or overdue.
@MainActor @Observable
final class AgendaService {
    enum Access: Equatable { case unknown, granted, denied }

    struct EventItem: Identifiable, Sendable, Equatable {
        let id: String
        let title: String
        let start: Date
        let end: Date
        let isAllDay: Bool
        let color: RGB
    }

    struct ReminderItem: Identifiable, Sendable, Equatable {
        let id: String
        let title: String
        let due: Date?
        let isOverdue: Bool
    }

    struct RGB: Sendable, Equatable {
        let r, g, b: Double
        init(r: Double, g: Double, b: Double) {
            self.r = r
            self.g = g
            self.b = b
        }
        init(_ cg: CGColor?) {
            let c = cg.flatMap { NSColor(cgColor: $0)?.usingColorSpace(.sRGB) }
            r = Double(c?.redComponent ?? 0.6)
            g = Double(c?.greenComponent ?? 0.6)
            b = Double(c?.blueComponent ?? 0.6)
        }
    }

    private(set) var eventAccess: Access = .unknown
    private(set) var reminderAccess: Access = .unknown
    private(set) var events: [EventItem] = []
    private(set) var reminders: [ReminderItem] = []

    /// Moves forward every 30 s, so countdowns and "Now" stay right while
    /// the panel sits open or the notch shows a countdown.
    private(set) var now = Date()

    /// A timed event starting within 15 minutes, or begun in the last 5.
    var imminent: EventItem? {
        AgendaHighlight.imminent(events, now: now, start: { $0.start }, end: { $0.end }, isAllDay: { $0.isAllDay })
    }

    private let store = EKEventStore()
    private var observer: NSObjectProtocol?
    private var ticker: Task<Void, Never>?

    private func startTicker() {
        guard ticker == nil else { return }
        ticker = Task { [weak self] in
            while !Task.isCancelled {
                try? await Task.sleep(for: .seconds(30))
                guard let self, !Task.isCancelled else { return }
                self.now = Date()
                self.refresh()
            }
        }
    }

    /// `--demo`: fixed events and reminders, no EventKit.
    private(set) var isDemo = false

    func loadDemo(sparse: Bool = false) {
        isDemo = true
        eventAccess = .granted
        reminderAccess = .granted
        events = sparse ? DemoData.sparseEvents() : DemoData.events()
        reminders = sparse ? [] : DemoData.reminders()
        startTicker()
    }

    /// `requestAccess` false reads the current access without showing a
    /// macOS prompt (used by `--snapshot`).
    func start(requestAccess: Bool = true) {
        eventAccess = Self.access(EKEventStore.authorizationStatus(for: .event))
        reminderAccess = Self.access(EKEventStore.authorizationStatus(for: .reminder))
        observer = NotificationCenter.default.addObserver(
            forName: .EKEventStoreChanged, object: store, queue: .main
        ) { [weak self] _ in
            MainActor.assumeIsolated { self?.refresh() }
        }
        if requestAccess { requestAccessIfNeeded() }
        refresh()
        startTicker()
    }

    private static func access(_ status: EKAuthorizationStatus) -> Access {
        switch status {
        case .fullAccess: return .granted
        case .notDetermined: return .unknown
        default: return .denied
        }
    }

    func requestAccessIfNeeded() {
        if eventAccess == .unknown {
            store.requestFullAccessToEvents { @Sendable [weak self] granted, _ in
                Task { @MainActor in
                    self?.eventAccess = granted ? .granted : .denied
                    self?.refresh()
                }
            }
        }
        if reminderAccess == .unknown {
            store.requestFullAccessToReminders { @Sendable [weak self] granted, _ in
                Task { @MainActor in
                    self?.reminderAccess = granted ? .granted : .denied
                    self?.refresh()
                }
            }
        }
    }

    func refresh() {
        guard !isDemo else { return }
        let calendar = Calendar.current
        let now = Date()
        self.now = now
        let startOfToday = calendar.startOfDay(for: now)
        guard let endOfTomorrow = calendar.date(byAdding: .day, value: 2, to: startOfToday),
              let endOfToday = calendar.date(byAdding: .day, value: 1, to: startOfToday)
        else { return }

        if eventAccess == .granted {
            let predicate = store.predicateForEvents(withStart: startOfToday, end: endOfTomorrow, calendars: nil)
            let raw = store.events(matching: predicate)
            // Today before tomorrow, so tomorrow's all-day entries cannot push
            // today's meetings out of the three rows the card shows.
            events = AgendaOrder.sorted(raw.filter { $0.endDate > now }, startOfTomorrow: endOfToday,
                                        start: { $0.startDate }, isAllDay: { $0.isAllDay })
                // The same event often arrives from two calendars (work and iCloud).
                .uniqued { EventKey(title: $0.title ?? "", start: $0.startDate, end: $0.endDate, isAllDay: $0.isAllDay) }
                .map {
                    EventItem(id: $0.eventIdentifier ?? UUID().uuidString,
                              title: $0.title ?? "Untitled",
                              start: $0.startDate, end: $0.endDate,
                              isAllDay: $0.isAllDay,
                              color: RGB($0.calendar?.cgColor))
                }
            if ProcessInfo.processInfo.environment["NOTCHBOARD_DEBUG"] != nil {
                let upcoming = raw.filter { $0.endDate > now }.count
                FileHandle.standardError.write(Data("events upcoming \(upcoming), after merging duplicates \(events.count)\n".utf8))
            }
        } else {
            events = []
        }

        if reminderAccess == .granted {
            let predicate = store.predicateForIncompleteReminders(withDueDateStarting: nil, ending: endOfToday, calendars: nil)
            // EventKit calls this on its own background queue. The closure must be
            // @Sendable (not main-actor isolated), or Swift's runtime check traps.
            store.fetchReminders(matching: predicate) { @Sendable [weak self] found in
                let items = Self.reminderItems(found, startOfToday: startOfToday)
                if ProcessInfo.processInfo.environment["NOTCHBOARD_DEBUG"] != nil {
                    FileHandle.standardError.write(Data("reminders fetched off-main: \(items.count) on \(Thread.isMainThread ? "main" : "background")\n".utf8))
                }
                Task { @MainActor in self?.reminders = items }
            }
        } else {
            reminders = []
        }
    }

    /// Runs on EventKit's queue, so it touches no actor state.
    nonisolated private static func reminderItems(_ found: [EKReminder]?, startOfToday: Date) -> [ReminderItem] {
        (found ?? []).map { r in
            let due = r.dueDateComponents.flatMap { Calendar.current.date(from: $0) }
            return ReminderItem(id: r.calendarItemIdentifier,
                                title: r.title ?? "Untitled",
                                due: due,
                                isOverdue: due.map { $0 < startOfToday } ?? false)
        }
        .sorted { ($0.due ?? .distantFuture) < ($1.due ?? .distantFuture) }
    }

    func complete(_ item: ReminderItem) {
        if isDemo {
            reminders.removeAll { $0.id == item.id }
            return
        }
        guard let reminder = store.calendarItem(withIdentifier: item.id) as? EKReminder else { return }
        reminder.isCompleted = true
        do {
            try store.save(reminder, commit: true)
            reminders.removeAll { $0.id == item.id }
        } catch {
            refresh()
        }
    }

    func openCalendar() {
        if let url = NSWorkspace.shared.urlForApplication(withBundleIdentifier: "com.apple.iCal") {
            NSWorkspace.shared.openApplication(at: url, configuration: .init())
        }
    }

    func openReminders() {
        if let url = NSWorkspace.shared.urlForApplication(withBundleIdentifier: "com.apple.reminders") {
            NSWorkspace.shared.openApplication(at: url, configuration: .init())
        }
    }
}
