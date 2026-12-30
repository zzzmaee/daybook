import SwiftUI

struct WordsView: View {
    @EnvironmentObject private var store: AppStore
    @State private var reviewing = false

    var body: some View {
        let study = store.study
        let now = Date()
        let due = study.dueIDs(at: now).count
        let fresh = study.freshToday(at: now).count
        ScrollView {
            VStack(alignment: .leading, spacing: 20) {
                HStack(alignment: .top) {
                    stat("\(due)", "повторить")
                    stat("\(fresh)", "новых")
                    stat("\(study.learnedCount)", "выучено")
                }
                .padding(.horizontal, 4)

                VStack(spacing: 0) {
                    let gap = study.gapCheck(limit: 500).count
                    NavigationLink { GapCheckView() } label: {
                        row("Проверка пробелов", gap == 0 ? "Все частые слова проверены" : "\(gap) частых слов, которые вы, скорее всего, знаете")
                    }
                    Divider().overlay(Theme.line)
                    NavigationLink { PlacementView() } label: {
                        row("Тест словарного запаса", study.state.vocabHistory.last.map { "Последний результат: около \($0.size) слов" } ?? "Ещё не проходили")
                    }
                }
                .buttonStyle(.plain)
                .card()

                VStack(alignment: .leading, spacing: 0) {
                    Text("Темы").font(.title3.weight(.bold)).padding(.bottom, 8)
                    if !study.state.custom.isEmpty {
                        NavigationLink { WordListView(title: "Мои слова", words: study.state.custom) } label: {
                            row("Мои слова", "\(study.state.custom.count)")
                        }
                        Divider().overlay(Theme.line)
                    }
                    ForEach(store.library.topics, id: \.self) { t in
                        let list = store.library.words.filter { $0.t == t }
                        let ready = list.filter { [.review, .known].contains(study.status($0)) }.count
                        NavigationLink { WordListView(title: t, words: list) } label: { row(t, "\(ready) из \(list.count)") }
                        if t != store.library.topics.last { Divider().overlay(Theme.line) }
                    }
                }
                .buttonStyle(.plain)
                .card()
            }
            .padding(16)
        }
        .actionBar {
            if due + fresh > 0 {
                Button("Начать") { reviewing = true }.buttonStyle(PrimaryButton())
            } else {
                Button("Ещё 5 новых слов") { store.update { $0.bonusNew(5, at: Date()) } }.buttonStyle(QuietButton())
            }
        }
        .paper()
        .navigationTitle("Слова")
        .navigationDestination(isPresented: $reviewing) { ReviewView() }
    }

    private func stat(_ n: String, _ label: String) -> some View {
        VStack(alignment: .leading, spacing: 0) {
            Text(n).font(.system(.largeTitle, design: .rounded).weight(.bold)).monospacedDigit()
            Text(label).font(.subheadline).foregroundStyle(Theme.muted)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .accessibilityElement(children: .combine)
    }

    private func row(_ title: String, _ detail: String) -> some View {
        HStack {
            VStack(alignment: .leading, spacing: 2) {
                Text(title).font(.body.weight(.medium)).foregroundStyle(Theme.ink)
                Text(detail).font(.subheadline).foregroundStyle(Theme.muted)
            }
            Spacer()
            Image(systemName: "chevron.right").font(.footnote.weight(.semibold)).foregroundStyle(Theme.muted)
        }
        .padding(.vertical, 11)
        .contentShape(Rectangle())
    }
}

struct WordListView: View {
    let title: String
    let words: [Word]
    @EnvironmentObject private var store: AppStore
    @State private var query = ""

    var body: some View {
        let q = query.lowercased()
        let list = words.filter { q.isEmpty || $0.w.lowercased().contains(q) || $0.ru.lowercased().contains(q) }
        List(list) { w in
            NavigationLink { WordDetailView(word: w) } label: {
                HStack {
                    VStack(alignment: .leading, spacing: 2) {
                        Text(w.w).font(.english(.body, .semibold))
                        Text(w.ru).font(.subheadline).foregroundStyle(Theme.muted)
                    }
                    Spacer()
                    StatusMark(status: store.study.status(w))
                }
            }
            .listRowBackground(Theme.card)
        }
        .overlay { if list.isEmpty { Text("Ничего не найдено").foregroundStyle(Theme.muted) } }
        .searchable(text: $query, prompt: "Слово или перевод")
        .paper()
        .navigationTitle(title)
        .navigationBarTitleDisplayMode(.inline)
    }
}

struct StatusMark: View {
    let status: Study.Status
    var body: some View {
        switch status {
        case .fresh: EmptyView()
        case .assumed: Text("частое").font(.caption).foregroundStyle(Theme.muted)
        case .learning: Text("учу").font(.caption.weight(.semibold)).padding(.horizontal, 8).padding(.vertical, 2).background(Theme.marker, in: .capsule)
        case .review: Text("выучено").font(.caption.weight(.semibold)).foregroundStyle(Theme.accent)
        case .known: Text("знаю").font(.caption).foregroundStyle(Theme.accent)
        }
    }
}

struct WordDetailView: View {
    let word: Word
    @EnvironmentObject private var store: AppStore
    @State private var examples: [TatoebaSentence] = []
    @State private var loading = false
    @State private var note: String?

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 18) {
                WordFace(word: word).card()
                if let c = store.study.state.cards[word.id] {
                    Text("Следующее повторение: \(ruDate(c.due))")
                        .font(.footnote).foregroundStyle(Theme.muted)
                }
                VStack(alignment: .leading, spacing: 12) {
                    Text("Примеры с переводом").font(.headline)
                    ForEach(examples) { s in
                        HStack(alignment: .top) {
                            VStack(alignment: .leading, spacing: 3) {
                                Text(s.text).font(.english(.body))
                                Text(s.russian).font(.subheadline).foregroundStyle(Theme.muted)
                                if let u = URL(string: "https://tatoeba.org/sentences/show/\(s.id)") {
                                    Link(destination: u) { Text(verbatim: "Tatoeba № \(s.id)" + (s.owner.map { ", \($0)" } ?? "")) }.font(.caption)
                                }
                            }
                            Spacer()
                            SayButton(text: s.text)
                        }
                    }
                    if let note { Text(note).font(.subheadline).foregroundStyle(Theme.muted) }
                    if examples.isEmpty {
                        Button(loading ? "Загружаю…" : "Загрузить из Tatoeba") { Task { await load() } }
                            .buttonStyle(InlineButton()).disabled(loading)
                    }
                }
                .card()
            }
            .padding(16)
        }
        .actionBar {
            HStack(spacing: 12) {
                let status = store.study.status(word)
                if status == .known {
                    Button("Учить заново") { store.update { $0.enqueue(word.id) } }.buttonStyle(QuietButton())
                } else {
                    Button("Уже знаю") { store.update { $0.markKnown(word.id) } }.buttonStyle(QuietButton())
                    if status == .fresh || status == .assumed {
                        let queued = store.study.state.queueFirst.contains(word.id)
                        Button(queued ? "В очереди" : "Учить") { store.update { $0.enqueue(word.id) } }
                            .buttonStyle(PrimaryButton()).disabled(queued)
                    }
                }
            }
        }
        .paper()
        .navigationTitle(word.w)
        .navigationBarTitleDisplayMode(.inline)
    }

    private func load() async {
        loading = true
        note = nil
        defer { loading = false }
        do {
            examples = try await Tatoeba.load(word.w)
            if examples.isEmpty { note = "Для этого слова переведённых примеров нет." }
        } catch { note = "Не удалось загрузить. Проверьте интернет и попробуйте ещё раз." }
    }
}

/// Лицо слова: само слово, транскрипция, перевод, определение и пример.
struct WordFace: View {
    let word: Word
    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack(alignment: .center) {
                VStack(alignment: .leading, spacing: 4) {
                    Text(word.w).font(.english(.largeTitle, .bold)).marked()
                    if !word.i.isEmpty { Text("/\(word.i)/").font(.body).foregroundStyle(Theme.muted) }
                }
                Spacer()
                SayButton(text: word.w)
            }
            HStack(spacing: 8) {
                LevelTag(level: word.l, estimated: word.le)
                Text(word.partOfSpeech).font(.subheadline).foregroundStyle(Theme.muted)
            }
            if !word.ru.isEmpty { Text(word.ru).font(.title3) }
            if !word.d.isEmpty { Text(word.d).font(.english(.body)).foregroundStyle(Theme.muted) }
            if !word.e.isEmpty {
                HStack(alignment: .top) {
                    Text(word.e).font(.english(.title3))
                    Spacer()
                    SayButton(text: word.e)
                }
                if word.es > 0 { Text(verbatim: "Tatoeba № \(word.es)").font(.caption2).foregroundStyle(Theme.muted) }
            }
        }
    }
}
