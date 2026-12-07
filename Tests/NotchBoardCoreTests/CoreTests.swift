import Foundation
import Testing
@testable import NotchBoardCore

@Suite struct UsageTests {
    let utc: Calendar = {
        var c = Calendar(identifier: .gregorian)
        c.timeZone = TimeZone(identifier: "UTC")!
        return c
    }()

    func line(id: String, req: String = "r1", session: String = "s1",
              ts: String = "2026-11-16T02:43:41.111Z", output: Int = 10, type: String = "assistant") -> Data {
        Data("""
        {"type":"\(type)","sessionId":"\(session)","requestId":"\(req)","timestamp":"\(ts)","message":{"id":"\(id)","model":"m","usage":{"input_tokens":2,"cache_creation_input_tokens":100,"cache_read_input_tokens":1000,"output_tokens":\(output)}}}
        """.utf8)
    }

    @Test func parsesAssistantLine() throws {
        let r = try #require(UsageLineParser.parse(line(id: "msg_1")))
        #expect(r.key == "msg_1|r1")
        #expect(r.input == 2 && r.cacheCreation == 100 && r.cacheRead == 1000 && r.output == 10)
        #expect(r.sessionId == "s1")
    }

    @Test func ignoresNonAssistantAndJunk() {
        #expect(UsageLineParser.parse(line(id: "x", type: "user")) == nil)
        #expect(UsageLineParser.parse(Data("{\"type\":\"assistant\"}".utf8)) == nil)
        #expect(UsageLineParser.parse(Data("not json \"usage\"".utf8)) == nil)
    }

    @Test func dedupesRepeatedContentBlocks() throws {
        var agg = UsageAggregator()
        let a = try #require(UsageLineParser.parse(line(id: "msg_1")))
        let first = agg.add(a, calendar: utc)
        let repeated = agg.add(a, calendar: utc)
        #expect(first && !repeated)
        let b = try #require(UsageLineParser.parse(line(id: "msg_2", session: "s2", output: 5)))
        agg.add(b, calendar: utc)
        let end = try #require(UsageLineParser.parseDate("2026-11-16T12:00:00Z"))
        let days = agg.days(endingAt: end, count: 2, calendar: utc)
        #expect(days.map(\.day) == ["2026-11-15", "2026-11-16"])
        #expect(days[0].total == 0)
        #expect(days[1].output == 15)
        #expect(days[1].sessions == 2)
        #expect(days[1].responses == 2)
        #expect(days[1].total == 2 * (2 + 100 + 1000) + 15)
    }

    @Test func scannerReadsIncrementallyAndSkipsPartialLines() async throws {
        let dir = FileManager.default.temporaryDirectory.appendingPathComponent("nb-\(UUID().uuidString)")
        try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: dir) }
        let file = dir.appendingPathComponent("s.jsonl")
        let now = Date()
        let ts = now.formatted(.iso8601)
        var body = line(id: "a", ts: ts) + Data("\n".utf8) + line(id: "b", ts: ts)  // second line unterminated
        try body.write(to: file)

        let scanner = UsageScanner(root: dir, calendar: utc)
        var today = await scanner.scan(now: now, dayCount: 1)
        #expect(today.last?.responses == 1)

        body += Data("\n".utf8) + line(id: "a", ts: ts) + Data("\n".utf8)  // finish b, repeat a
        try body.write(to: file)
        today = await scanner.scan(now: now, dayCount: 1)
        #expect(today.last?.responses == 2)
    }
}

@Suite struct MusicTests {
    @Test func parsesPlaying() throws {
        let s = ["playing", "Song, Pt. 2", "Artist", "Album", "245,5", "12.25"].joined(separator: MusicScript.separator)
        let np = try #require(MusicScript.parseState(s))
        #expect(np.state == .playing)
        #expect(np.title == "Song, Pt. 2")
        #expect(np.duration == 245.5)
        #expect(np.position == 12.25)
        #expect(abs(np.progress - 12.25 / 245.5) < 0.0001)
    }

    @Test func parsesStoppedAndRejectsGarbage() {
        #expect(MusicScript.parseState("stopped\n")?.state == .stopped)
        #expect(MusicScript.parseState("playing") == nil)
    }
}

@Suite struct WeatherTests {
    @Test func decodesForecast() throws {
        let json = """
        {"current":{"time":"2026-11-16T10:00","temperature_2m":31.4,"apparent_temperature":36.0,"relative_humidity_2m":68,"weather_code":2,"is_day":1},
         "daily":{"time":["2026-11-16"],"temperature_2m_max":[33.1],"temperature_2m_min":[25.0],"precipitation_probability_max":[40]}}
        """
        let w = try OpenMeteo.decodeForecast(Data(json.utf8))
        #expect(w.temperature == 31.4 && w.humidity == 68 && w.code == 2 && w.isDay)
        #expect(w.high == 33.1 && w.low == 25.0 && w.precipitationChance == 40)
    }

    @Test func decodesForecastWithNullDaily() throws {
        let json = """
        {"current":{"temperature_2m":20,"apparent_temperature":19,"relative_humidity_2m":50,"weather_code":0,"is_day":0},
         "daily":{"temperature_2m_max":[null],"temperature_2m_min":[null],"precipitation_probability_max":[null]}}
        """
        let w = try OpenMeteo.decodeForecast(Data(json.utf8))
        #expect(w.high == nil && w.precipitationChance == nil && !w.isDay)
    }

    @Test func decodesGeocode() throws {
        let json = #"{"results":[{"name":"Chiang Mai","latitude":18.79,"longitude":98.98,"country":"Thailand"}]}"#
        let places = try OpenMeteo.decodeGeocode(Data(json.utf8))
        #expect(places.first?.name == "Chiang Mai")
        #expect(try OpenMeteo.decodeGeocode(Data("{}".utf8)).isEmpty)
        #expect(OpenMeteo.geocodeURL(query: "  ") == nil)
    }

    @Test func mapsCodes() {
        #expect(WeatherCode.describe(0, isDay: false).symbol == "moon.stars.fill")
        #expect(WeatherCode.describe(95, isDay: true).label == "Thunderstorm")
        #expect(WeatherCode.describe(1234, isDay: true).label == "Unknown")
    }
}

@Suite struct AgendaTests {
    @Test func mergesSameEventFromTwoCalendars() {
        let t0 = Date(timeIntervalSince1970: 1_000_000)
        let t1 = t0.addingTimeInterval(3600)
        struct E { let cal: String; let title: String; let start: Date; let end: Date }
        let events = [
            E(cal: "work", title: "Work hours", start: t0, end: t1),
            E(cal: "icloud", title: " work hours ", start: t0, end: t1),   // duplicate
            E(cal: "icloud", title: "Work hours", start: t0, end: t1.addingTimeInterval(60)),  // different end
            E(cal: "work", title: "Standup", start: t0, end: t1),
        ]
        let kept = events.uniqued { EventKey(title: $0.title, start: $0.start, end: $0.end, isAllDay: false) }
        #expect(kept.map(\.cal) == ["work", "icloud", "work"])
        #expect(kept.map(\.title) == ["Work hours", "Work hours", "Standup"])
    }

    @Test func todayComesBeforeTomorrowsAllDayEvents() {
        let midnight = Date(timeIntervalSince1970: 1_000_000)  // start of tomorrow
        struct E { let title: String; let start: Date; let allDay: Bool }
        let events = [
            E(title: "Holiday tomorrow", start: midnight, allDay: true),
            E(title: "Trip tomorrow", start: midnight, allDay: true),
            E(title: "Standup tomorrow", start: midnight.addingTimeInterval(9 * 3600), allDay: false),
            E(title: "Review today", start: midnight.addingTimeInterval(-3 * 3600), allDay: false),
            E(title: "Call today", start: midnight.addingTimeInterval(-6 * 3600), allDay: false),
            E(title: "Leave today", start: midnight.addingTimeInterval(-24 * 3600), allDay: true),
            E(title: "Conference since Monday", start: midnight.addingTimeInterval(-72 * 3600), allDay: true),
        ]
        let sorted = AgendaOrder.sorted(events, startOfTomorrow: midnight, start: \.start, isAllDay: \.allDay)
        #expect(sorted.map(\.title) == [
            "Conference since Monday", "Leave today", "Call today", "Review today",
            "Holiday tomorrow", "Trip tomorrow", "Standup tomorrow",
        ])
        // The card shows three rows: all of them must be today's.
        #expect(sorted.prefix(3).allSatisfy { $0.start < midnight })
    }
}

@Suite struct FormattingTests {
    @Test func compactTokens() {
        #expect(TokenFormat.compact(950) == "950")
        #expect(TokenFormat.compact(12_400) == "12K")
        #expect(TokenFormat.compact(3_100_000) == "3.1M")
        #expect(TokenFormat.compact(1_200_000_000) == "1.2B")
    }

    @Test func clock() {
        #expect(TimeFormat.clock(187.9) == "3:07")
        #expect(TimeFormat.clock(.nan) == "0:00")
    }

    @Test func notchGeometry() {
        let screen = CGRect(x: 0, y: 0, width: 1512, height: 982)
        let g = NotchGeometry.compute(screenFrame: screen, safeAreaTop: 32, leftAuxWidth: 662, rightAuxWidth: 662, menuBarHeight: 24)
        #expect(g.hasNotch && g.notch == CGRect(x: 662, y: 950, width: 188, height: 32))
        let flat = NotchGeometry.compute(screenFrame: screen, safeAreaTop: 0, leftAuxWidth: nil, rightAuxWidth: nil, menuBarHeight: 24)
        #expect(!flat.hasNotch && flat.notch.midX == 756 && flat.notch.maxY == 982)
    }
}

@Suite struct WorldClockTests {
    func at(_ iso: String) -> Date { ISO8601DateFormatter().date(from: iso)! }
    func times(_ iso: String) -> [String] {
        WorldClock.readings(at: at(iso), zones: ClockZone.defaults).map { "\($0.name) \($0.time)" }
    }

    @Test func sameDayWithHalfHourOffset() {
        let r = WorldClock.readings(at: at("2026-11-24T09:05:00Z"), zones: ClockZone.defaults)
        #expect(r.map(\.time) == ["16:05", "14:35", "09:05", "03:05"])
        #expect(r.map(\.dayOffset) == [0, 0, 0, 0])
        #expect(r.map(\.isNight) == [false, false, false, true])
        #expect(r.map(\.isHome) == [true, false, false, false])
        #expect(r[0].weekday == "Tue")
    }

    @Test func dayOffsetsWhenBangkokIsTomorrow() {
        let r = WorldClock.readings(at: at("2026-11-24T18:30:00Z"), zones: ClockZone.defaults)
        #expect(r.map(\.time) == ["01:30", "00:00", "18:30", "12:30"])
        #expect(r.map(\.dayOffset) == [0, 0, -1, -1])
        #expect(r[3].weekday == "Tue" && r[0].weekday == "Wed")
    }

    @Test func clockChangesMoveEuropeAndUSSeparately() {
        // Winter, US summer time only (from 14 March), Europe too (from 28 March).
        #expect(times("2026-11-24T15:00:00Z") == ["Bangkok 22:00", "Bangalore 20:30", "Dublin 15:00", "Austin 09:00"])
        #expect(times("2027-03-16T15:00:00Z") == ["Bangkok 22:00", "Bangalore 20:30", "Dublin 15:00", "Austin 10:00"])
        #expect(times("2027-04-06T15:00:00Z") == ["Bangkok 22:00", "Bangalore 20:30", "Dublin 16:00", "Austin 10:00"])
    }

    @Test func unknownZoneIsDropped() {
        let zones = [ClockZone(name: "Nowhere", identifier: "Mars/Olympus")] + ClockZone.defaults
        let r = WorldClock.readings(at: at("2026-11-24T09:05:00Z"), zones: zones)
        #expect(r.map(\.name) == ["Bangkok", "Bangalore", "Dublin", "Austin"])
        #expect(r[0].isHome)
    }
}

@Suite struct HourlyWeatherTests {
    @Test func keepsOnlyHoursAfterTheCurrentOne() throws {
        let json = """
        {"current":{"time":"2026-12-07T11:15","temperature_2m":32.4,"apparent_temperature":37.5,"relative_humidity_2m":54,"weather_code":51,"is_day":1},
         "hourly":{"time":["2026-12-07T11:00","2026-12-07T12:00","2026-12-07T13:00","2026-12-08T00:00"],
                   "temperature_2m":[32.3,32.8,null,27.1],"weather_code":[51,53,80,0],
                   "precipitation_probability":[25,51,67,null],"is_day":[1,1,1,0]}}
        """
        let w = try OpenMeteo.decodeForecast(Data(json.utf8))
        // 11:00 is the current hour; 13:00 has no temperature.
        #expect(w.hourly.map(\.hour) == [12, 0])
        #expect(w.hourly[0].temperature == 32.8 && w.hourly[0].code == 53 && w.hourly[0].precipitationChance == 51)
        #expect(w.hourly[1].isDay == false && w.hourly[1].precipitationChance == nil)
    }

    @Test func noHourlyBlockGivesNoHours() throws {
        let json = """
        {"current":{"temperature_2m":20,"apparent_temperature":19,"relative_humidity_2m":50,"weather_code":0,"is_day":0}}
        """
        #expect(try OpenMeteo.decodeForecast(Data(json.utf8)).hourly.isEmpty)
    }

    @Test func forecastURLAsksForHours() {
        let url = OpenMeteo.forecastURL(for: .bangkok).absoluteString
        #expect(url.contains("hourly=temperature_2m") && url.contains("forecast_hours=7"))
    }
}

@Suite struct RelativeTimeTests {
    @Test func compact() {
        #expect(RelativeTime.compact(-30) == "now")
        #expect(RelativeTime.compact(59) == "now")
        #expect(RelativeTime.compact(60) == "1m")
        #expect(RelativeTime.compact(42 * 60 + 50) == "42m")
        #expect(RelativeTime.compact(3600) == "1h")
        #expect(RelativeTime.compact(80 * 60) == "1h 20m")
        #expect(RelativeTime.compact(3 * 3600 + 40 * 60) == "3h")
    }

    @Test func until() {
        #expect(RelativeTime.until(10) == "now")
        #expect(RelativeTime.until(9 * 60) == "in 9m")
    }
}

@Suite struct AgendaHighlightTests {
    struct Item: Equatable { let name: String; let start: Date; let end: Date; var allDay = false }
    let now = Date(timeIntervalSince1970: 1_800_000_000)

    func pick(_ items: [Item]) -> String? {
        AgendaHighlight.imminent(items, now: now, start: { $0.start }, end: { $0.end }, isAllDay: { $0.allDay })?.name
    }

    func item(_ name: String, in minutes: Double, length: Double = 30, allDay: Bool = false) -> Item {
        let start = now.addingTimeInterval(minutes * 60)
        return Item(name: name, start: start, end: start.addingTimeInterval(length * 60), allDay: allDay)
    }

    @Test func picksTheSoonestWithinFifteenMinutes() {
        #expect(pick([item("later", in: 40), item("soon", in: 12), item("sooner", in: 4)]) == "sooner")
        #expect(pick([item("later", in: 16)]) == nil)
    }

    @Test func justStartedCountsUntilTheGraceRunsOut() {
        #expect(pick([item("started", in: -3)]) == "started")
        #expect(pick([item("well under way", in: -6)]) == nil)
        // Started within the grace but already over.
        #expect(pick([item("blip", in: -4, length: 2)]) == nil)
    }

    @Test func allDayEventsAreIgnored() {
        #expect(pick([item("holiday", in: 5, allDay: true)]) == nil)
    }
}

@Suite struct SeekTests {
    @Test func seekScriptUsesAPointAndClamps() {
        #expect(MusicScript.seek(to: 97.25).hasSuffix("set player position to 97.2")
                || MusicScript.seek(to: 97.25).hasSuffix("set player position to 97.3"))
        #expect(MusicScript.seek(to: -5).hasSuffix("set player position to 0.0"))
        #expect(MusicScript.seek(to: .nan).hasSuffix("set player position to 0.0"))
    }
}

@Suite struct PanelMaterialMigrationTests {
    func map(_ enabled: Bool?, _ style: String?, _ amount: Double?) -> String {
        PanelMaterialMigration.map(enabled: enabled, style: style, amount: amount)
    }

    @Test func freshInstallGetsSmoke() {
        #expect(map(nil, nil, nil) == "smoke")
    }

    @Test func glassOffOrNearlySolidGetsBlack() {
        #expect(map(false, "clear", 1.0) == "black")
        #expect(map(true, "regular", 0) == "black")
        #expect(map(true, "clear", 0.1) == "black")
    }

    @Test func clearOrStrongRegularGetsGlass() {
        #expect(map(true, "clear", 1.0) == "glass")
        #expect(map(true, "regular", 0.75) == "glass")
    }

    @Test func middleRegularGetsSmoke() {
        #expect(map(true, "regular", 0.4) == "smoke")
    }

    @Test func missingKeysTakeTheOldDefaults() {
        // Only the style was ever written: on and 0.75 were the old defaults.
        #expect(map(nil, "clear", nil) == "glass")
        #expect(map(nil, nil, 0.4) == "smoke")
        #expect(map(true, nil, nil) == "glass")
    }
}
