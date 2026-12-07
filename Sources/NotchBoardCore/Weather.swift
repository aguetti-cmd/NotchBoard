import Foundation

public struct WeatherSnapshot: Sendable, Equatable {
    public let temperature: Double
    public let apparent: Double
    public let humidity: Int
    public let code: Int
    public let isDay: Bool
    public let high: Double?
    public let low: Double?
    public let precipitationChance: Int?
    /// The hours after the current one, soonest first. Empty when the
    /// service sent none.
    public let hourly: [HourForecast]
    public let fetchedAt: Date
}

/// One coming hour at the place, in the place's own local time.
public struct HourForecast: Sendable, Equatable {
    /// 0 to 23.
    public let hour: Int
    public let temperature: Double
    public let code: Int
    public let isDay: Bool
    public let precipitationChance: Int?
}

public struct Place: Sendable, Equatable, Codable {
    public let name: String
    public let latitude: Double
    public let longitude: Double
    public let country: String?

    public init(name: String, latitude: Double, longitude: Double, country: String? = nil) {
        self.name = name
        self.latitude = latitude
        self.longitude = longitude
        self.country = country
    }

    public static let bangkok = Place(name: "Bangkok", latitude: 13.7563, longitude: 100.5018, country: "Thailand")
}

/// Open-Meteo: free, no API key. https://open-meteo.com
public enum OpenMeteo {
    public static func forecastURL(for place: Place) -> URL {
        var c = URLComponents(string: "https://api.open-meteo.com/v1/forecast")!
        c.queryItems = [
            .init(name: "latitude", value: String(format: "%.4f", place.latitude)),
            .init(name: "longitude", value: String(format: "%.4f", place.longitude)),
            .init(name: "current", value: "temperature_2m,apparent_temperature,relative_humidity_2m,weather_code,is_day"),
            .init(name: "daily", value: "temperature_2m_max,temperature_2m_min,precipitation_probability_max"),
            .init(name: "hourly", value: "temperature_2m,weather_code,precipitation_probability,is_day"),
            .init(name: "forecast_days", value: "1"),
            // The current hour plus the six after it.
            .init(name: "forecast_hours", value: "7"),
            .init(name: "timezone", value: "auto"),
        ]
        return c.url!
    }

    public static func geocodeURL(query: String) -> URL? {
        let trimmed = query.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return nil }
        var c = URLComponents(string: "https://geocoding-api.open-meteo.com/v1/search")!
        c.queryItems = [
            .init(name: "name", value: trimmed),
            .init(name: "count", value: "5"),
            .init(name: "language", value: "en"),
            .init(name: "format", value: "json"),
        ]
        return c.url
    }

    private struct ForecastResponse: Decodable {
        struct Current: Decodable {
            let time: String?
            let temperature_2m: Double
            let apparent_temperature: Double
            let relative_humidity_2m: Double
            let weather_code: Int
            let is_day: Int
        }
        struct Daily: Decodable {
            let temperature_2m_max: [Double?]?
            let temperature_2m_min: [Double?]?
            let precipitation_probability_max: [Double?]?
        }
        struct Hourly: Decodable {
            let time: [String]
            let temperature_2m: [Double?]?
            let weather_code: [Int?]?
            let precipitation_probability: [Double?]?
            let is_day: [Int?]?
        }
        let current: Current
        let daily: Daily?
        let hourly: Hourly?
    }

    /// Hours strictly after the current one. Times are local ISO strings
    /// ("2026-12-07T11:00"), so the hour prefix compares as text.
    private static func comingHours(_ h: ForecastResponse.Hourly?, after currentTime: String?) -> [HourForecast] {
        guard let h else { return [] }
        let currentHour = currentTime.map { String($0.prefix(13)) }
        var out: [HourForecast] = []
        for (i, time) in h.time.enumerated() {
            guard time.count >= 13, let hour = Int(time.dropFirst(11).prefix(2)) else { continue }
            if let currentHour, String(time.prefix(13)) <= currentHour { continue }
            func at<T>(_ list: [T?]?) -> T? { list.flatMap { i < $0.count ? $0[i] : nil } }
            guard let temperature = at(h.temperature_2m), let code = at(h.weather_code) else { continue }
            out.append(HourForecast(
                hour: hour,
                temperature: temperature,
                code: code,
                isDay: (at(h.is_day) ?? 1) == 1,
                precipitationChance: at(h.precipitation_probability).map { Int($0.rounded()) }
            ))
        }
        return out
    }

    private struct GeocodeResponse: Decodable {
        struct Result: Decodable {
            let name: String
            let latitude: Double
            let longitude: Double
            let country: String?
        }
        let results: [Result]?
    }

    public static func decodeForecast(_ data: Data, fetchedAt: Date = .now) throws -> WeatherSnapshot {
        let r = try JSONDecoder().decode(ForecastResponse.self, from: data)
        return WeatherSnapshot(
            temperature: r.current.temperature_2m,
            apparent: r.current.apparent_temperature,
            humidity: Int(r.current.relative_humidity_2m.rounded()),
            code: r.current.weather_code,
            isDay: r.current.is_day == 1,
            high: r.daily?.temperature_2m_max?.first ?? nil,
            low: r.daily?.temperature_2m_min?.first ?? nil,
            precipitationChance: (r.daily?.precipitation_probability_max?.first ?? nil).map { Int($0.rounded()) },
            hourly: comingHours(r.hourly, after: r.current.time),
            fetchedAt: fetchedAt
        )
    }

    public static func decodeGeocode(_ data: Data) throws -> [Place] {
        let r = try JSONDecoder().decode(GeocodeResponse.self, from: data)
        return (r.results ?? []).map {
            Place(name: $0.name, latitude: $0.latitude, longitude: $0.longitude, country: $0.country)
        }
    }
}

/// WMO weather interpretation codes, as used by Open-Meteo.
public enum WeatherCode {
    public static func describe(_ code: Int, isDay: Bool) -> (symbol: String, label: String) {
        switch code {
        case 0: return (isDay ? "sun.max.fill" : "moon.stars.fill", "Clear")
        case 1: return (isDay ? "sun.max.fill" : "moon.fill", "Mostly clear")
        case 2: return (isDay ? "cloud.sun.fill" : "cloud.moon.fill", "Partly cloudy")
        case 3: return ("cloud.fill", "Overcast")
        case 45, 48: return ("cloud.fog.fill", "Fog")
        case 51, 53, 55: return ("cloud.drizzle.fill", "Drizzle")
        case 56, 57: return ("cloud.sleet.fill", "Freezing drizzle")
        case 61: return ("cloud.rain.fill", "Light rain")
        case 63: return ("cloud.rain.fill", "Rain")
        case 65: return ("cloud.heavyrain.fill", "Heavy rain")
        case 66, 67: return ("cloud.sleet.fill", "Freezing rain")
        case 71, 73, 75, 77: return ("cloud.snow.fill", "Snow")
        case 80, 81: return ("cloud.sun.rain.fill", "Showers")
        case 82: return ("cloud.heavyrain.fill", "Heavy showers")
        case 85, 86: return ("cloud.snow.fill", "Snow showers")
        case 95: return ("cloud.bolt.rain.fill", "Thunderstorm")
        case 96, 99: return ("cloud.bolt.rain.fill", "Thunderstorm, hail")
        default: return ("cloud.fill", "Unknown")
        }
    }
}
