import Foundation
import Observation
import NotchBoardCore
import ServiceManagement

@MainActor @Observable
final class Preferences {
    private let defaults = UserDefaults.standard

    var place: Place {
        didSet {
            if let data = try? JSONEncoder().encode(place) { defaults.set(data, forKey: "place") }
        }
    }

    var showUsage: Bool {
        didSet { defaults.set(showUsage, forKey: "showUsage") }
    }

    /// Flag a timed event on the closed notch shortly before it starts.
    var showNextEvent: Bool {
        didSet { defaults.set(showNextEvent, forKey: "showNextEvent") }
    }

    /// World clock places, home first. Fixed for now; no Settings UI yet.
    let clockZones = ClockZone.defaults

    /// The open panel's surface. The collapsed notch is always solid black.
    enum PanelMaterial: String, CaseIterable, Identifiable {
        /// Solid black, no glass.
        case black
        /// Frosted glass kept dark: the desktop shows only as soft colour.
        case smoke
        /// Frosted glass with more of the desktop's colour through it.
        case glass

        var id: String { rawValue }
        var title: String { rawValue.capitalized }
        var isGlass: Bool { self != .black }
    }

    var panelMaterial: PanelMaterial {
        didSet { defaults.set(panelMaterial.rawValue, forKey: "panelMaterial") }
    }

    init() {
        if let data = defaults.data(forKey: "place"),
           let saved = try? JSONDecoder().decode(Place.self, from: data) {
            place = saved
        } else {
            place = .bangkok
        }
        showUsage = defaults.object(forKey: "showUsage") as? Bool ?? true
        showNextEvent = defaults.object(forKey: "showNextEvent") as? Bool ?? true
        if let saved = defaults.string(forKey: "panelMaterial"), let material = PanelMaterial(rawValue: saved) {
            panelMaterial = material
        } else {
            // One-time move from the old toggle, style and amount. The old
            // keys stay in place so an older build still reads them.
            let mapped = PanelMaterialMigration.map(
                enabled: defaults.object(forKey: "glassEnabled") as? Bool,
                style: defaults.string(forKey: "glassStyle"),
                amount: defaults.object(forKey: "glassAmount") as? Double)
            panelMaterial = PanelMaterial(rawValue: mapped) ?? .smoke
            defaults.set(panelMaterial.rawValue, forKey: "panelMaterial")
        }
    }

    // MARK: Launch at login

    var launchAtLogin: Bool { SMAppService.mainApp.status == .enabled }

    /// Returns an error message, or nil on success.
    func setLaunchAtLogin(_ enabled: Bool) -> String? {
        do {
            if enabled { try SMAppService.mainApp.register() } else { try SMAppService.mainApp.unregister() }
            return nil
        } catch {
            return error.localizedDescription
        }
    }
}
