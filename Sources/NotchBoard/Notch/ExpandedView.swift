import SwiftUI
import NotchBoardCore

/// The open panel: a header beside the notch, three columns, then the world clock row.
///
/// Geometry, on a 4 pt grid: the panel's sides flare in by 10 pt, so 24 pt of
/// padding leaves a 14 pt visible margin, matching the 14 pt at the bottom.
/// Cards use a 16 pt radius, which is the 30 pt panel radius less that margin,
/// so their corners run parallel to the panel's.
struct ExpandedView: View {
    let model: AppModel
    let notchSize: CGSize

    static let margin: CGFloat = 24
    static let gap: CGFloat = 8

    var body: some View {
        let header = Theme.headerHeight(notch: notchSize)
        VStack(spacing: 0) {
            headerRow
                .frame(height: header)
            VStack(spacing: Self.gap) {
                HStack(alignment: .top, spacing: Self.gap) {
                    MusicCard(music: model.music)
                        .frame(width: 216)
                    AgendaCard(agenda: model.agenda)
                        .frame(maxWidth: .infinity)
                    VStack(spacing: Self.gap) {
                        WeatherCard(weather: model.weather)
                        if model.preferences.showUsage {
                            UsageCard(usage: model.usage)
                                .frame(height: 88)
                        }
                    }
                    .frame(width: 208)
                }
                // Fixed, so a tall card can never push the clock row down.
                .frame(height: NotchLayout.expandedSize.height - header - 6 - Self.gap
                       - NotchLayout.worldClockHeight - 14)
                WorldClockRow(zones: model.preferences.clockZones)
                    .frame(height: NotchLayout.worldClockHeight)
            }
            .padding(.horizontal, Self.margin)
            .padding(.top, 6)
            .padding(.bottom, 14)
        }
        .foregroundStyle(Theme.primary)
    }

    /// Left and right of the hardware notch; the middle stays empty. The date
    /// lines up with the text inside the cards below it.
    private var headerRow: some View {
        HStack(spacing: 2) {
            TimelineView(.everyMinute) { context in
                HStack(spacing: 6) {
                    Text(context.date, format: .dateTime.weekday(.wide))
                        .font(.system(size: 13, weight: .semibold))
                        .foregroundStyle(Theme.primary)
                    Text(context.date, format: .dateTime.day().month(.abbreviated))
                        .font(.system(size: 13, weight: .medium))
                        .foregroundStyle(Theme.secondary)
                }
            }
            Spacer(minLength: notchSize.width + 20)
            IconButton(symbol: "gearshape", help: "Settings") { model.openSettings() }
            IconButton(symbol: model.isPinned ? "pin.fill" : "pin",
                       help: model.isPinned ? "Unpin" : "Keep open",
                       active: model.isPinned) { model.isPinned.toggle() }
        }
        .padding(.leading, Self.margin + 12)
        .padding(.trailing, Self.margin + 4)
    }
}

/// A small round button that lights up under the pointer.
struct IconButton: View {
    let symbol: String
    let help: String
    var active = false
    var size: CGFloat = 12
    var diameter: CGFloat = 26
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            Image(systemName: symbol)
                .font(.system(size: size, weight: .semibold))
                .foregroundStyle(active ? Theme.accent : Theme.secondary)
                .contentTransition(.symbolEffect(.replace))
                .frame(width: diameter, height: diameter)
        }
        .buttonStyle(HoverPressStyle())
        .help(help)
    }
}

/// Round plain button feedback: a soft fill on hover, a firmer one and a
/// slight shrink while pressed.
struct HoverPressStyle: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        HoverPressBody(configuration: configuration)
    }

    private struct HoverPressBody: View {
        let configuration: ButtonStyleConfiguration
        @State private var hovering = false

        var body: some View {
            configuration.label
                .background(Circle().fill(Color.white.opacity(configuration.isPressed ? 0.20 : (hovering ? 0.12 : 0))))
                .contentShape(Circle())
                .scaleEffect(configuration.isPressed ? 0.94 : 1)
                .onHover { hovering = $0 }
                .animation(.easeOut(duration: 0.12), value: hovering)
                .animation(.easeOut(duration: 0.12), value: configuration.isPressed)
        }
    }
}

/// The one surface every card and row sits on: a recessed well, darker than
/// the frosted glass round it, so white text keeps its contrast over any
/// window. Optional radial tint (Weather) and backdrop (the Music wash).
struct Surface<Backdrop: View>: ViewModifier {
    var radius: CGFloat = Theme.cardRadius
    var tint: Color? = nil
    @ViewBuilder var backdrop: Backdrop
    @Environment(\.panelMaterial) private var material

    func body(content: Content) -> some View {
        let shape = RoundedRectangle(cornerRadius: radius, style: .continuous)
        content.background {
            ZStack {
                // The legibility floor. No stroke: the wells read as recessed
                // by being darker than the frosted gutters round them.
                shape.fill(material.wellFill)
                if let tint {
                    shape.fill(RadialGradient(colors: [tint.opacity(0.26), tint.opacity(0)],
                                              center: .topLeading, startRadius: 0, endRadius: 220))
                }
                backdrop.clipShape(shape)
            }
        }
    }
}

extension View {
    func surface(radius: CGFloat = Theme.cardRadius, tint: Color? = nil) -> some View {
        modifier(Surface(radius: radius, tint: tint) { EmptyView() })
    }

    func surface<B: View>(radius: CGFloat = Theme.cardRadius, tint: Color? = nil,
                          @ViewBuilder backdrop: () -> B) -> some View {
        modifier(Surface(radius: radius, tint: tint, backdrop: backdrop))
    }
}

struct Card<Content: View, Backdrop: View>: View {
    let title: String
    let symbol: String
    /// Short note at the right of the title row, such as "+2 more".
    var note: String? = nil
    var tint: Color? = nil
    var action: (() -> Void)? = nil
    @ViewBuilder let backdrop: Backdrop
    @ViewBuilder let content: Content
    @State private var hovering = false

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack(spacing: 5) {
                Image(systemName: symbol).font(.system(size: 10, weight: .semibold))
                Text(title).font(.system(size: 11, weight: .semibold))
                    .lineLimit(1)
                Spacer(minLength: 4)
                if let note {
                    Text(note).font(.system(size: 11, weight: .medium)).lineLimit(1)
                }
                if let action {
                    // Hidden until the card is hovered: it is a shortcut, not content.
                    Button(action: action) {
                        Image(systemName: "arrow.up.right")
                            .font(.system(size: 10, weight: .bold))
                            .frame(width: 16, height: 14)
                            .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                    .opacity(hovering ? 1 : 0)
                }
            }
            .foregroundStyle(Theme.secondary)
            content
        }
        .padding(12)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        .surface(tint: tint) { backdrop }
        .onHover { hovering = $0 }
        .animation(.easeOut(duration: 0.12), value: hovering)
    }
}

extension Card where Backdrop == EmptyView {
    init(title: String, symbol: String, note: String? = nil, tint: Color? = nil,
         action: (() -> Void)? = nil, @ViewBuilder content: () -> Content) {
        self.init(title: title, symbol: symbol, note: note, tint: tint, action: action,
                  backdrop: { EmptyView() }, content: content)
    }
}

/// Empty and blocked states, centred in what is left of the card: an
/// optional symbol, a short message and an optional teal capsule button.
struct NoticeView: View {
    let text: String
    var symbol: String? = nil
    var detail: String? = nil
    var buttonTitle: String? = nil
    var action: (() -> Void)? = nil

    var body: some View {
        VStack(spacing: 8) {
            if let symbol {
                Image(systemName: symbol)
                    .font(.system(size: 22, weight: .regular))
                    .foregroundStyle(Theme.tertiary)
                    .padding(.bottom, 2)
            }
            VStack(spacing: 2) {
                Text(text)
                    .font(.system(size: 12, weight: .medium))
                    .foregroundStyle(Theme.secondary)
                if let detail {
                    Text(detail).font(.system(size: 11)).foregroundStyle(Theme.secondary)
                }
            }
            .multilineTextAlignment(.center)
            .fixedSize(horizontal: false, vertical: true)
            if let buttonTitle, let action {
                AccentCapsuleButton(title: buttonTitle, action: action)
            }
        }
        .padding(.horizontal, 4)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }
}

struct AccentCapsuleButton: View {
    let title: String
    let action: () -> Void
    @State private var hovering = false

    var body: some View {
        Button(action: action) {
            Text(title)
                .font(.system(size: 11, weight: .semibold))
                .foregroundStyle(Theme.accent)
                .padding(.horizontal, 12).padding(.vertical, 5)
                .background(Theme.accent.opacity(hovering ? 0.28 : 0.20), in: Capsule())
                .contentShape(Capsule())
        }
        .buttonStyle(.plain)
        .onHover { hovering = $0 }
        .animation(.easeOut(duration: 0.12), value: hovering)
    }
}

enum SystemSettings {
    static func open(_ anchor: String) {
        if let url = URL(string: "x-apple.systempreferences:com.apple.preference.security?\(anchor)") {
            NSWorkspace.shared.open(url)
        }
    }
}
