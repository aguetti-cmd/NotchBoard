import Foundation
import Observation

/// Shared state for the notch and the settings window.
@MainActor @Observable
final class AppModel {
    let preferences = Preferences()
    let music = MusicService()
    let agenda = AgendaService()
    let weather: WeatherService
    let usage = UsageService()

    var isExpanded = false {
        didSet { music.fastPolling = isExpanded }
    }
    var isPinned = false
    /// Held open while Settings is on screen, so appearance changes show live.
    var isPreviewing = false
    /// A timed event about to start, when the notch should flag it.
    var imminentEvent: AgendaService.EventItem? {
        preferences.showNextEvent ? agenda.imminent : nil
    }
    /// The closed notch grows side wings for music or an imminent event.
    var showsWings: Bool { music.isPlaying || imminentEvent != nil }

    /// Set by the AppDelegate; called from the panel's gear button.
    @ObservationIgnored var openSettings: () -> Void = {}

    init() {
        weather = WeatherService(preferences: preferences)
    }

    /// `interactive` false starts every service without macOS permission
    /// prompts; cards then show whatever access already exists.
    /// `demo` fills Music and Agenda with fixed sample data instead, for
    /// screenshots and layout work; it touches neither Music nor EventKit.
    /// `sparse` makes that sample data nearly empty.
    func start(interactive: Bool = true, demo: Bool = false, sparse: Bool = false) {
        if demo {
            music.loadDemo(sparse: sparse)
            agenda.loadDemo(sparse: sparse)
        } else {
            music.promptsAllowed = interactive
            music.start()
            agenda.start(requestAccess: interactive)
        }
        weather.start()
        if preferences.showUsage { usage.start() }
    }

    func refreshAll() {
        Task {
            await music.refresh()
            agenda.refresh()
            await weather.refresh()
            await usage.refresh()
        }
    }
}
