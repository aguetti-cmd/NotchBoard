import SwiftUI
import NotchBoardCore

enum Theme {
    /// Draft & Focus teal.
    static let accent = Color(red: 0x54 / 255, green: 0xCB / 255, blue: 0xBB / 255)
    static let card = Color.white.opacity(0.07)
    static let primary = Color.white.opacity(0.95)
    static let secondary = Color.white.opacity(0.70)
    static let tertiary = Color.white.opacity(0.52)
    static let hairline = Color.white.opacity(0.10)
    static let cardRadius: CGFloat = 16
    static let panelRadius: CGFloat = 30
    static let spring = Animation.spring(response: 0.38, dampingFraction: 0.84)
    /// Header height: at least the notch, never less than 32.
    static func headerHeight(notch: CGSize) -> CGFloat { max(notch.height, 32) }
}

typealias PanelMaterial = Preferences.PanelMaterial

/// How dark each mode is. The scrim sits under the glass and the glass
/// frosts it in; the wells sit over the glass, under the text.
///
/// Measured on real glass (2026-12-07, README, Appearance). Dark regular
/// glass levels a bright desktop by itself: over pure white it settles near
/// 125/255, 133 over a pale one. A scrim underneath does almost nothing until
/// about 0.6 (125, 129, 110, 95, 76, 52 at 0, 0.4, 0.6, 0.7, 0.8, 0.9), so
/// Glass uses none and Smoke needs a heavy one. Wells are linear: glass
/// brightness times (1 - opacity). These keep plain wells at or below 77/255
/// over the brightest desktop measured (72 over white, 76 over pale in Glass).
extension Preferences.PanelMaterial {
    var scrim: Double {
        if self != .black, let v = Calibration.scrimOverride { return v }
        return switch self {
        case .black: 1
        case .smoke: 0.80
        case .glass: 0
        }
    }

    var wellFill: Color {
        if self != .black, let v = Calibration.wellOverride { return .black.opacity(v) }
        return switch self {
        // Black cannot go darker, so its wells are raised instead.
        case .black: .white.opacity(0.055)
        case .smoke: .black.opacity(0.25)
        case .glass: .black.opacity(0.45)
        }
    }
}

/// Debug flag: `--calibrate` replaces the panel content with a ladder of
/// scrim columns and well swatches, to measure real glass in one capture.
enum Calibration {
    static let enabled = CommandLine.arguments.contains("--calibrate")
    static let scrims: [Double] = [0, 0.2, 0.3, 0.4, 0.5, 0.6]
    static let wells: [Double] = [0, 0.2, 0.3, 0.4, 0.5, 0.6]
    /// `--scrim` and `--well <0...1>` try other values without a rebuild.
    static let scrimOverride = value("--scrim")
    static let wellOverride = value("--well")

    private static func value(_ flag: String) -> Double? {
        let args = CommandLine.arguments
        guard let i = args.firstIndex(of: flag), i + 1 < args.count else { return nil }
        return Double(args[i + 1])
    }
}

/// The black shape that grows out of the notch.
struct NotchShape: Shape {
    var bottomRadius: CGFloat
    /// Small outward flare at the top corners, like the hardware notch.
    var topFlare: CGFloat

    var animatableData: AnimatablePair<CGFloat, CGFloat> {
        get { .init(bottomRadius, topFlare) }
        set { bottomRadius = newValue.first; topFlare = newValue.second }
    }

    func path(in rect: CGRect) -> Path {
        let f = min(topFlare, rect.width / 4)
        let r = min(bottomRadius, rect.height / 2, (rect.width - 2 * f) / 2)
        var p = Path()
        p.move(to: CGPoint(x: rect.minX, y: rect.minY))
        p.addQuadCurve(to: CGPoint(x: rect.minX + f, y: rect.minY + f),
                       control: CGPoint(x: rect.minX + f, y: rect.minY))
        p.addLine(to: CGPoint(x: rect.minX + f, y: rect.maxY - r))
        p.addQuadCurve(to: CGPoint(x: rect.minX + f + r, y: rect.maxY),
                       control: CGPoint(x: rect.minX + f, y: rect.maxY))
        p.addLine(to: CGPoint(x: rect.maxX - f - r, y: rect.maxY))
        p.addQuadCurve(to: CGPoint(x: rect.maxX - f, y: rect.maxY - r),
                       control: CGPoint(x: rect.maxX - f, y: rect.maxY))
        p.addLine(to: CGPoint(x: rect.maxX - f, y: rect.minY + f))
        p.addQuadCurve(to: CGPoint(x: rect.maxX, y: rect.minY),
                       control: CGPoint(x: rect.maxX - f, y: rect.minY))
        p.closeSubpath()
        return p
    }
}

struct NotchRootView: View {
    let model: AppModel
    let layout: NotchLayout

    private var size: CGSize {
        if model.isExpanded { return NotchLayout.expandedSize }
        let wings = model.showsWings ? NotchLayout.wingWidth * 2 : 0
        return CGSize(width: layout.notchSize.width + wings, height: layout.notchSize.height)
    }

    @Environment(\.accessibilityReduceTransparency) private var reduceTransparency

    var body: some View {
        let expanded = model.isExpanded
        let shape = NotchShape(bottomRadius: expanded ? Theme.panelRadius : 10, topFlare: expanded ? 10 : 6)
        // Glass only while open; collapsed the shape must match the black
        // hardware notch. Reduce Transparency asks for no glass at all.
        let material: PanelMaterial = (expanded && !reduceTransparency) ? model.preferences.panelMaterial : .black
        ZStack(alignment: .top) {
            PanelShadow(shape: shape)
                .frame(width: size.width, height: size.height)
                .opacity(expanded ? 1 : 0)
            PanelBackground(shape: shape, material: material,
                            band: Theme.headerHeight(notch: layout.notchSize), expanded: expanded)
                .frame(width: size.width, height: size.height)
                .overlay(alignment: .top) {
                    Group {
                        if expanded {
                            Group {
                                if Calibration.enabled {
                                    CalibrationView(notchSize: layout.notchSize)
                                } else {
                                    ExpandedView(model: model, notchSize: layout.notchSize)
                                }
                            }
                            .transition(.asymmetric(
                                insertion: .opacity.combined(with: .offset(y: -8))
                                    .animation(.easeOut(duration: 0.22).delay(0.08)),
                                removal: .opacity.animation(.easeIn(duration: 0.10))))
                        } else {
                            CollapsedView(model: model, notchSize: layout.notchSize)
                                .transition(.opacity)
                        }
                    }
                    .frame(width: size.width, height: size.height, alignment: .top)
                    .clipShape(shape)
                }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
        .animation(Theme.spring, value: expanded)
        .animation(Theme.spring, value: model.showsWings)
        .animation(Theme.spring, value: material)
        .environment(\.panelMaterial, material)
        .environment(\.colorScheme, .dark)
    }
}

/// A soft drop shadow that sits only outside the shape, so it never darkens
/// the glass from behind.
struct PanelShadow: View {
    let shape: NotchShape

    var body: some View {
        shape.fill(Color.black)
            .shadow(color: .black.opacity(0.30), radius: 22, y: 10)
            .shadow(color: .black.opacity(0.16), radius: 2, y: 1)
            .mask {
                // Nothing inside the shape, and nothing beside its top edge:
                // the panel hangs from the top of the screen, so its shadow
                // starts a little way down.
                LinearGradient(stops: [
                    .init(color: .clear, location: 0),
                    .init(color: .black, location: 0.3),
                ], startPoint: .top, endPoint: .bottom)
                    .padding(.horizontal, -80)
                    .padding(.bottom, -80)
                    .overlay { shape.fill(Color.black).blendMode(.destinationOut) }
                    .compositingGroup()
            }
            .allowsHitTesting(false)
    }
}

/// The panel surface, bottom to top:
/// - a black scrim, under the glass so the glass frosts it in with the desktop
///   (Apple's dimming-layer recipe); opaque when collapsed or in Black;
/// - the system glass, regular (frosted) variant, with nothing drawn over its
///   rim, since the rim and its lensing are what make it read as glass;
/// - a black band at the top that fades out just below the header, so the
///   panel still grows out of the notch and the menu bar does not show through.
///   It ends where the cards start: a longer fade would swallow their top edges.
struct PanelBackground: View {
    let shape: NotchShape
    let material: PanelMaterial
    /// Height of the header: the part that stays black.
    let band: CGFloat
    /// The closed notch is pure black: no edge, no glass.
    let expanded: Bool
    @Environment(\.fakeGlassBackdrop) private var fakeBackdrop

    var body: some View {
        ZStack {
            if material.isGlass, let fakeBackdrop {
                // Offscreen snapshots only: a frosted stand-in desktop.
                GeometryReader { proxy in
                    Image(nsImage: fakeBackdrop)
                        .blur(radius: 24, opaque: true)
                        .frame(width: proxy.size.width, height: proxy.size.height, alignment: .top)
                        .clipShape(shape)
                }
            }
            if material.isGlass && Calibration.enabled && Calibration.scrimOverride == nil {
                calibrationScrim
            } else {
                shape.fill(Color.black.opacity(material.scrim))
            }
            if material.isGlass, fakeBackdrop == nil {
                glass.transition(.opacity)
            }
            if material.isGlass {
                GeometryReader { proxy in
                    let h = max(proxy.size.height, 1)
                    shape.fill(LinearGradient(stops: [
                        .init(color: .black, location: 0),
                        // Solid through the header (and so beside the whole
                        // hardware notch), clear by the top of the cards, so
                        // the wells' top edges still show.
                        .init(color: .black, location: min(band / h, 1)),
                        .init(color: .black.opacity(0), location: min((band + 6) / h, 1)),
                    ], startPoint: .top, endPoint: .bottom))
                }
            }
            if material == .black && expanded {
                // The solid panel keeps a faint edge so it does not vanish
                // against a dark window.
                shape.stroke(Color.white.opacity(0.08), lineWidth: 1)
            }
        }
    }

    @ViewBuilder private var glass: some View {
        if #available(macOS 26.0, *) {
            Color.clear.glassEffect(.regular, in: shape)
        } else {
            shape.fill(.ultraThinMaterial)
        }
    }

    private var calibrationScrim: some View {
        HStack(spacing: 0) {
            ForEach(Calibration.scrims, id: \.self) { Color.black.opacity($0) }
        }
        .clipShape(shape)
    }
}

/// `--calibrate` content: one column per scrim value, each holding a ladder
/// of well swatches, so a single live capture gives the full curve.
struct CalibrationView: View {
    let notchSize: CGSize

    var body: some View {
        VStack(spacing: 0) {
            Color.clear.frame(height: Theme.headerHeight(notch: notchSize) + 24)
            HStack(spacing: 0) {
                ForEach(Calibration.scrims, id: \.self) { _ in
                    VStack(spacing: 8) {
                        ForEach(Calibration.wells, id: \.self) { well in
                            RoundedRectangle(cornerRadius: 6)
                                .fill(Color.black.opacity(well))
                                .frame(width: 60, height: 30)
                        }
                    }
                    .frame(maxWidth: .infinity)
                }
            }
            Spacer(minLength: 0)
        }
    }
}

extension EnvironmentValues {
    /// The panel's effective material, Black while collapsed.
    @Entry var panelMaterial: PanelMaterial = .black
    /// Set only for `--snapshot --backdrop`: a drawn desktop to fake glass from.
    @Entry var fakeGlassBackdrop: NSImage? = nil
}

/// Collapsed: artwork in the left wing and a live waveform in the right
/// while music plays. A timed event about to start takes the right wing with
/// its countdown. Otherwise just the black notch.
struct CollapsedView: View {
    let model: AppModel
    let notchSize: CGSize

    var body: some View {
        let music = model.music
        let soon = model.imminentEvent
        HStack(spacing: 0) {
            if model.showsWings {
                Group {
                    if music.isPlaying {
                        ArtworkView(image: music.artwork, size: max(notchSize.height - 12, 14), corner: 5)
                    } else if let soon {
                        Circle()
                            .fill(Color(red: soon.color.r, green: soon.color.g, blue: soon.color.b))
                            .frame(width: 7, height: 7)
                    }
                }
                .frame(width: NotchLayout.wingWidth)
                Spacer(minLength: notchSize.width)
                Group {
                    if let soon {
                        Text(RelativeTime.compact(soon.start.timeIntervalSince(model.agenda.now)))
                            .font(.system(size: 11, weight: .semibold, design: .rounded).monospacedDigit())
                            .foregroundStyle(Theme.accent)
                            .lineLimit(1)
                            .minimumScaleFactor(0.7)
                            .contentTransition(.numericText())
                    } else {
                        Image(systemName: "waveform")
                            .font(.system(size: 13, weight: .semibold))
                            .foregroundStyle(Theme.accent)
                            .symbolEffect(.variableColor.iterative, options: .repeating, isActive: true)
                    }
                }
                .frame(width: NotchLayout.wingWidth)
            }
        }
        .frame(height: notchSize.height)
    }
}

struct ArtworkView: View {
    let image: NSImage?
    let size: CGFloat
    let corner: CGFloat

    var body: some View {
        Group {
            if let image {
                Image(nsImage: image).resizable().aspectRatio(contentMode: .fill)
            } else {
                ZStack {
                    Theme.card
                    Image(systemName: "music.note").font(.system(size: size * 0.42)).foregroundStyle(Theme.tertiary)
                }
            }
        }
        .frame(width: size, height: size)
        .clipShape(RoundedRectangle(cornerRadius: corner, style: .continuous))
    }
}
