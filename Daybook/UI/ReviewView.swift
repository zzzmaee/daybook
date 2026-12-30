import SwiftUI

struct ReviewView: View {
    @EnvironmentObject private var store: AppStore
    @EnvironmentObject private var speaker: Speaker
    @Environment(\.dismiss) private var dismiss

    @State private var session: Session?
    @State private var revealed = false
    @State private var typed = ""
    @State private var undo: (state: StudyState, session: Session)?
    @FocusState private var typing: Bool
    @Namespace private var glass

    var body: some View {
        Group {
            if let session, let id = session.current, let word = store.study.word(id) {
                let isIntro = store.study.state.cards[id] == nil && !session.introduced.contains(id)
                ScrollView {
                    if isIntro { intro(word) } else { recall(word) }
                }
                .actionBar { buttons(word, isIntro: isIntro) }
                .navigationTitle("Осталось \(session.remaining)")
            } else if session != nil {
                summary
            } else {
                Color.clear
            }
        }
        .paper()
        .focusMode()
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItem(placement: .topBarTrailing) {
                Button("Отменить", systemImage: "arrow.uturn.backward") {
                    guard let u = undo else { return }
                    store.restore(u.state)
                    session = u.session
                    undo = nil
                    reset()
                }
                .disabled(undo == nil)
            }
        }
        .onAppear(perform: begin)
        .onDisappear { speaker.stop() }
        .tracksTime(.study)
    }

    private func begin() {
        guard session == nil else { return }
        let now = Date()
        var s = Session(due: store.study.dueIDs(at: now), fresh: store.study.freshToday(at: now))
        s.next(at: now)
        session = s
    }

    private func reset() { revealed = false; typed = ""; typing = false }

    // MARK: Новое слово

    private func intro(_ w: Word) -> some View {
        VStack(alignment: .leading, spacing: 14) {
            Text("Новое слово").font(.subheadline.weight(.medium)).foregroundStyle(Theme.muted)
            WordFace(word: w)
        }
        .card()
        .padding(16)
        .onAppear { speaker.say(w.w, store.settings) }
        .id("intro-\(w.id)")
    }

    // MARK: Вспомнить слово

    private func recall(_ w: Word) -> some View {
        VStack(alignment: .leading, spacing: 16) {
            HStack {
                Text(w.partOfSpeech).font(.subheadline).foregroundStyle(Theme.muted)
                Spacer()
                LevelTag(level: w.l, estimated: w.le)
            }
            Text(w.ru.isEmpty ? TextTools.mask(w.d, word: w.w) : w.ru).font(.title.weight(.semibold))
            if !w.ru.isEmpty, !w.d.isEmpty {
                Text(TextTools.mask(w.d, word: w.w)).font(.english(.body)).foregroundStyle(Theme.muted)
            }
            if !w.e.isEmpty {
                Text(revealed ? w.e : TextTools.mask(w.e, word: w.w)).font(.english(.title3))
            }
            if store.settings.typeAnswers, !revealed {
                TextField("Напишите по-английски", text: $typed)
                    .font(.english(.title3))
                    .textInputAutocapitalization(.never)
                    .autocorrectionDisabled()
                    .focused($typing)
                    .submitLabel(.done)
                    .onSubmit { show(w) }
                    .padding(.horizontal, 18).padding(.vertical, 14)
                    .background(Theme.soft, in: .capsule)
            }
            if revealed {
                Divider().overlay(Theme.line)
                HStack {
                    VStack(alignment: .leading, spacing: 4) {
                        Text(w.w).font(.english(.largeTitle, .bold)).marked()
                        if !w.i.isEmpty { Text("/\(w.i)/").foregroundStyle(Theme.muted) }
                    }
                    Spacer()
                    SayButton(text: w.w)
                }
                if store.settings.typeAnswers, !typed.isEmpty {
                    let ok = TextTools.sameAnswer(typed, w.w)
                    Label(ok ? "Верно" : "Вы написали: \(typed)", systemImage: ok ? "checkmark" : "xmark")
                        .font(.subheadline.weight(.medium)).foregroundStyle(ok ? Theme.accent : Theme.wrong)
                }
                if !w.e.isEmpty {
                    Button { speaker.say(w.e, store.settings) } label: { Label("Прослушать пример", systemImage: "speaker.wave.2") }
                        .font(.subheadline)
                }
            }
        }
        .card()
        .padding(16)
        .id("recall-\(w.id)")
    }

    private func show(_ w: Word) {
        typing = false
        withAnimation(.smooth(duration: 0.4)) { revealed = true }
        speaker.say(w.w, store.settings)
    }

    // MARK: Кнопки

    @ViewBuilder
    private func buttons(_ w: Word, isIntro: Bool) -> some View {
        Group {
            if isIntro {
                HStack(spacing: 12) {
                    Button("Уже знаю") {
                        remember()
                        store.update { $0.markKnown(w.id) }
                        session?.skip(at: Date())
                        reset()
                    }
                    .buttonStyle(QuietButton())
                    Button("Учить") {
                        remember()
                        session?.introduce(at: Date())
                        reset()
                    }
                    .buttonStyle(PrimaryButton())
                }
            } else {
                answerBar(w)
            }
        }
    }

    /// Кнопка «Показать ответ» растекается в четыре оценки, после выбора они снова сливаются в одну каплю.
    private func answerBar(_ w: Word) -> some View {
        HStack(spacing: 8) {
            if revealed {
                ForEach(Rating.allCases, id: \.self) { r in
                    Button { rate(w, r) } label: {
                        VStack(spacing: 1) {
                            Text(r.title).font(.subheadline.weight(.semibold)).minimumScaleFactor(0.7)
                            Text(store.study.preview(w.id, r, at: Date()).shortLabel).font(.caption).opacity(0.85)
                        }
                        .lineLimit(1)
                        .padding(.horizontal, 4)
                        .foregroundStyle(r == .good ? Color.white : r == .again ? Theme.wrong : Theme.accent)
                        .frame(maxWidth: .infinity, minHeight: 60)
                        .contentShape(.capsule)
                    }
                    .glassEffect(.regular.tint(r == .good ? Theme.fill : nil).interactive(), in: .capsule)
                    .glassEffectID(r == .good ? "main" : "rate-\(r.rawValue)", in: glass)
                }
            } else {
                Button { show(w) } label: {
                    Text("Показать ответ").font(.headline).foregroundStyle(Color.white)
                        .frame(maxWidth: .infinity, minHeight: 60)
                        .contentShape(.capsule)
                }
                .glassEffect(.regular.tint(Theme.fill).interactive(), in: .capsule)
                .glassEffectID("main", in: glass)
            }
        }
        .buttonStyle(.plain)
    }

    private func remember() { if let session { undo = (store.study.state, session) } }

    private func rate(_ w: Word, _ r: Rating) {
        remember()
        let now = Date()
        store.update { $0.rate(w.id, r, at: now) }
        withAnimation(.smooth(duration: 0.4)) {
            session?.answered(nextDue: store.study.state.cards[w.id]?.due ?? now, at: now)
            reset()
        }
    }

    private var summary: some View {
        let l = store.study.log(Date())
        return ScrollView {
            VStack(alignment: .leading, spacing: 16) {
                Text("Слова на сегодня закончились").font(.title.weight(.bold))
                Text("Новых: \(l.newWords). Повторили: \(l.reviews), из них верно: \(l.correct).").font(.title3)
                Text("Дальше полезнее почитать: слова закрепляются, когда встречаются в тексте.").foregroundStyle(Theme.muted)
            }
            .padding(20)
            .frame(maxWidth: .infinity, alignment: .leading)
        }
        .actionBar { Button("Готово") { dismiss() }.buttonStyle(PrimaryButton()) }
        .navigationTitle("Слова")
    }
}

/// Быстрая проверка частых слов: знаю или не знаю.
struct GapCheckView: View {
    @EnvironmentObject private var store: AppStore
    @EnvironmentObject private var speaker: Speaker
    @State private var missed: Word?

    var body: some View {
        let list = store.study.gapCheck(limit: 500)
        ScrollView {
            VStack(alignment: .leading, spacing: 20) {
                if let w = missed {
                    WordFace(word: w).card()
                    Text("Добавили в начало очереди.").foregroundStyle(Theme.muted)
                } else if let w = list.first {
                    VStack(alignment: .leading, spacing: 14) {
                        Text("Знаете, что значит это слово?").foregroundStyle(Theme.muted)
                        HStack {
                            Text(w.w).font(.english(.largeTitle, .bold))
                            Spacer()
                            SayButton(text: w.w)
                        }
                        Text(w.partOfSpeech).foregroundStyle(Theme.muted)
                    }
                    .card()
                } else {
                    Text("Пробелов не осталось").font(.title2.weight(.bold))
                    Text("Все частые слова из вашей зоны проверены.").foregroundStyle(Theme.muted)
                }
            }
            .padding(16)
            .frame(maxWidth: .infinity, alignment: .leading)
        }
        .actionBar {
            if missed != nil {
                Button("Дальше") { withAnimation(.smooth) { missed = nil } }.buttonStyle(PrimaryButton())
            } else if let w = list.first {
                HStack(spacing: 12) {
                    Button("Не уверен") {
                        store.update { $0.enqueue(w.id) }
                        withAnimation(.smooth) { missed = w }
                        speaker.say(w.w, store.settings)
                    }
                    .buttonStyle(QuietButton())
                    Button("Знаю") { store.update { $0.markKnown(w.id) } }.buttonStyle(PrimaryButton())
                }
            }
        }
        .paper()
        .focusMode()
        .navigationTitle(list.isEmpty ? "Проверка" : "Осталось \(list.count)")
        .navigationBarTitleDisplayMode(.inline)
        .tracksTime(.study)
    }
}

struct PlacementView: View {
    @EnvironmentObject private var store: AppStore
    @Environment(\.dismiss) private var dismiss
    @State private var pages: [[String]] = []
    @State private var page = 0
    @State private var known: Set<String> = []
    @State private var result: VocabResult?

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 18) {
                if let r = result { resultView(r) }
                else if page < pages.count {
                    Text("Отметьте слова, значение которых вы точно знаете").font(.title3.weight(.semibold))
                    Text("Некоторых слов не существует: так тест проверяет, не угадываете ли вы.").font(.subheadline).foregroundStyle(Theme.muted)
                    LazyVGrid(columns: [GridItem(.adaptive(minimum: 140), spacing: 10)], spacing: 10) {
                        ForEach(pages[page], id: \.self) { w in
                            let on = known.contains(w)
                            Button { if on { known.remove(w) } else { known.insert(w) } } label: {
                                Text(w).font(.english(.body, .medium))
                                    .frame(maxWidth: .infinity, minHeight: 50)
                                    .background(on ? Theme.marker : Theme.card, in: .capsule)
                                    .contentShape(.capsule)
                            }
                            .buttonStyle(.plain)
                            .accessibilityAddTraits(on ? .isSelected : [])
                        }
                    }
                }
            }
            .padding(16)
        }
        .id(result == nil ? page : -1)   // новая страница открывается сверху
        .actionBar {
            if let r = result {
                if r.falseAlarms > 0.3 {
                    Button("Пройти ещё раз") { known = []; page = 0; result = nil }.buttonStyle(PrimaryButton())
                } else {
                    Button("Готово") { dismiss() }.buttonStyle(PrimaryButton())
                }
            } else if page < pages.count {
                Button(page + 1 < pages.count ? "Дальше, \(page + 1) из \(pages.count)" : "Узнать результат") { advance() }
                    .buttonStyle(PrimaryButton())
            }
        }
        .paper()
        .focusMode()
        .navigationTitle("Словарный запас")
        .navigationBarTitleDisplayMode(.inline)
        .onAppear {
            guard pages.isEmpty else { return }
            let all = (store.library.placement.bands.flatMap { $0 } + store.library.placement.fake).shuffled()
            let size = Int((Double(all.count) / 4).rounded(.up))
            pages = stride(from: 0, to: all.count, by: size).map { Array(all[$0..<min($0 + size, all.count)]) }
        }
    }

    private func advance() {
        if page + 1 < pages.count { page += 1; return }
        let r = VocabTest.estimate(known: known, placement: store.library.placement)
        result = r
        store.update {
            $0.state.vocabHistory.append(r)
            if r.falseAlarms <= 0.3 { $0.state.vocabSize = max(1000, r.size) }
        }
    }

    @ViewBuilder
    private func resultView(_ r: VocabResult) -> some View {
        if r.falseAlarms > 0.3 {
            Text("Результат ненадёжен").font(.title2.weight(.bold))
            Text("Вы отметили много слов, которых нет в английском. Пройдите тест ещё раз и отмечайте только то, что знаете точно. Прежняя настройка словаря сохранена.")
        } else {
            Text("Около \(r.size) слов").font(.largeTitle.weight(.bold))
            Text("Это приблизительная оценка: тест видит 60 слов из первых десяти тысяч. Сравнивайте её с собой раз в три месяца.")
                .foregroundStyle(Theme.muted)
            Text("Новые слова теперь подбираются начиная с этой границы. Более частые остались в «Проверке пробелов».")
        }
    }
}
