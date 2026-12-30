import SwiftUI
import UIKit

struct PracticeView: View {
    @EnvironmentObject private var store: AppStore

    var body: some View {
        let mistakes = store.study.state.grammarMistakes.count
        List {
            Section {
                link("Грамматика", "text.book.closed", "14 тем, с упором на ошибки русскоязычных") { GrammarListView() }
                link("Работа над ошибками", "arrow.counterclockwise", mistakes == 0 ? "Пока пусто" : "\(mistakes) \(ruPlural(mistakes, "вопрос", "вопроса", "вопросов")) на повторение") { MistakesView() }
            }
            Section {
                link("Похожие звуки", "ear", "ship и sheep, bed и bet, west и vest") { SoundListView() }
                link("Повтор за диктором", "waveform", "Слушаете, повторяете, сравниваете") { ShadowingView() }
            }
            Section {
                link("Разговор", "mic", "30 тем, запись голоса и запрос для ИИ") { SpeakingListView() }
                link("Письмо", "square.and.pencil", "Короткие тексты и проверка") { WritingListView() }
            }
        }
        .paper()
        .navigationTitle("Практика")
    }

    private func link<D: View>(_ title: String, _ icon: String, _ detail: String, @ViewBuilder to destination: @escaping () -> D) -> some View {
        NavigationLink { destination() } label: {
            HStack(spacing: 14) {
                RowIcon(name: icon)
                VStack(alignment: .leading, spacing: 3) {
                    Text(title).font(.headline)
                    Text(detail).font(.subheadline).foregroundStyle(Theme.muted)
                }
            }
            .padding(.vertical, 4)
        }
        .listRowBackground(Theme.card)
    }
}

// MARK: - Грамматика

struct GrammarListView: View {
    @EnvironmentObject private var store: AppStore
    var body: some View {
        List(store.library.grammar) { t in
            NavigationLink { GrammarTopicView(topic: t) } label: {
                HStack {
                    VStack(alignment: .leading, spacing: 3) {
                        Text(t.title).font(.body.weight(.medium))
                        LevelTag(level: t.level)
                    }
                    Spacer()
                    if let b = store.study.state.grammarBest[t.id] {
                        Text("\(b) из \(t.q.count)").font(.subheadline).foregroundStyle(b == t.q.count ? Theme.accent : Theme.muted)
                    }
                }
            }
            .listRowBackground(Theme.card)
        }
        .paper()
        .navigationTitle("Грамматика")
        .navigationBarTitleDisplayMode(.inline)
    }
}

struct GrammarTopicView: View {
    let topic: GrammarTopic
    @EnvironmentObject private var store: AppStore

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 18) {
                Text(topic.title).font(.title.weight(.bold))
                Text(topic.intro).font(.title3)
                VStack(alignment: .leading, spacing: 12) {
                    ForEach(topic.rules, id: \.self) { r in
                        HStack(alignment: .firstTextBaseline, spacing: 10) {
                            Circle().fill(Theme.marker).frame(width: 9, height: 9)
                            Text(r)
                        }
                    }
                }
                .card()
                VStack(alignment: .leading, spacing: 10) {
                    ForEach(topic.examples, id: \.self) { Text($0).font(.english(.title3)) }
                }
                Text("После вопросов скажите вслух три своих предложения с этой конструкцией: правило закрепляется только в речи.")
                    .font(.subheadline).foregroundStyle(Theme.muted)
            }
            .padding(16)
        }
        .actionBar {
            NavigationLink {
                QuizView(title: topic.title,
                         items: topic.q.map { QuizItem(question: $0.q, options: $0.o, why: $0.why, english: true) },
                         onMistake: { i in store.update { let k = "\(topic.id)#\(i)"; if !$0.state.grammarMistakes.contains(k) { $0.state.grammarMistakes.append(k) } } }) { right in
                    store.update { $0.state.grammarBest[topic.id] = max($0.state.grammarBest[topic.id] ?? 0, right) }
                }
            } label: { Text("Восемь вопросов") }
            .buttonStyle(PrimaryButton())
        }
        .paper()
        .navigationBarTitleDisplayMode(.inline)
        .tracksTime(.study)
    }
}

struct MistakesView: View {
    @EnvironmentObject private var store: AppStore
    @State private var keys: [String] = []
    @State private var ready = false

    var body: some View {
        Group {
            if ready, !keys.isEmpty {
                QuizView(title: "Работа над ошибками", items: keys.compactMap(item), onCorrect: { i in
                    let k = keys[i]
                    store.update { $0.state.grammarMistakes.removeAll { $0 == k } }
                }) { _ in }
            } else {
                Text("Ошибок не осталось").foregroundStyle(Theme.muted).frame(maxWidth: .infinity, maxHeight: .infinity).paper()
            }
        }
        .onAppear {
            guard !ready else { return }
            keys = Array(store.study.state.grammarMistakes.filter { item($0) != nil }.prefix(12))
            ready = true
        }
    }

    private func item(_ key: String) -> QuizItem? {
        let p = key.split(separator: "#")
        guard p.count == 2, let i = Int(p[1]), let t = store.library.grammar.first(where: { $0.id == String(p[0]) }), i < t.q.count else { return nil }
        return QuizItem(question: t.q[i].q, options: t.q[i].o, why: t.q[i].why, english: true)
    }
}

// MARK: - Звуки

struct SoundListView: View {
    @EnvironmentObject private var store: AppStore
    var body: some View {
        List(store.library.sounds) { s in
            NavigationLink { SoundDrillView(contrast: s) } label: {
                Text(s.title).font(.body.weight(.medium)).padding(.vertical, 4)
            }
            .listRowBackground(Theme.card)
        }
        .paper()
        .navigationTitle("Похожие звуки")
        .navigationBarTitleDisplayMode(.inline)
    }
}

struct SoundDrillView: View {
    let contrast: SoundContrast
    @EnvironmentObject private var store: AppStore
    @EnvironmentObject private var speaker: Speaker
    @State private var pair: SoundPair?
    @State private var first = true
    @State private var answer: Bool?
    @State private var asked = 0
    @State private var right = 0

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 20) {
                Text(contrast.tip).card()
                if let p = pair {
                    HStack {
                        Text("Какое слово прозвучало?").font(.headline)
                        Spacer()
                        if asked > 0 { Text("\(right) из \(asked)").monospacedDigit().foregroundStyle(Theme.muted) }
                    }
                    GlassEffectContainer(spacing: 12) {
                        VStack(spacing: 16) {
                            Button { play() } label: {
                                Image(systemName: "speaker.wave.3.fill").font(.system(size: 34, weight: .semibold)).foregroundStyle(Theme.accent)
                                    .frame(width: 104, height: 104).contentShape(.circle)
                            }
                            .buttonStyle(.plain)
                            .glassEffect(.regular.interactive(), in: .circle)
                            .accessibilityLabel("Прослушать")
                            HStack(spacing: 16) {
                                choice(p.a, p.ia, isFirst: true)
                                choice(p.b, p.ib, isFirst: false)
                            }
                        }
                        .frame(maxWidth: .infinity)
                    }
                    if let a = answer {
                        Text(a == first ? "Верно" : "Прозвучало: \(first ? p.a : p.b)")
                            .font(.headline).foregroundStyle(a == first ? Theme.accent : Theme.wrong)
                        HStack(spacing: 12) {
                            Button { speaker.say(p.a, store.settings) } label: { Label(p.a, systemImage: "speaker.wave.2") }.buttonStyle(InlineButton())
                            Button { speaker.say(p.b, store.settings) } label: { Label(p.b, systemImage: "speaker.wave.2") }.buttonStyle(InlineButton())
                        }
                    }
                }
            }
            .padding(16)
        }
        .actionBar {
            if answer != nil { Button("Следующая пара") { withAnimation(.smooth) { nextPair() } }.buttonStyle(PrimaryButton()) }
        }
        .paper()
        .focusMode()
        .navigationTitle(contrast.title)
        .navigationBarTitleDisplayMode(.inline)
        .onAppear { if pair == nil { nextPair() } }
        .onDisappear { speaker.stop() }
        .tracksTime(.fluency)
    }

    private func choice(_ w: String, _ ipa: String, isFirst: Bool) -> some View {
        Button {
            guard answer == nil else { return }
            withAnimation(.smooth) { answer = isFirst }
            asked += 1
            if isFirst == first { right += 1 }
        } label: {
            VStack(spacing: 4) {
                Text(w).font(.english(.title, .bold))
                Text("/\(ipa)/").font(.subheadline).foregroundStyle(Theme.muted)
            }
            .frame(maxWidth: .infinity, minHeight: 116)
            .contentShape(.rect(cornerRadius: 32))
        }
        .buttonStyle(.plain)
        .glassEffect(.regular.tint(answer != nil && isFirst == first ? Theme.marker : nil).interactive(), in: .rect(cornerRadius: 32))
    }

    private func nextPair() {
        pair = contrast.pairs.filter { $0 != pair }.randomElement() ?? contrast.pairs.first
        first = Bool.random()
        answer = nil
        play()
    }

    private func play() { if let p = pair { speaker.say(first ? p.a : p.b, store.settings) } }
}

// MARK: - Повтор за диктором

struct ShadowingView: View {
    @EnvironmentObject private var store: AppStore
    @EnvironmentObject private var speaker: Speaker
    @StateObject private var recorder = Recorder()
    @State private var sentences: [String] = []
    @State private var index = 0
    @State private var heard: String?

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 18) {
                if index < sentences.count {
                    let s = sentences[index]
                    Text("Прослушайте два раза, затем повторите с той же мелодией и скоростью.").foregroundStyle(Theme.muted)
                    marked(s).font(.english(.title2, .semibold)).fixedSize(horizontal: false, vertical: true).card()
                    HStack(spacing: 12) {
                        Button { speaker.say(s, store.settings) } label: { Label("Образец", systemImage: "speaker.wave.2.fill") }.buttonStyle(InlineButton())
                        Button { speaker.say(s, store.settings, slow: true) } label: { Label("Медленно", systemImage: "tortoise.fill") }.buttonStyle(InlineButton())
                    }
                    if recorder.isRecognizing { ProgressView("Сравниваю с образцом") }
                    if let u = recorder.lastFile, !recorder.isRecording {
                        Button { recorder.play(u) } label: { Label("Моя запись", systemImage: "play.fill") }.buttonStyle(InlineButton())
                    }
                    if let h = heard {
                        Text(h.isEmpty ? "Речь не распозналась. Сравните запись с образцом на слух." : "Распознано: \(h)")
                            .font(.subheadline).foregroundStyle(Theme.muted)
                    }
                    if let p = recorder.problem { Text(p).font(.subheadline).foregroundStyle(Theme.wrong) }
                }
            }
            .padding(16)
        }
        .actionBar {
            if index < sentences.count {
                HStack(spacing: 12) {
                    Button("Следующее") { withAnimation(.smooth) { advance() } }.buttonStyle(QuietButton()).disabled(recorder.isRecording)
                    Button { Task { await toggle(sentences[index]) } } label: {
                        Label(recorder.isRecording ? "Стоп" : "Записать", systemImage: recorder.isRecording ? "stop.fill" : "mic.fill")
                    }
                    .buttonStyle(PrimaryButton(tint: recorder.isRecording ? Theme.record : Theme.fill))
                    .disabled(recorder.isRecognizing)
                }
            }
        }
        .paper()
        .focusMode()
        .navigationTitle("Повтор за диктором")
        .navigationBarTitleDisplayMode(.inline)
        .onAppear { if sentences.isEmpty { pick() } }
        .onDisappear { speaker.stop(); recorder.stop(); recorder.stopPlaying() }
        .tracksTime(.fluency)
    }

    /// Слова, которые распознались, остаются чёрными, остальные красные. Распознавание ошибается, поэтому это подсказка, а не оценка.
    private func marked(_ s: String) -> Text {
        guard let h = heard, !h.isEmpty else { return Text(s) }
        let ok = TextTools.matched(target: s, heard: h)
        var i = 0
        return s.split(separator: " ").reduce(Text("")) { acc, part in
            let isWord = !TextTools.normalize(String(part)).isEmpty
            let good = !isWord || (i < ok.count && ok[i])
            if isWord { i += 1 }
            return Text("\(acc)\(Text(String(part) + " ").foregroundStyle(good ? Theme.ink : Theme.wrong))")
        }
    }

    private func pick() {
        let study = store.study
        let mine = store.library.words.filter { study.state.cards[$0.id] != nil }
        let pool = (mine.shuffled().prefix(10) + store.library.words.shuffled().prefix(40)).map(\.e)
        sentences = pool.filter { (5...13).contains($0.split(separator: " ").count) }
    }

    private func advance() {
        recorder.stopPlaying()
        heard = nil
        if index + 1 < sentences.count { index += 1 } else { pick(); index = 0 }
    }

    private func toggle(_ s: String) async {
        if recorder.isRecording {
            guard let u = recorder.stop() else { return }
            heard = await recorder.transcribe(u) ?? ""
        } else {
            speaker.stop()
            heard = nil
            await recorder.start(keep: false)
        }
    }
}

// MARK: - Разговор

struct SpeakingListView: View {
    @EnvironmentObject private var store: AppStore
    @State private var files: [URL] = []
    @StateObject private var recorder = Recorder()

    var body: some View {
        List {
            Section {
                ForEach(store.library.speaking) { t in
                    NavigationLink { SpeakingView(topic: t) } label: { Text(t.topic).padding(.vertical, 3) }
                }
            } footer: { Text("Раз в месяц записывайте одну и ту же тему и сравнивайте: стало ли меньше пауз и ошибок.") }
            .listRowBackground(Theme.card)
            if !files.isEmpty {
                Section("Мои записи") {
                    ForEach(files, id: \.self) { u in
                        Button { recorder.isPlaying ? recorder.stopPlaying() : recorder.play(u) } label: {
                            Label(u.deletingPathExtension().lastPathComponent, systemImage: "play.circle")
                        }
                    }
                    .onDelete { set in
                        for i in set { try? FileManager.default.removeItem(at: files[i]) }
                        files = Recorder.saved()
                    }
                }
                .listRowBackground(Theme.card)
            }
        }
        .paper()
        .navigationTitle("Разговор")
        .navigationBarTitleDisplayMode(.inline)
        .onAppear { files = Recorder.saved() }
        .onDisappear { recorder.stopPlaying() }
    }
}

struct SpeakingView: View {
    let topic: SpeakingTopic
    @EnvironmentObject private var speaker: Speaker
    @StateObject private var recorder = Recorder()
    @State private var begun: Date?
    @State private var copied = false

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 18) {
                Text(topic.topic).font(.title2.weight(.bold))
                VStack(alignment: .leading, spacing: 10) {
                    Text("Постарайтесь использовать").font(.subheadline).foregroundStyle(Theme.muted)
                    ForEach(topic.phrases, id: \.self) { p in
                        HStack { Text(p).font(.english(.title3)).marked(); Spacer(); SayButton(text: p) }
                    }
                }
                .card()
                Text("Говорите две минуты без остановки. Если забыли слово, объясните его другими.").foregroundStyle(Theme.muted)
                if recorder.isRecording, let b = begun {
                    Text(b, style: .timer).font(.system(.largeTitle, design: .rounded).weight(.bold)).monospacedDigit()
                }
                if let u = recorder.lastFile {
                    Button { recorder.play(u) } label: { Label("Прослушать себя", systemImage: "play.fill") }.buttonStyle(InlineButton())
                }
                if let p = recorder.problem { Text(p).foregroundStyle(Theme.wrong) }
                VStack(alignment: .leading, spacing: 10) {
                    Text("Поговорить с ИИ").font(.headline)
                    Text("Скопируйте запрос и вставьте в любой ИИ-чат с голосовым режимом. Он попросит указывать на ошибки, а не исправлять молча.")
                        .font(.subheadline).foregroundStyle(Theme.muted)
                    Button(copied ? "Скопировано" : "Скопировать запрос") {
                        UIPasteboard.general.string = AIPrompts.talk(topic)
                        copied = true
                    }
                    .buttonStyle(InlineButton())
                }
                .card()
            }
            .padding(16)
        }
        .actionBar {
            Button { Task { await toggle() } } label: {
                Label(recorder.isRecording ? "Закончить" : "Начать запись", systemImage: recorder.isRecording ? "stop.fill" : "mic.fill")
            }
            .buttonStyle(PrimaryButton(tint: recorder.isRecording ? Theme.record : Theme.fill))
        }
        .paper()
        .focusMode()
        .navigationBarTitleDisplayMode(.inline)
        .onDisappear { recorder.stop(); recorder.stopPlaying() }
        .tracksTime(.output)
    }

    private func toggle() async {
        if recorder.isRecording { recorder.stop(); return }
        speaker.stop()
        await recorder.start(keep: true, name: topic.topic)
        begun = recorder.isRecording ? Date() : nil
    }
}

// MARK: - Письмо

struct WritingListView: View {
    @EnvironmentObject private var store: AppStore

    var body: some View {
        let entries = store.study.state.writing.sorted { $0.date > $1.date }
        List {
            NavigationLink { WritingEditor(entry: WritingEntry(date: Date(), topic: suggestion, text: "")) } label: {
                Label("Новый текст", systemImage: "square.and.pencil").font(.headline)
            }
            .listRowBackground(Theme.card)
            if !entries.isEmpty {
                Section("Мои тексты") {
                    ForEach(entries) { e in
                        NavigationLink { WritingEditor(entry: e) } label: {
                            VStack(alignment: .leading, spacing: 3) {
                                Text(e.text.isEmpty ? e.topic : e.text).font(.english(.body)).lineLimit(2)
                                Text("\(ruDate(e.date)), \(e.wordCount) \(ruPlural(e.wordCount, "слово", "слова", "слов"))")
                                    .font(.caption).foregroundStyle(Theme.muted)
                            }
                        }
                    }
                    .onDelete { set in
                        let ids = Set(set.map { entries[$0].id })
                        store.update { $0.state.writing.removeAll { ids.contains($0.id) } }
                    }
                }
                .listRowBackground(Theme.card)
            }
        }
        .paper()
        .navigationTitle("Письмо")
        .navigationBarTitleDisplayMode(.inline)
    }

    private var suggestion: String {
        let list = store.library.speaking
        return list[store.study.state.writing.count % list.count].topic
    }
}

struct WritingEditor: View {
    @State var entry: WritingEntry
    @EnvironmentObject private var store: AppStore
    @State private var copied = false
    @FocusState private var focused: Bool

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text(entry.topic).font(.headline)
            Text("Пишите 5–10 предложений без словаря. Проверять будете потом.").font(.subheadline).foregroundStyle(Theme.muted)
            TextEditor(text: $entry.text)
                .font(.english(.title3))
                .scrollContentBackground(.hidden)
                .padding(14)
                .background(Theme.card, in: .rect(cornerRadius: 28))
                .focused($focused)
                .autocorrectionDisabled()
            HStack {
                Text("\(entry.wordCount) \(ruPlural(entry.wordCount, "слово", "слова", "слов"))").foregroundStyle(Theme.muted)
                Spacer()
                Button(copied ? "Скопировано" : "Скопировать для проверки ИИ") {
                    UIPasteboard.general.string = AIPrompts.check(entry.text)
                    copied = true
                }
                .disabled(entry.wordCount == 0)
            }
            .font(.subheadline)
        }
        .padding(16)
        .paper()
        .navigationTitle("Текст")
        .navigationBarTitleDisplayMode(.inline)
        .toolbar { ToolbarItemGroup(placement: .keyboard) { Spacer(); Button("Готово") { focused = false } } }
        .onChange(of: entry.text) { _, _ in copied = false; persist() }
        .tracksTime(.output)
    }

    private func persist() {
        let e = entry
        store.update {
            if let i = $0.state.writing.firstIndex(where: { $0.id == e.id }) { $0.state.writing[i] = e }
            else if !e.text.isEmpty { $0.state.writing.append(e) }
        }
    }
}
