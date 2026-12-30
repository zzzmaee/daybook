import SwiftUI

/// Мини-плеер в стеклянной полосе над вкладками. Когда вкладки сжимаются, остаются название и пауза.
struct PlayerAccessory: View {
    let open: () -> Void
    @EnvironmentObject private var player: AudioPlayer
    @Environment(\.tabViewBottomAccessoryPlacement) private var placement

    var body: some View {
        if let t = player.track {
            HStack(spacing: 12) {
                Button(action: open) {
                    HStack(spacing: 12) {
                        ring
                        VStack(alignment: .leading, spacing: 0) {
                            Text(t.title).font(.english(.subheadline, .semibold)).foregroundStyle(Theme.ink)
                            if placement != .inline {
                                Text(player.failed ? "Запись не открылась" : clock(player.time) + (player.duration > 0 ? " / " + clock(player.duration) : ""))
                                    .font(.caption).monospacedDigit().foregroundStyle(player.failed ? Theme.wrong : Theme.muted)
                            }
                        }
                        .lineLimit(1)
                        Spacer(minLength: 0)
                    }
                    .contentShape(.rect)
                }
                .accessibilityLabel("Открыть плеер: \(t.title)")
                if placement != .inline {
                    Button { player.skip(-10) } label: { Image(systemName: "gobackward.10").frame(width: 40, height: 40).contentShape(.rect) }
                        .accessibilityLabel("Назад на 10 секунд")
                }
                Button { player.toggle() } label: {
                    Image(systemName: player.isPlaying ? "pause.fill" : "play.fill").font(.title3)
                        .contentTransition(.symbolEffect(.replace))
                        .frame(width: 40, height: 40).contentShape(.rect)
                }
                .accessibilityLabel(player.isPlaying ? "Пауза" : "Слушать")
            }
            .buttonStyle(.plain)
            .foregroundStyle(Theme.accent)
            .padding(.leading, 14)
            .padding(.trailing, 8)
        }
    }

    private var ring: some View {
        Image(systemName: "waveform")
            .font(.system(size: 11, weight: .bold))
            .symbolEffect(.variableColor.iterative, isActive: player.isPlaying)
            .frame(width: 28, height: 28)
            .overlay { Circle().stroke(Theme.accent.opacity(0.2), lineWidth: 2.5) }
            .overlay {
                Circle().trim(from: 0, to: min(player.time / max(player.duration, 1), 1))
                    .stroke(Theme.accent, style: StrokeStyle(lineWidth: 2.5, lineCap: .round))
                    .rotationEffect(.degrees(-90))
            }
            .accessibilityHidden(true)
    }
}

/// Полный плеер: перемотка, скорость, текст выпуска.
struct PlayerSheet: View {
    @EnvironmentObject private var player: AudioPlayer
    @Environment(\.openURL) private var openURL
    @State private var dragged: Double?

    var body: some View {
        if let t = player.track {
            VStack(spacing: 20) {
                HStack(spacing: 16) {
                    CoverTile(symbol: "waveform", colors: [Color(hex: 0x2F9C7C), Color(hex: 0x0E4F5C)], width: 60)
                    VStack(alignment: .leading, spacing: 4) {
                        Text(t.title).font(.english(.title3, .semibold)).lineLimit(3).fixedSize(horizontal: false, vertical: true)
                        Text(t.subtitle).font(.subheadline).foregroundStyle(Theme.muted)
                    }
                    Spacer(minLength: 0)
                }
                if player.failed {
                    Text("Запись не открылась. Проверьте интернет.").foregroundStyle(Theme.wrong)
                }
                VStack(spacing: 2) {
                    let end = max(player.duration, 1)
                    Slider(value: Binding(get: { min(dragged ?? player.time, end) }, set: { dragged = $0 }), in: 0...end) { editing in
                        if !editing, let d = dragged { player.seek(d); dragged = nil }
                    }
                    .disabled(player.duration <= 0)
                    .accessibilityLabel("Место в записи")
                    HStack {
                        Text(clock(dragged ?? player.time))
                        Spacer()
                        Text(player.duration > 0 ? clock(player.duration) : "–:––")
                    }
                    .font(.caption).monospacedDigit().foregroundStyle(Theme.muted)
                }
                HStack(spacing: 28) {
                    control("gobackward.10", "Назад на 10 секунд", .title2) { player.skip(-10) }
                    control(player.isPlaying ? "pause.fill" : "play.fill", player.isPlaying ? "Пауза" : "Слушать", .largeTitle) { player.toggle() }
                    control("goforward.10", "Вперёд на 10 секунд", .title2) { player.skip(10) }
                }
                Picker("Скорость", selection: $player.rate) {
                    Text("0,75×").tag(Float(0.75))
                    Text("0,9×").tag(Float(0.9))
                    Text("1×").tag(Float(1))
                    Text("1,25×").tag(Float(1.25))
                }
                .pickerStyle(.segmented)
                HStack(spacing: 12) {
                    if let p = t.page { Button("Текст выпуска") { openURL(p) }.buttonStyle(InlineButton()) }
                    Button("Закрыть запись") { player.close() }.buttonStyle(InlineButton())
                }
            }
            .padding(24)
            .frame(maxHeight: .infinity, alignment: .top)
            .padding(.top, 8)
        }
    }

    private func control(_ icon: String, _ label: String, _ font: Font, _ action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Image(systemName: icon).font(font).contentTransition(.symbolEffect(.replace)).frame(width: 64, height: 56).contentShape(.rect)
        }
        .buttonStyle(.plain).foregroundStyle(Theme.accent).accessibilityLabel(label)
    }
}

private func clock(_ s: Double) -> String {
    let n = Int(s)
    return String(format: "%d:%02d", n / 60, n % 60)
}
