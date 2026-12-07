import SwiftUI
import NotchBoardCore

struct WeatherCard: View {
    let weather: WeatherService

    var body: some View {
        let w = weather.snapshot
        Card(title: weather.placeName, symbol: "location.fill",
             tint: w.map { Self.tint(code: $0.code, isDay: $0.isDay) }) {
            if let w {
                let d = WeatherCode.describe(w.code, isDay: w.isDay)
                VStack(alignment: .leading, spacing: 0) {
                    HStack(alignment: .center, spacing: 9) {
                        Image(systemName: d.symbol)
                            .symbolRenderingMode(.multicolor)
                            .font(.system(size: 28))
                            .frame(width: 38)
                        VStack(alignment: .leading, spacing: -1) {
                            Text("\(Int(w.temperature.rounded()))°")
                                .font(.system(size: 30, weight: .semibold, design: .rounded).monospacedDigit())
                            Text(d.label).font(.system(size: 11)).foregroundStyle(Theme.secondary).lineLimit(1)
                        }
                        Spacer(minLength: 0)
                        VStack(alignment: .trailing, spacing: 2) {
                            if let high = w.high, let low = w.low {
                                Text("H \(Int(high.rounded()))°  L \(Int(low.rounded()))°")
                            }
                            Text("Feels \(Int(w.apparent.rounded()))°")
                        }
                        .font(.system(size: 11, weight: .medium).monospacedDigit())
                        .foregroundStyle(Theme.secondary)
                    }
                    if !w.hourly.isEmpty {
                        Spacer(minLength: 6)
                        HourStrip(hours: Array(w.hourly.prefix(5)))
                    }
                }
                .help(weather.errorMessage ?? "Open-Meteo, updated \(w.fetchedAt.formatted(date: .omitted, time: .shortened))")
            } else {
                NoticeView(text: weather.errorMessage ?? "Loading weather…", symbol: "cloud")
            }
        }
    }

    /// A quiet colour for the sky: blue for a clear day, indigo at night,
    /// slate under cloud, deeper blue in rain, violet in a storm.
    static func tint(code: Int, isDay: Bool) -> Color {
        switch code {
        case 0, 1: return isDay ? Color(red: 0.26, green: 0.60, blue: 1.0) : Color(red: 0.36, green: 0.34, blue: 0.86)
        case 2: return isDay ? Color(red: 0.36, green: 0.62, blue: 0.92) : Color(red: 0.38, green: 0.40, blue: 0.76)
        case 3, 45, 48: return Color(red: 0.52, green: 0.60, blue: 0.72)
        case 51...67, 80...82: return Color(red: 0.22, green: 0.48, blue: 0.86)
        case 71...77, 85, 86: return Color(red: 0.72, green: 0.84, blue: 1.0)
        case 95...99: return Color(red: 0.54, green: 0.40, blue: 0.92)
        default: return Color(red: 0.52, green: 0.60, blue: 0.72)
        }
    }
}

/// The next few hours: time, sky, temperature, and the chance of rain when
/// it is worth knowing about.
private struct HourStrip: View {
    let hours: [HourForecast]

    private static let rainBlue = Color(red: 0.45, green: 0.75, blue: 1.0)

    var body: some View {
        let anyRain = hours.contains { ($0.precipitationChance ?? 0) >= 30 }
        HStack(spacing: 0) {
            ForEach(Array(hours.enumerated()), id: \.offset) { _, hour in
                VStack(spacing: 2) {
                    Text(String(format: "%02d", hour.hour))
                        .font(.system(size: 10, weight: .medium).monospacedDigit())
                        .foregroundStyle(Theme.secondary)
                    Image(systemName: WeatherCode.describe(hour.code, isDay: hour.isDay).symbol)
                        .symbolRenderingMode(.multicolor)
                        .font(.system(size: 11))
                        .frame(height: 13)
                    Text("\(Int(hour.temperature.rounded()))°")
                        .font(.system(size: 11, weight: .semibold, design: .rounded).monospacedDigit())
                    if anyRain {
                        let chance = hour.precipitationChance ?? 0
                        Text(chance >= 30 ? "\(chance)%" : " ")
                            .font(.system(size: 10, weight: .semibold).monospacedDigit())
                            .foregroundStyle(Self.rainBlue)
                    }
                }
                .frame(maxWidth: .infinity)
            }
        }
    }
}
