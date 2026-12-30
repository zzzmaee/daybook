import SwiftUI
import UIKit

/// Английский текст всегда набран антиквой, русский интерфейс гротеском. Маркер выделяет слова, которые учим.
enum Theme {
    static let paper = dynamic(0xF3F6F3, 0x101413)
    /// Поверхность для содержимого. Чуть просвечивает, чтобы фон не обрывался под карточкой. Стекло только у кнопок и панелей.
    static let card = dynamic(0xFFFFFF, 0x2A3431, alpha: 0.8)
    static let ink = dynamic(0x16211E, 0xE8EEEA)
    static let muted = dynamic(0x55625D, 0xB4C0BA)
    static let accent = dynamic(0x0E6B55, 0x5CC8A8)
    /// Заливка главных кнопок: белый текст на ней читается в обеих темах.
    static let fill = dynamic(0x0F7D62, 0x17795F)
    static let soft = dynamic(0xDCEBE4, 0x24413A)
    static let marker = dynamic(0xFFE45C, 0x7A680C)
    /// Полосы прогресса: на них нет текста, поэтому в тёмной теме они ярче маркера.
    static let progress = dynamic(0xFFDB3D, 0xE8C93A)
    static let wrong = dynamic(0xB93327, 0xFF8F80)
    static let record = dynamic(0xB93327, 0xB5382C)
    static let line = dynamic(0xDCE3DE, 0x2C3532)

    static func dynamic(_ light: UInt32, _ dark: UInt32, alpha: CGFloat = 1) -> Color {
        Color(uiColor: UIColor { $0.userInterfaceStyle == .dark ? rgb(dark, alpha) : rgb(light, alpha) })
    }
    private static func rgb(_ v: UInt32, _ alpha: CGFloat) -> UIColor {
        UIColor(red: CGFloat((v >> 16) & 0xFF) / 255, green: CGFloat((v >> 8) & 0xFF) / 255, blue: CGFloat(v & 0xFF) / 255, alpha: alpha)
    }
}

extension Font {
    /// Шрифт для английского текста. Растёт вместе с размером текста в системе.
    static func english(_ style: Font.TextStyle, _ weight: Font.Weight = .regular) -> Font {
        .system(style, design: .serif).weight(weight)
    }
}

/// Штрих маркера под словом.
struct MarkerStroke: ViewModifier {
    func body(content: Content) -> some View {
        content.background(alignment: .bottom) {
            GeometryReader { g in
                RoundedRectangle(cornerRadius: 3)
                    .fill(Theme.marker)
                    .frame(height: g.size.height * 0.42)
                    .frame(maxHeight: .infinity, alignment: .bottom)
                    .padding(.horizontal, -4)
            }
        }
    }
}

extension View {
    func marked() -> some View { modifier(MarkerStroke()) }
}

struct LevelTag: View {
    let level: String
    var estimated = false
    var body: some View {
        Text(estimated ? "≈\(level)" : level)
            .font(.caption.weight(.semibold))
            .foregroundStyle(Theme.muted)
            .padding(.horizontal, 8)
            .padding(.vertical, 2)
            .overlay(Capsule().stroke(Theme.line, lineWidth: 1))
            .accessibilityLabel(estimated ? "Уровень примерно \(level)" : "Уровень \(level)")
    }
}

/// Полоса прогресса в виде штриха маркера.
struct MarkerBar: View {
    let value: Double
    var body: some View {
        GeometryReader { g in
            ZStack(alignment: .leading) {
                Capsule().fill(Theme.line)
                Capsule().fill(Theme.progress)
                    .frame(width: g.size.width * min(max(value, 0), 1))
            }
        }
        .frame(height: 12)
        .accessibilityElement()
        .accessibilityLabel("Выполнено \(Int(min(max(value, 0), 1) * 100)) процентов")
    }
}

struct SayButton: View {
    let text: String
    @EnvironmentObject private var store: AppStore
    @EnvironmentObject private var speaker: Speaker
    var body: some View {
        Button { speaker.say(text, store.settings) } label: {
            Image(systemName: "speaker.wave.2.fill")
                .frame(width: 44, height: 44)
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .foregroundStyle(Theme.accent)
        .accessibilityLabel("Прослушать: \(text)")
    }
}

/// Считает время, пока экран открыт и приложение активно.
struct TimeTracking: ViewModifier {
    let strand: Strand
    @EnvironmentObject private var store: AppStore
    @Environment(\.scenePhase) private var phase
    @State private var started: Date?

    func body(content: Content) -> some View {
        content
            .onAppear { started = Date() }
            .onDisappear { flush(); started = nil }
            .onChange(of: phase) { _, new in
                if new == .active { started = Date() } else { flush(); started = nil }
            }
            .task {
                while !Task.isCancelled {
                    try? await Task.sleep(nanoseconds: 15_000_000_000)
                    if Task.isCancelled { break }
                    flush()
                }
            }
    }

    private func flush() {
        guard let s = started else { return }
        let now = Date()
        started = now
        let spent = min(now.timeIntervalSince(s), 60)
        store.update { $0.addTime(spent, strand, at: now) }
    }
}

extension View {
    func tracksTime(_ strand: Strand) -> some View { modifier(TimeTracking(strand: strand)) }
}

func ruPlural(_ n: Int, _ one: String, _ few: String, _ many: String) -> String {
    let a = n % 100, b = n % 10
    if a >= 11 && a <= 14 { return many }
    if b == 1 { return one }
    if b >= 2 && b <= 4 { return few }
    return many
}

func hours(_ seconds: Double) -> String {
    let m = Int(seconds / 60)
    return m < 60 ? "\(m) мин" : "\(m / 60) ч \(m % 60) мин"
}

func ruDate(_ d: Date, year: Bool = false) -> String {
    let f = DateFormatter()
    f.locale = Locale(identifier: "ru_RU")
    f.dateFormat = year ? "d MMMM yyyy" : "d MMMM"
    return f.string(from: d)
}
