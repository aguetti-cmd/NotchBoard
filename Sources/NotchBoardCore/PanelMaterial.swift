import Foundation

/// Maps the old glass settings (on/off, Regular or Clear, Amount slider) to
/// the single Panel choice that replaced them, so an upgrade keeps roughly
/// the look the user had picked.
public enum PanelMaterialMigration {
    /// Returns "black", "smoke" or "glass".
    ///
    /// Missing keys take the old defaults (on, regular, 0.75), because that is
    /// what the old build rendered when a key had never been written. A fresh
    /// install, with none of the keys, gets the new default instead.
    public static func map(enabled: Bool?, style: String?, amount: Double?) -> String {
        if enabled == nil, style == nil, amount == nil { return "smoke" }
        let on = enabled ?? true
        let amount = amount ?? 0.75
        let clear = (style ?? "regular") == "clear"
        if !on || amount < 0.2 { return "black" }
        if clear || amount >= 0.6 { return "glass" }
        return "smoke"
    }
}
