import SwiftUI
import NotchBoardCore

/// Leads with output tokens: what Claude wrote today. The grand total is
/// almost all cache reads, so it sits in the small print.
struct UsageCard: View {
    let usage: UsageService

    var body: some View {
        Card(title: "Claude today", symbol: "sparkle") {
            if !usage.logsFound {
                NoticeView(text: "No Claude Code logs on this Mac.")
            } else if let today = usage.today {
                HStack(alignment: .bottom, spacing: 10) {
                    VStack(alignment: .leading, spacing: 1) {
                        HStack(alignment: .firstTextBaseline, spacing: 4) {
                            Text(TokenFormat.compact(today.output))
                                .font(.system(size: 22, weight: .semibold, design: .rounded).monospacedDigit())
                                .contentTransition(.numericText())
                            Text("out")
                                .font(.system(size: 11, weight: .medium))
                                .foregroundStyle(Theme.secondary)
                        }
                        Text("\(today.sessions) session\(today.sessions == 1 ? "" : "s") · \(TokenFormat.compact(today.total)) total")
                            .font(.system(size: 11, weight: .medium))
                            .foregroundStyle(Theme.secondary)
                            .lineLimit(1)
                            .minimumScaleFactor(0.85)
                    }
                    Spacer(minLength: 0)
                    WeekBars(days: usage.days)
                }
                .help("Output tokens on this Mac today. Total counts everything read or written, cache reads included. From ~/.claude/projects.")
            } else {
                NoticeView(text: "Reading logs…")
            }
        }
    }
}

/// Seven bars of output tokens, oldest to today, scaled to the busiest day.
private struct WeekBars: View {
    let days: [DayUsage]

    var body: some View {
        let peak = max(days.map(\.output).max() ?? 0, 1)
        HStack(alignment: .bottom, spacing: 3) {
            ForEach(Array(days.enumerated()), id: \.element.id) { index, day in
                let isToday = index == days.count - 1
                Capsule()
                    .fill(isToday ? AnyShapeStyle(Theme.accent) : AnyShapeStyle(Color.white.opacity(0.30)))
                    .frame(width: 6, height: max(3, 30 * CGFloat(day.output) / CGFloat(peak)))
                    .help("\(day.day): \(TokenFormat.compact(day.output)) out, \(TokenFormat.compact(day.total)) total")
            }
        }
        .frame(height: 30, alignment: .bottom)
    }
}
