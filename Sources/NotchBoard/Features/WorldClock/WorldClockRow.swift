import SwiftUI
import NotchBoardCore

/// A slim row of local times. The first place is home; other places show
/// their weekday when their date differs from home.
struct WorldClockRow: View {
    let zones: [ClockZone]

    var body: some View {
        TimelineView(.everyMinute) { context in
            let readings = WorldClock.readings(at: context.date, zones: zones)
            HStack(spacing: 0) {
                ForEach(Array(readings.enumerated()), id: \.offset) { index, reading in
                    ClockItem(reading: reading)
                        .frame(maxWidth: .infinity)
                }
            }
            .padding(.horizontal, 6)
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .surface(radius: 16)
        }
    }
}

private struct ClockItem: View {
    let reading: ClockReading

    var body: some View {
        HStack(spacing: 6) {
            if reading.isHome {
                Circle().fill(Theme.accent).frame(width: 5, height: 5)
            }
            Text(reading.name)
                .font(.system(size: 11, weight: .medium))
                .foregroundStyle(reading.isHome ? Theme.accent : Theme.secondary)
            Text(reading.time)
                .font(.system(size: 13, weight: .semibold, design: .rounded).monospacedDigit())
            if reading.dayOffset != 0 {
                Text(reading.weekday)
                    .font(.system(size: 10, weight: .medium))
                    .foregroundStyle(Theme.secondary)
            }
            Image(systemName: reading.isNight ? "moon.fill" : "sun.max.fill")
                .font(.system(size: 10, weight: .semibold))
                .foregroundStyle(Theme.secondary)
        }
        .lineLimit(1)
        .help(helpText)
    }

    private var helpText: String {
        let day = reading.dayOffset == 0 ? "today" : (reading.dayOffset > 0 ? "tomorrow" : "yesterday")
        return "\(reading.name): \(reading.weekday) \(reading.time), \(day) relative to home"
    }
}
