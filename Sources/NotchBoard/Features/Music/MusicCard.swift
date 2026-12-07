import SwiftUI
import NotchBoardCore

struct MusicCard: View {
    let music: MusicService

    var body: some View {
        Card(title: "Music", symbol: "music.note", action: music.openMusic, backdrop: { wash }) {
            switch music.status {
            case .checking:
                NoticeView(text: "Checking Music…", symbol: "music.note")
            case .waiting:
                NoticeView(text: "Waiting for Music",
                           symbol: "hourglass",
                           detail: "If macOS is asking for permission, answer the prompt.")
            case .notRunning:
                NoticeView(text: "Music isn't open", symbol: "music.note",
                           buttonTitle: "Open Music", action: music.openMusic)
            case .needsPermission:
                NoticeView(text: "Music control needs your OK", symbol: "hand.raised",
                           buttonTitle: "Allow", action: music.requestPermission)
            case .notAuthorized:
                NoticeView(text: "NotchBoard needs permission to control Music", symbol: "lock",
                           buttonTitle: "Open Settings") { SystemSettings.open("Privacy_Automation") }
            case .failed(let message):
                NoticeView(text: message, symbol: "exclamationmark.triangle")
            case .ready:
                if let np = music.nowPlaying, np.state != .stopped {
                    player(np)
                } else {
                    idle
                }
            }
        }
        .animation(.easeInOut(duration: 0.5), value: music.nowPlaying?.trackKey)
    }

    /// The cover, blown up and blurred, colours the whole card. Dimmed and
    /// drawn at partial strength so white text stays readable even over a
    /// white cover.
    @ViewBuilder private var wash: some View {
        if music.hasTrack, let image = music.artwork {
            GeometryReader { proxy in
                Image(nsImage: image)
                    .resizable()
                    .aspectRatio(contentMode: .fill)
                    .frame(width: proxy.size.width, height: proxy.size.height)
                    .scaleEffect(1.7)
                    .blur(radius: 38)
                    .saturation(1.4)
                    .overlay(Color.black.opacity(0.55))
                    .clipped()
            }
            .opacity(0.55)
            .transition(.opacity)
        }
    }

    /// Nothing playing: a quiet centred tile instead of a line of text in a
    /// big empty box.
    private var idle: some View {
        VStack(spacing: 10) {
            ZStack {
                RoundedRectangle(cornerRadius: 12, style: .continuous)
                    .fill(LinearGradient(colors: [Theme.accent.opacity(0.55),
                                                  Color(red: 0.36, green: 0.34, blue: 0.86).opacity(0.45)],
                                         startPoint: .topLeading, endPoint: .bottomTrailing))
                Image(systemName: "music.note")
                    .font(.system(size: 22, weight: .medium))
                    .foregroundStyle(Color.white.opacity(0.9))
            }
            .frame(width: 56, height: 56)
            VStack(spacing: 2) {
                Text("Not playing").font(.system(size: 13, weight: .semibold))
                Text("Apple Music").font(.system(size: 11)).foregroundStyle(Theme.secondary)
            }
            AccentCapsuleButton(title: "Play", action: music.playPause)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }

    private func player(_ np: NowPlaying) -> some View {
        VStack(alignment: .leading, spacing: 0) {
            HStack(alignment: .center, spacing: 12) {
                ArtworkView(image: music.artwork, size: 72, corner: 10)
                    .shadow(color: .black.opacity(0.4), radius: 8, y: 4)
                VStack(alignment: .leading, spacing: 2) {
                    Text(np.title).font(.system(size: 15, weight: .semibold)).lineLimit(2)
                    Text(np.artist).font(.system(size: 12)).foregroundStyle(Color.white.opacity(0.85)).lineLimit(1)
                    Text(np.album).font(.system(size: 11)).foregroundStyle(Theme.secondary).lineLimit(1)
                }
                Spacer(minLength: 0)
            }
            Spacer(minLength: 8)
            Scrubber(np: np, onSeek: music.seek(toFraction:))
            Spacer(minLength: 6)
            HStack(spacing: 16) {
                Spacer()
                TransportButton(symbol: "backward.fill", help: "Previous", action: music.previous)
                PlayPauseButton(playing: np.state == .playing, action: music.playPause)
                TransportButton(symbol: "forward.fill", help: "Next", action: music.next)
                Spacer()
            }
        }
    }
}

/// Progress bar with elapsed and remaining time. Click or drag to jump.
private struct Scrubber: View {
    let np: NowPlaying
    let onSeek: (Double) -> Void
    @State private var hovering = false

    var body: some View {
        VStack(spacing: 2) {
            GeometryReader { proxy in
                let height: CGFloat = hovering ? 6 : 4
                ZStack(alignment: .leading) {
                    Capsule().fill(Color.white.opacity(0.22))
                    Capsule().fill(Color.white.opacity(0.92))
                        .frame(width: max(proxy.size.width * np.progress, height))
                }
                .frame(height: height)
                .frame(maxHeight: .infinity)
                .contentShape(Rectangle())
                .gesture(DragGesture(minimumDistance: 0).onEnded { value in
                    onSeek(Double(value.location.x / max(proxy.size.width, 1)))
                })
            }
            .frame(height: 12)
            .onHover { hovering = $0 }
            .animation(.easeOut(duration: 0.12), value: hovering)
            .help("Click to jump")
            HStack {
                Text(TimeFormat.clock(np.position))
                Spacer()
                Text("-" + TimeFormat.clock(max(np.duration - np.position, 0)))
            }
            .font(.system(size: 10, weight: .semibold).monospacedDigit())
            .foregroundStyle(Color.white.opacity(0.85))
        }
    }
}

private struct TransportButton: View {
    let symbol: String
    let help: String
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            Image(systemName: symbol)
                .font(.system(size: 15, weight: .semibold))
                .frame(width: 32, height: 32)
        }
        .buttonStyle(HoverPressStyle())
        .help(help)
    }
}

/// The one glass control in the panel. It sits over the cover-art wash, a
/// media background, which is where clear glass is meant to go.
private struct PlayPauseButton: View {
    let playing: Bool
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            Image(systemName: playing ? "pause.fill" : "play.fill")
                .font(.system(size: 17, weight: .semibold))
                .contentTransition(.symbolEffect(.replace))
                .frame(width: 40, height: 40)
                .contentShape(Circle())
        }
        .buttonStyle(.plain)
        .modifier(PlayGlass())
        .help(playing ? "Pause" : "Play")
    }
}

private struct PlayGlass: ViewModifier {
    @Environment(\.fakeGlassBackdrop) private var fakeBackdrop

    func body(content: Content) -> some View {
        if #available(macOS 26.0, *), fakeBackdrop == nil {
            content.glassEffect(.clear.interactive(), in: Circle())
        } else {
            content.background(Circle().fill(Color.white.opacity(0.18)))
        }
    }
}
