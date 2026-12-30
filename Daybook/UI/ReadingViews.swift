import SwiftUI
import Translation

struct StoriesView: View {
    @EnvironmentObject private var store: AppStore

    var body: some View {
        let all = store.library.stories
        let fables = all.filter { $0.kind == "fable" }.sorted { $0.cover > $1.cover }
        let single = all.filter { $0.kind == "story" && $0.part == nil }.sorted { $0.cover > $1.cover }
        let long = Dictionary(grouping: all.filter { $0.part != nil }, by: \.title)
        List {
            Section {
                Text("Маркером отмечены слова, которые вы учите или ещё не знаете. Нажмите на любое слово, чтобы увидеть значение. Легче всего начать с басен: они занимают одну-две минуты.")
                    .font(.subheadline).foregroundStyle(Theme.muted)
                    .listRowBackground(Color.clear)
            }
            Section("Басни") { ForEach(fables) { row($0) } }
            Section("Рассказы") { ForEach(single) { row($0) } }
            ForEach(long.keys.sorted(), id: \.self) { t in
                Section("\(t), по частям") { ForEach(long[t] ?? []) { row($0) } }
            }
        }
        .paper()
        .navigationTitle("Чтение")
    }

    private func row(_ s: Story) -> some View {
        let done = store.study.state.finished.contains(s.id)
        return NavigationLink { ReaderView(story: s) } label: {
            HStack(alignment: .top, spacing: 14) {
                StoryCover(story: s)
                    .overlay(alignment: .bottomTrailing) {
                        if done {
                            Image(systemName: "checkmark.circle.fill").symbolRenderingMode(.palette).foregroundStyle(.white, Theme.fill)
                                .font(.title3).offset(x: 6, y: 6).accessibilityLabel("Прочитано")
                        }
                    }
                VStack(alignment: .leading, spacing: 5) {
                    Text(s.fullTitle).font(.english(.headline))
                    if (s.part ?? 1) == 1 { Text(s.desc).font(.subheadline).foregroundStyle(Theme.muted) }
                    HStack(spacing: 8) {
                        LevelTag(level: s.level, estimated: true)
                        Text("\(s.minutes) мин")
                        Text(verbatim: "знакомо \(Int(s.cover))\u{00A0}%")
                        if s.audio != nil { Image(systemName: "headphones").accessibilityLabel("Есть аудио") }
                    }
                    .lineLimit(1)
                    .font(.caption).foregroundStyle(Theme.muted)
                }
            }
            .padding(.vertical, 4)
        }
        .listRowBackground(Theme.card)
    }
}

struct ReaderView: View {
    let story: Story
    @EnvironmentObject private var store: AppStore
    @EnvironmentObject private var speaker: Speaker
    @EnvironmentObject private var player: AudioPlayer
    @AppStorage("readerSize") private var size = 19.0
    @State private var gloss: Gloss?
    @State private var glossParagraph = 0
    @State private var showWords = false
    @State private var storyWords: [Word] = []
    @State private var seen = SeenBox()

    /// Обычный класс: чтение не должно перерисовывать экран при каждой прокрутке.
    private final class SeenBox { var max = 0 }

    var body: some View {
        let hard = storyWords.filter { [.fresh, .learning].contains(store.study.status($0)) }
        let marks = Set(hard.map(\.id))
        ScrollViewReader { proxy in
            ScrollView {
                LazyVStack(alignment: .leading, spacing: 18) {
                    header(hard.count)
                    ForEach(Array(story.p.enumerated()), id: \.offset) { i, p in
                        ParagraphText(text: p, index: i, size: size, active: speaker.paragraph == i, marks: marks) { token, index in
                            glossParagraph = i
                            gloss = store.library.gloss(token, sentence: TextTools.sentence(around: index, in: p))
                        }
                        .equatable()
                        .id(i)
                        .onAppear { if i > seen.max { seen.max = i } }
                    }
                    footer
                }
                .padding(.horizontal, 20)
                .padding(.vertical, 16)
            }
            .onAppear {
                if storyWords.isEmpty { storyWords = store.library.deckWords(in: story) }
                seen.max = max(seen.max, store.study.state.readUpTo[story.id] ?? 0)
                if seen.max > 3, !store.study.state.finished.contains(story.id) {
                    DispatchQueue.main.async { proxy.scrollTo(seen.max - 1, anchor: .top) }
                }
            }
            .onChange(of: speaker.paragraph) { _, p in
                if let p { withAnimation { proxy.scrollTo(p, anchor: .center) } }
            }
        }
        .plainPaper()
        .hidesBarWhileReading()
        .navigationTitle(story.title)
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItem(placement: .topBarTrailing) {
                Button { listen() } label: {
                    Image(systemName: speaker.isSpeaking ? "stop.fill" : "speaker.wave.2").contentTransition(.symbolEffect(.replace))
                }
                .accessibilityLabel(speaker.isSpeaking ? "Остановить голос" : "Читать вслух голосом iPhone")
            }
            ToolbarSpacer(.fixed, placement: .topBarTrailing)
            ToolbarItem(placement: .topBarTrailing) {
                Menu {
                    if let a = story.audio, let u = URL(string: a) {
                        Button { speaker.stop(); player.play(Track(title: story.title, subtitle: "LibriVox", url: u, page: nil)) } label: {
                            Label("Включить запись диктора", systemImage: "headphones")
                        }
                    }
                    Button { size = min(size + 2, 31) } label: { Label("Крупнее", systemImage: "textformat.size.larger") }
                    Button { size = max(size - 2, 15) } label: { Label("Мельче", systemImage: "textformat.size.smaller") }
                } label: { Image(systemName: "textformat.size") }
                .accessibilityLabel("Настройки чтения")
            }
        }
        .sheet(item: $gloss) { g in
            GlossSheet(gloss: g) { player.pause(); speaker.read(story.p, from: glossParagraph, store.settings) }
                .presentationDetents([.medium, .large])
        }
        .sheet(isPresented: $showWords) {
            NavigationStack { StoryWordsView(words: hard) }.presentationDetents([.medium, .large])
        }
        .onAppear { player.countsTime = false }
        .onDisappear {
            player.countsTime = true
            speaker.stop()
            store.update { $0.state.readUpTo[story.id] = seen.max }
        }
        .tracksTime(.input)
    }

    private func listen() {
        if speaker.isSpeaking { speaker.stop() } else { player.pause(); speaker.read(story.p, from: 0, store.settings) }
    }

    private func header(_ n: Int) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            Text(story.fullTitle).font(.english(.largeTitle, .bold))
            Text(story.author).font(.english(.title3)).foregroundStyle(Theme.muted)
            if n > 0 {
                Button { showWords = true } label: {
                    Label("\(n) \(ruPlural(n, "слово", "слова", "слов")) из колоды в этом тексте", systemImage: "rectangle.on.rectangle")
                        .font(.subheadline.weight(.medium))
                }
                .buttonStyle(.bordered).buttonBorderShape(.capsule).tint(Theme.accent)
                    .padding(.top, 4)
            }
        }
        .padding(.bottom, 8)
    }

    private var footer: some View {
        VStack(alignment: .leading, spacing: 14) {
            Divider().overlay(Theme.line)
            if story.quiz.isEmpty {
                Button("Отметить прочитанным") { finish() }
                    .buttonStyle(InlineButton(strong: true))
                    .disabled(store.study.state.finished.contains(story.id))
            } else {
                NavigationLink {
                    QuizView(title: story.title, items: story.quiz.map { QuizItem(question: $0.q, options: $0.o, why: nil, english: true) }) { right in
                        finish()
                        store.update { $0.state.quizBest[story.id] = max($0.state.quizBest[story.id] ?? 0, right) }
                    }
                } label: { Text("Проверить понимание") }
                .buttonStyle(InlineButton(strong: true))
            }
            if let next {
                NavigationLink { ReaderView(story: next) } label: { Text("Следующая часть") }.buttonStyle(InlineButton())
            }
            Text("Текст: \(story.credit)").font(.caption).foregroundStyle(Theme.muted)
        }
        .padding(.top, 12)
    }

    private var next: Story? {
        guard let part = story.part else { return nil }
        return store.library.stories.first { $0.title == story.title && $0.part == part + 1 }
    }

    private func finish() { store.update { $0.state.finished.insert(story.id) } }
}

/// Абзац, в котором каждое слово можно нажать.
struct ParagraphText: View, Equatable {
    let text: String
    let index: Int
    let size: Double
    let active: Bool
    let marks: Set<String>
    let onTap: (String, Int) -> Void

    nonisolated static func == (a: Self, b: Self) -> Bool {
        a.text == b.text && a.size == b.size && a.active == b.active && a.marks == b.marks
    }

    var body: some View {
        if text == "* * *" {
            Text(verbatim: "* * *").frame(maxWidth: .infinity).foregroundStyle(Theme.muted)
        } else {
            Text(attributed)
                .font(.system(size: size, design: .serif))
                .lineSpacing(size * 0.32)
                .tint(Theme.ink)
                .foregroundStyle(Theme.ink)
                .overlay(alignment: .leading) {
                    if active { Capsule().fill(Theme.accent).frame(width: 3).padding(.leading, -11) }
                }
                .environment(\.openURL, OpenURLAction { url in
                    if let i = Int(url.lastPathComponent) {
                        let t = TextTools.tokens(text)
                        if i < t.count { onTap(t[i].text, i) }
                    }
                    return .handled
                })
        }
    }

    private var attributed: AttributedString {
        var out = AttributedString()
        for (i, t) in TextTools.tokens(text).enumerated() {
            var piece = AttributedString(t.text)
            if t.isWord {
                piece.link = URL(string: "daybook://word/\(i)")
                piece.foregroundColor = Theme.ink
                if let w = Library.shared.deckWord(t.text), marks.contains(w.id) { piece.backgroundColor = Theme.marker }
            }
            out += piece
        }
        return out
    }
}

struct GlossSheet: View {
    let gloss: Gloss
    let readFromHere: () -> Void
    @EnvironmentObject private var store: AppStore
    @Environment(\.dismiss) private var dismiss
    @State private var translateText: String?
    @State private var translating = false
    @State private var own = ""

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 14) {
                HStack {
                    VStack(alignment: .leading, spacing: 4) {
                        Text(gloss.lemma).font(.english(.largeTitle, .bold))
                        if !gloss.ipa.isEmpty { Text("/\(gloss.ipa)/").foregroundStyle(Theme.muted) }
                    }
                    Spacer()
                    SayButton(text: gloss.lemma)
                }
                if let w = gloss.word { Text(w.ru).font(.title3) }
                if !gloss.definition.isEmpty { Text(gloss.definition).font(.english(.body)) }
                if gloss.word == nil, gloss.definition.isEmpty {
                    Text("В словаре приложения этого слова нет. Воспользуйтесь переводчиком iOS.").foregroundStyle(Theme.muted)
                }
                HStack(spacing: 12) {
                    Button("Перевести слово") { translateText = gloss.shown; translating = true }.buttonStyle(InlineButton())
                    Button("Предложение") { translateText = gloss.sentence; translating = true }.buttonStyle(InlineButton())
                }
                Button { readFromHere(); dismiss() } label: { Label("Читать вслух отсюда", systemImage: "speaker.wave.2") }
                    .buttonStyle(InlineButton())
                if let w = gloss.word {
                    switch store.study.status(w) {
                    case .fresh, .assumed:
                        let queued = store.study.state.queueFirst.contains(w.id)
                        HStack(spacing: 12) {
                            Button("Уже знаю") { store.update { $0.markKnown(w.id) }; dismiss() }.buttonStyle(InlineButton())
                            Button(queued ? "В очереди" : "Учить") { store.update { $0.enqueue(w.id) }; dismiss() }
                                .buttonStyle(InlineButton(strong: true)).disabled(queued)
                        }
                    case .learning, .review: Text("Уже в повторении").foregroundStyle(Theme.accent)
                    case .known: Text("Отмечено как знакомое").foregroundStyle(Theme.accent)
                    }
                } else if store.study.word("my-\(gloss.lemma)") != nil {
                    Text("Уже в «Моих словах»").foregroundStyle(Theme.accent)
                } else {
                    TextField("Перевод для карточки", text: $own)
                        .padding(.horizontal, 18).padding(.vertical, 14)
                        .background(Theme.soft, in: .capsule)
                    Button("Добавить в мои слова") { add() }
                        .buttonStyle(InlineButton(strong: true))
                        .disabled(own.trimmingCharacters(in: .whitespaces).isEmpty && gloss.definition.isEmpty)
                }
            }
            .padding(24)
            .padding(.top, 8)
        }
        .translationPresentation(isPresented: $translating, text: translateText ?? "")
    }

    private func add() {
        let id = "my-\(gloss.lemma)"
        let w = Word(id: id, w: gloss.lemma, p: Library.shared.glossary.entries[gloss.lemma]?.dropFirst().first ?? "",
                     ru: own.trimmingCharacters(in: .whitespaces), t: "Мои слова", l: "B2", le: true, i: gloss.ipa,
                     d: gloss.definition, e: gloss.sentence.count < 220 ? gloss.sentence : "", es: 0, r: 0)
        store.update { $0.state.custom.append(w); $0.enqueue(id) }
        dismiss()
    }
}

struct StoryWordsView: View {
    let words: [Word]
    @EnvironmentObject private var store: AppStore
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        List(words) { w in
            HStack {
                VStack(alignment: .leading, spacing: 2) {
                    Text(w.w).font(.english(.body, .semibold))
                    Text(w.ru).font(.subheadline).foregroundStyle(Theme.muted)
                }
                Spacer()
                if store.study.status(w) == .learning {
                    StatusMark(status: .learning)
                } else {
                    let queued = store.study.state.queueFirst.contains(w.id)
                    Button(queued ? "В очереди" : "Учить") { store.update { $0.enqueue(w.id) } }
                        .buttonStyle(.bordered).buttonBorderShape(.capsule).disabled(queued)
                }
            }
            .listRowBackground(Theme.card)
        }
        .scrollContentBackground(.hidden)
        .navigationTitle("Слова из текста")
        .navigationBarTitleDisplayMode(.inline)
        .toolbar { ToolbarItem(placement: .confirmationAction) { Button("Готово") { dismiss() } } }
    }
}

struct QuizItem: Hashable {
    let question: String
    let options: [String]   // первый верный
    let why: String?
    let english: Bool
}

struct QuizView: View {
    let title: String
    let items: [QuizItem]
    var onMistake: (Int) -> Void = { _ in }
    var onCorrect: (Int) -> Void = { _ in }
    let onFinish: (Int) -> Void
    @EnvironmentObject private var store: AppStore
    @EnvironmentObject private var speaker: Speaker
    @Environment(\.dismiss) private var dismiss
    @State private var index = 0
    @State private var order: [Int] = []
    @State private var picked: Int?
    @State private var right = 0

    init(title: String, items: [QuizItem], onMistake: @escaping (Int) -> Void = { _ in },
         onCorrect: @escaping (Int) -> Void = { _ in }, onFinish: @escaping (Int) -> Void) {
        self.title = title
        self.items = items
        self.onMistake = onMistake
        self.onCorrect = onCorrect
        self.onFinish = onFinish
    }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 18) {
                if index < items.count { question(items[index]) } else { result }
            }
            .padding(20)
        }
        .actionBar {
            if index == items.count {
                Button("Готово") { dismiss() }.buttonStyle(PrimaryButton())
            } else if picked != nil {
                Button("Дальше") { withAnimation(.smooth) { advance() } }.buttonStyle(PrimaryButton())
            }
        }
        .paper()
        .focusMode()
        .navigationTitle(index < items.count ? "\(index + 1) из \(items.count)" : title)
        .navigationBarTitleDisplayMode(.inline)
        .onAppear { if order.isEmpty { shuffle() } }
        .tracksTime(.study)
    }

    @ViewBuilder
    private func question(_ it: QuizItem) -> some View {
        MarkerBar(value: Double(index) / Double(items.count))
        let gap = it.question.contains("___")
        Text(picked == nil || !gap ? it.question : Gap.fill(it.question, with: it.options[0]))
            .font(.english(.title2, .semibold))
            .fixedSize(horizontal: false, vertical: true)
        ForEach(order, id: \.self) { o in
            Button { pick(o) } label: {
                HStack {
                    Text(it.options[o] == "—" ? "ничего не нужно" : it.options[o]).font(.english(.body)).multilineTextAlignment(.leading)
                    Spacer()
                    if let p = picked, o == 0 || o == p {
                        Image(systemName: o == 0 ? "checkmark" : "xmark").foregroundStyle(o == 0 ? Theme.accent : Theme.wrong)
                    }
                }
                .padding(.horizontal, 20)
                .padding(.vertical, 16)
                .background(Theme.card, in: .rect(cornerRadius: 28))
                .overlay { RoundedRectangle(cornerRadius: 28).stroke(border(o), lineWidth: 2) }
                .contentShape(.rect(cornerRadius: 28))
            }
            .buttonStyle(.plain)
        }
        if let p = picked {
            VStack(alignment: .leading, spacing: 6) {
                Text(p == 0 ? "Верно" : "Неверно").font(.headline).foregroundStyle(p == 0 ? Theme.accent : Theme.wrong)
                if let why = it.why { Text(why) }
                if gap {
                    Button { speaker.say(Gap.fill(it.question, with: it.options[0]), store.settings) } label: {
                        Label("Прослушать предложение", systemImage: "speaker.wave.2")
                    }
                    .font(.subheadline)
                }
            }
        }
    }

    private var result: some View {
        VStack(alignment: .leading, spacing: 14) {
            Text("\(right) из \(items.count)").font(.largeTitle.weight(.bold))
            Text(right == items.count ? "Без ошибок." : "Вернитесь к ошибкам завтра: через день вспоминать полезнее, чем сразу.")
                .foregroundStyle(Theme.muted)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    private func border(_ o: Int) -> Color {
        guard let p = picked else { return .clear }
        return o == 0 ? Theme.accent : o == p ? Theme.wrong : .clear
    }
    private func shuffle() { order = index < items.count ? Array(items[index].options.indices).shuffled() : [] }
    private func pick(_ o: Int) {
        guard picked == nil else { return }
        withAnimation(.smooth(duration: 0.3)) { picked = o }
        if o == 0 { right += 1; onCorrect(index) } else { onMistake(index) }
    }
    private func advance() {
        index += 1
        picked = nil
        shuffle()
        if index == items.count { onFinish(right) }
    }
}
