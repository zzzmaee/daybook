import SwiftUI

// Liquid Glass живёт в верхнем слое: вкладки, панели, плавающие кнопки. Содержимое под ним остаётся обычным, чтобы текст читался.

// MARK: - Фон

/// Мягкий цветной фон. Стеклу нужно что преломлять, на ровной заливке оно почти не видно.
struct Backdrop: View {
    private static let mint = Theme.dynamic(0xD6ECE0, 0x0F2C24)
    private static let sun = Theme.dynamic(0xF8F2D2, 0x2A270F)
    private static let sky = Theme.dynamic(0xD9EAEC, 0x112830)
    private static let base = Theme.dynamic(0xF4F7F4, 0x101614)
    private static let low = Theme.dynamic(0xE4EFE9, 0x13211C)

    var body: some View {
        MeshGradient(width: 3, height: 3,
                     points: [[0, 0], [0.55, 0], [1, 0], [0, 0.34], [0.62, 0.3], [1, 0.42], [0, 1], [0.4, 1], [1, 1]],
                     colors: [Self.mint, Self.sun, Self.sky, Self.base, Self.base, Self.mint, Self.sky, Self.low, Self.sun])
            .ignoresSafeArea()
    }
}

extension View {
    func paper() -> some View { scrollContentBackground(.hidden).background { Backdrop() } }
    /// Для чтения: ровная бумага без цветных пятен под текстом.
    func plainPaper() -> some View { scrollContentBackground(.hidden).background { Theme.paper.ignoresSafeArea() } }

    func card() -> some View {
        padding(18)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(Theme.card, in: .rect(cornerRadius: 28))
    }

    /// Плавающая панель действий над нижним краем. Содержимое прокручивается под ней.
    func actionBar<C: View>(@ViewBuilder _ content: () -> C) -> some View {
        safeAreaBar(edge: .bottom, spacing: 0) {
            GlassEffectContainer(spacing: 8) { content() }   // не больше зазора между кнопками, иначе стекло слипается
                .padding(.horizontal, 20)
                .padding(.vertical, 10)
        }
        .scrollEdgeEffectStyle(.soft, for: .bottom)   // текст растворяется у кнопки, а не просвечивает рядом с ней
    }

    /// На занятиях панель вкладок уходит, внизу остаются только нужные кнопки.
    func focusMode() -> some View { toolbarVisibility(.hidden, for: .tabBar) }

    /// В iOS 27 верхняя панель тоже уезжает при чтении.
    @ViewBuilder
    func hidesBarWhileReading() -> some View {
        if #available(iOS 27.0, *) { toolbarMinimizationBehavior(.onScrollDown, for: .navigationBar) } else { self }
    }
}

// MARK: - Кнопки

/// Главное действие экрана: цветное стекло.
struct PrimaryButton: PrimitiveButtonStyle {
    @Environment(\.isEnabled) private var enabled
    var tint = Theme.fill
    func makeBody(configuration: Configuration) -> some View {
        Button(role: configuration.role, action: configuration.trigger) {
            configuration.label.font(.headline).foregroundStyle(enabled ? Color.white : Theme.muted).frame(maxWidth: .infinity)
        }
        .buttonStyle(.glassProminent)
        .controlSize(.extraLarge)
        .buttonBorderShape(.capsule)
        .tint(tint)
    }
}

/// Второе действие рядом с главным: прозрачное стекло.
struct QuietButton: PrimitiveButtonStyle {
    @Environment(\.isEnabled) private var enabled
    func makeBody(configuration: Configuration) -> some View {
        Button(role: configuration.role, action: configuration.trigger) {
            configuration.label.font(.headline).foregroundStyle(enabled ? Theme.accent : Theme.muted).frame(maxWidth: .infinity)
        }
        .buttonStyle(.glass)
        .controlSize(.extraLarge)
        .buttonBorderShape(.capsule)
    }
}

/// Кнопки внутри карточек, текста и окон: там стекло легло бы на стекло, поэтому заливка обычная.
struct InlineButton: PrimitiveButtonStyle {
    var strong = false
    @Environment(\.isEnabled) private var enabled
    func makeBody(configuration: Configuration) -> some View {
        let label = configuration.label.font(.headline).lineLimit(1).minimumScaleFactor(0.75).frame(maxWidth: .infinity)
        if strong {
            Button(role: configuration.role, action: configuration.trigger) { label.foregroundStyle(enabled ? Color.white : Theme.muted) }
                .buttonStyle(.borderedProminent).controlSize(.large).buttonBorderShape(.capsule).tint(Theme.fill)
        } else {
            Button(role: configuration.role, action: configuration.trigger) { label }
                .buttonStyle(.bordered).controlSize(.large).buttonBorderShape(.capsule).tint(Theme.accent)
        }
    }
}

// MARK: - Значки и обложки

/// Круглый значок в начале строки.
struct RowIcon: View {
    let name: String
    var filled = false
    var body: some View {
        Image(systemName: name)
            .font(.system(size: 17, weight: .semibold))
            .foregroundStyle(filled ? Color.white : Theme.accent)
            .frame(width: 40, height: 40)
            .background(filled ? Theme.fill : Theme.soft, in: .circle)
            .accessibilityHidden(true)
    }
}

/// Обложка рассказа: цвет говорит об авторе, рисунок о сюжете.
struct StoryCover: View {
    let story: Story
    var width: CGFloat = 54

    var body: some View {
        // У частей длинного рассказа в конце номер: «to-build-a-fire-2».
        let key = story.part == nil ? story.id : String(story.id.dropLast(2))
        CoverTile(symbol: Self.symbols[key] ?? "book.fill", colors: Self.colors(story.author), width: width)
    }

    static func colors(_ author: String) -> [Color] {
        switch author {
        case let a where a.contains("Wilde"): return [Color(hex: 0xC2577A), Color(hex: 0x6E3A78)]
        case let a where a.contains("Henry"): return [Color(hex: 0x2F8FA3), Color(hex: 0x1F4E79)]
        case let a where a.contains("Saki"): return [Color(hex: 0x8A8F3C), Color(hex: 0x4A5A2B)]
        case let a where a.contains("London"): return [Color(hex: 0xE07A3F), Color(hex: 0x38506B)]
        case let a where a.contains("Doyle"): return [Color(hex: 0x9C4A3A), Color(hex: 0x4B2C3B)]
        default: return [Color(hex: 0xE39A2B), Color(hex: 0xB4532A)]
        }
    }

    private static let symbols: [String: String] = [
        "the-fox-and-the-grapes": "leaf.fill",
        "the-dog-and-the-shadow": "dog.fill",
        "the-crow-and-the-pitcher": "bird.fill",
        "the-goose-that-laid-the-golden-eggs": "oval.portrait.fill",
        "the-shepherd-s-boy-and-the-wolf": "megaphone.fill",
        "the-lion-and-the-mouse": "pawprint.fill",
        "the-hare-and-the-tortoise": "tortoise.fill",
        "the-grasshopper-and-the-ants": "ant.fill",
        "the-north-wind-and-the-sun": "wind",
        "father-and-sons": "person.3.fill",
        "the-milkmaid-and-her-pail": "drop.fill",
        "the-bear-and-the-travellers": "figure.walk",
        "the-town-mouse-and-the-country-mouse": "house.fill",
        "mercury-and-the-woodman": "hammer.fill",
        "the-miller-his-son-and-their-ass": "figure.2",
        "the-selfish-giant": "tree.fill",
        "the-gift-of-the-magi": "gift.fill",
        "after-twenty-years": "clock.fill",
        "hearts-and-hands": "heart.fill",
        "the-open-window": "window.vertical.open",
        "the-nightingale-and-the-rose": "bird.fill",
        "the-romance-of-a-busy-broker": "chart.line.uptrend.xyaxis",
        "one-thousand-dollars": "dollarsign",
        "the-storyteller": "quote.bubble.fill",
        "a-service-of-love": "paintpalette.fill",
        "the-cop-and-the-anthem": "music.note",
        "dusk": "moon.fill",
        "a-retrieved-reformation": "lock.open.fill",
        "the-lumber-room": "key.fill",
        "the-devoted-friend": "person.2.fill",
        "to-build-a-fire": "flame.fill",
        "the-redheaded-league": "magnifyingglass",
        "the-adventure-of-the-blue-carbuncle": "diamond.fill",
    ]
}

/// Цветная плитка с рисунком: обложки рассказов и подкастов.
struct CoverTile: View {
    let symbol: String
    let colors: [Color]
    var width: CGFloat = 54

    var body: some View {
        LinearGradient(colors: colors, startPoint: .topLeading, endPoint: .bottomTrailing)
            .frame(width: width, height: width * 1.3)
            .overlay {
                Image(systemName: symbol)
                    .font(.system(size: width * 0.42, weight: .medium))
                    .foregroundStyle(.white.opacity(0.95))
            }
            .clipShape(.rect(cornerRadius: width * 0.24))
            .accessibilityHidden(true)
    }
}

extension Color {
    init(hex v: UInt32) {
        self.init(red: Double((v >> 16) & 0xFF) / 255, green: Double((v >> 8) & 0xFF) / 255, blue: Double(v & 0xFF) / 255)
    }
}
