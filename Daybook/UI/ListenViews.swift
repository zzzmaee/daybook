import SwiftUI

struct ListenView: View {
    @EnvironmentObject private var store: AppStore
    @EnvironmentObject private var player: AudioPlayer

    var body: some View {
        List {
            Section {
                ForEach(store.library.feeds) { f in
                    NavigationLink { EpisodesView(feed: f) } label: {
                        HStack(spacing: 14) {
                            RowIcon(name: Self.icons[f.id] ?? "waveform")
                            VStack(alignment: .leading, spacing: 3) {
                                Text(f.title).font(.english(.headline))
                                Text(f.ru).font(.subheadline).foregroundStyle(Theme.muted)
                            }
                        }
                    }
                }
            } header: { Text("VOA Learning English") } footer: {
                Text("Архив передач в медленном темпе. Новых выпусков в лентах давно нет, но записи доступны. Нужен интернет.")
            }
            .listRowBackground(Theme.card)

            Section("Рассказы с диктором") {
                ForEach(store.library.stories.filter { $0.audio != nil }) { s in
                    Button {
                        if let u = s.audio.flatMap(URL.init(string:)) { player.play(Track(title: s.title, subtitle: s.author, url: u, page: nil)) }
                    } label: {
                        HStack(spacing: 14) {
                            StoryCover(story: s, width: 44)
                            VStack(alignment: .leading, spacing: 3) {
                                Text(s.title).font(.english(.headline)).foregroundStyle(Theme.ink)
                                Text(s.author).font(.english(.subheadline)).foregroundStyle(Theme.muted)
                            }
                            Spacer()
                            if let a = s.audio, store.study.state.heard.contains(a) { Image(systemName: "checkmark").accessibilityLabel("Прослушано") }
                            Image(systemName: "play.fill").foregroundStyle(Theme.accent)
                        }
                    }
                }
            }
            .listRowBackground(Theme.card)

            Section("Другие бесплатные материалы") {
                Link("LearnEnglish, British Council: слушание, чтение, письмо от A1 до C1", destination: URL(string: "https://learnenglish.britishcouncil.org/skills")!)
                Link("LibriVox: тысячи аудиокниг", destination: URL(string: "https://librivox.org/")!)
            }
            .listRowBackground(Theme.card)
        }
        .paper()
        .navigationTitle("Аудио")
    }

    private static let icons: [Int: String] = [
        987: "quote.bubble", 1581: "books.vertical", 4456: "text.book.closed", 5535: "questionmark.bubble", 955: "heart",
        1579: "atom", 979: "building.columns", 4791: "mountain.2", 986: "theatermasks", 1689: "dot.radiowaves.left.and.right",
    ]
}

struct EpisodesView: View {
    let feed: Feed
    @EnvironmentObject private var store: AppStore
    @EnvironmentObject private var player: AudioPlayer
    @State private var episodes: [Episode] = []
    @State private var loading = true
    @State private var failed = false

    var body: some View {
        List {
            if failed {
                VStack(alignment: .leading, spacing: 10) {
                    Text(episodes.isEmpty ? "Список не загрузился. Проверьте интернет." : "Показан сохранённый список: обновить не получилось.")
                    Button("Загрузить ещё раз") { Task { await load() } }.buttonStyle(InlineButton())
                }
                .listRowBackground(Theme.card)
            }
            ForEach(episodes) { e in
                Button { play(e) } label: {
                    HStack(alignment: .top, spacing: 12) {
                        RowIcon(name: player.track?.id == e.audio && player.isPlaying ? "pause.fill" : "play.fill", filled: player.track?.id == e.audio)
                        VStack(alignment: .leading, spacing: 3) {
                            Text(e.title).font(.english(.body, .semibold)).foregroundStyle(Theme.ink)
                            if !e.summary.isEmpty { Text(e.summary).font(.english(.subheadline)).foregroundStyle(Theme.muted).lineLimit(2) }
                            HStack(spacing: 8) {
                                if e.seconds > 0 { Text("\(max(1, e.seconds / 60)) мин") }
                                if let d = e.date { Text(ruDate(d, year: true)) }
                                if store.study.state.heard.contains(e.audio) { Text("прослушано").foregroundStyle(Theme.accent) }
                            }
                            .font(.caption).foregroundStyle(Theme.muted)
                        }
                    }
                    .padding(.vertical, 3)
                }
                .buttonStyle(.plain)
                .listRowBackground(Theme.card)
            }
        }
        .overlay { if loading && episodes.isEmpty { ProgressView("Загружаю выпуски") } }
        .paper()
        .navigationTitle(feed.title)
        .navigationBarTitleDisplayMode(.inline)
        .task { await load() }
        .refreshable { await load() }
    }

    private func load() async {
        if episodes.isEmpty { episodes = FeedLoader.cached(feed) }
        loading = true
        failed = false
        do { episodes = try await FeedLoader.load(feed) } catch { failed = !(error is CancellationError) }
        loading = false
    }

    private func play(_ e: Episode) {
        guard let u = URL(string: e.audio) else { return }
        if player.track?.id == e.audio { player.toggle(); return }
        player.play(Track(title: e.title, subtitle: feed.title, url: u, page: e.page.flatMap(URL.init(string:))))
    }
}

