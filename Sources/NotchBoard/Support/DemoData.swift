import AppKit

/// Sample content for `--demo`: lets the panel be seen and photographed with
/// every card filled, without Calendar, Reminders or Music access.
@MainActor
enum DemoData {
    static func events(now: Date = .now) -> [AgendaService.EventItem] {
        let calendar = Calendar.current
        let tomorrow = calendar.date(byAdding: .day, value: 1, to: calendar.startOfDay(for: now)) ?? now
        func item(_ id: String, _ title: String, _ start: Date, minutes: Double,
                  _ color: AgendaService.RGB) -> AgendaService.EventItem {
            .init(id: id, title: title, start: start, end: start.addingTimeInterval(minutes * 60),
                  isAllDay: false, color: color)
        }
        let teal = AgendaService.RGB(r: 0.33, g: 0.80, b: 0.73)
        let orange = AgendaService.RGB(r: 1.0, g: 0.62, b: 0.24)
        let purple = AgendaService.RGB(r: 0.70, g: 0.52, b: 1.0)
        return [
            item("d1", "Delivery sync", now.addingTimeInterval(-12 * 60), minutes: 30, teal),
            item("d2", "Client review: Q1 roadmap", now.addingTimeInterval(9 * 60), minutes: 45, orange),
            item("d3", "1:1 with Priya", now.addingTimeInterval(170 * 60), minutes: 30, purple),
            item("d4", "Sprint planning", tomorrow.addingTimeInterval(9.5 * 3600), minutes: 60, teal),
            item("d5", "Vendor call", tomorrow.addingTimeInterval(14 * 3600), minutes: 30, orange),
        ]
    }

    static func reminders(now: Date = .now) -> [AgendaService.ReminderItem] {
        [
            .init(id: "r1", title: "Send weekly status", due: now.addingTimeInterval(-86_400), isOverdue: true),
            .init(id: "r2", title: "Book Chiang Mai flights", due: now, isOverdue: false),
            .init(id: "r3", title: "Renew domain", due: now, isOverdue: false),
            .init(id: "r4", title: "Reply to Marco", due: now, isOverdue: false),
        ]
    }

    /// Sparse sample data for `--demo --sparse`: nothing playing, one event
    /// tomorrow and no reminders. The state most empty-looking in real use.
    static func sparseEvents(now: Date = .now) -> [AgendaService.EventItem] {
        let calendar = Calendar.current
        let tomorrow = calendar.date(byAdding: .day, value: 1, to: calendar.startOfDay(for: now)) ?? now
        let start = tomorrow.addingTimeInterval(14 * 3600)
        return [.init(id: "s1", title: "Work hours", start: start, end: start.addingTimeInterval(4 * 3600),
                      isAllDay: false, color: AgendaService.RGB(r: 0.70, g: 0.52, b: 1.0))]
    }

    /// A stand-in desktop for `--snapshot --backdrop` and `--backdrop-window`:
    /// "light" is a white document window, "dark" a dark editor, "busy" a
    /// bright photo-like mix. "white" is plain white with nothing on it, the
    /// worst case for text contrast, used to measure the panel's darkness.
    static func backdrop(_ kind: String, size: CGSize) -> NSImage {
        NSImage(size: size, flipped: true) { rect in
            if kind == "white" {
                NSColor.white.setFill()
                rect.fill()
                return true
            }
            let dark = kind == "dark"
            if kind == "busy" {
                NSGradient(colors: [
                    NSColor(red: 1.0, green: 0.78, blue: 0.30, alpha: 1),
                    NSColor(red: 0.98, green: 0.36, blue: 0.42, alpha: 1),
                    NSColor(red: 0.30, green: 0.52, blue: 0.98, alpha: 1),
                    NSColor(red: 0.20, green: 0.80, blue: 0.70, alpha: 1),
                ])?.draw(in: rect, angle: 25)
                NSColor.white.setFill()
                for i in 0..<7 {
                    let d = CGFloat(40 + i * 22)
                    NSBezierPath(ovalIn: CGRect(x: CGFloat(60 + i * 115), y: CGFloat(40 + (i % 3) * 95), width: d, height: d)).fill()
                }
            } else {
                (dark ? NSColor(white: 0.12, alpha: 1) : NSColor.white).setFill()
                rect.fill()
            }
            // Lines of "text", as a document or editor would show.
            (dark ? NSColor(white: 0.85, alpha: 1) : NSColor(white: 0.1, alpha: 1)).setFill()
            var y: CGFloat = 46
            var row = 0
            while y < size.height - 10 {
                let width = size.width * (0.45 + 0.4 * CGFloat((row * 37) % 10) / 10)
                CGRect(x: 60, y: y, width: width, height: kind == "busy" ? 3 : 7).fill()
                y += 22
                row += 1
            }
            NSColor.systemBlue.setFill()
            CGRect(x: size.width - 300, y: 120, width: 220, height: 130).fill()
            return true
        }
    }

    /// A warm abstract cover, drawn in code so the repo ships no image files.
    static func artwork() -> NSImage {
        let size = CGSize(width: 300, height: 300)
        return NSImage(size: size, flipped: false) { rect in
            NSGradient(colors: [
                NSColor(red: 0.98, green: 0.45, blue: 0.22, alpha: 1),
                NSColor(red: 0.80, green: 0.18, blue: 0.48, alpha: 1),
                NSColor(red: 0.20, green: 0.12, blue: 0.45, alpha: 1),
            ])?.draw(in: rect, angle: -60)
            NSColor(red: 1.0, green: 0.85, blue: 0.45, alpha: 0.9).setFill()
            NSBezierPath(ovalIn: CGRect(x: 170, y: 160, width: 90, height: 90)).fill()
            NSColor(white: 0.05, alpha: 0.55).setFill()
            let hills = NSBezierPath()
            hills.move(to: CGPoint(x: 0, y: 0))
            hills.line(to: CGPoint(x: 0, y: 90))
            hills.curve(to: CGPoint(x: 300, y: 70), controlPoint1: CGPoint(x: 90, y: 170), controlPoint2: CGPoint(x: 190, y: 20))
            hills.line(to: CGPoint(x: 300, y: 0))
            hills.close()
            hills.fill()
            return true
        }
    }
}
