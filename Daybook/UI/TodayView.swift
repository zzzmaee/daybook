import SwiftUI

struct TodayView: View {
    @Binding var tab: AppTab
    @EnvironmentObject private var store: AppStore
    // Обновляются при возврате на экран, чтобы открытая страница не закрылась сама, когда ссылка на неё исчезнет.
    @State private var current: Story?
    @State private var offerTest = false
    @State private var opened: Study.Step?
    @ScaledMetric(relativeTo: .largeTitle) private var big = 72.0

    var body: some View {
        let now = Date()
        let study = store.study
        let spent = study.log(now).total / 60
        let goal = store.settings.minutesPerDay
        let steps = study.plan(for: now)
        let next = steps.first { !study.done($0, on: now) }
        ScrollView {
            VStack(alignment: .leading, spacing: 20) {
                VStack(alignment: .leading, spacing: 12) {
                    HStack(alignment: .lastTextBaseline, spacing: 8) {
                        Text("\(Int(spent))").font(.system(size: big, weight: .bold, design: .rounded)).monospacedDigit()
                            .contentTransition(.numericText())
                        Text("из \(goal) минут").font(.title2.weight(.medium)).foregroundStyle(Theme.muted)
                        Spacer(minLength: 0)
                    }
                    .accessibilityElement(children: .combine)
                    MarkerBar(value: spent / Double(max(goal, 1)))
                    let s = study.streak(at: now)
                    if s > 0 {
                        Label("\(s) \(ruPlural(s, "день", "дня", "дней")) подряд", systemImage: "flame.fill").font(.subheadline.weight(.semibold))
                    } else if spent < 5 {
                        Text("Мало времени? Пяти минут хватит, чтобы день был засчитан.")
                            .font(.subheadline).foregroundStyle(Theme.muted)
                    }
                }
                .padding(.horizontal, 4)
                .padding(.bottom, 4)

                VStack(spacing: 0) {
                    ForEach(steps) { step in
                        Button { open(step) } label: { stepRow(step, done: study.done(step, on: now)) }.buttonStyle(.plain)
                        if step != steps.last { Divider().overlay(Theme.line).padding(.leading, 54) }
                    }
                }
                .padding(.vertical, -6)
                .card()

                if offerTest {
                    NavigationLink { PlacementView() } label: {
                        notice("Проверьте словарный запас", "Это три минуты. От результата зависит, какие слова появятся в занятиях.")
                    }
                    .buttonStyle(.plain)
                }

                if let s = current {
                    NavigationLink { ReaderView(story: s) } label: {
                        HStack(spacing: 16) {
                            StoryCover(story: s)
                            VStack(alignment: .leading, spacing: 4) {
                                Text("Продолжить чтение").font(.footnote).foregroundStyle(Theme.muted)
                                Text(s.fullTitle).font(.english(.title3, .semibold)).foregroundStyle(Theme.ink).multilineTextAlignment(.leading)
                                Text(s.author).font(.english(.subheadline)).foregroundStyle(Theme.muted)
                            }
                        }
                        .card()
                    }
                    .buttonStyle(.plain)
                }
            }
            .padding(16)
        }
        .actionBar {
            if let next {
                Button { open(next) } label: { Label(start(next), systemImage: icon(next)) }.buttonStyle(PrimaryButton())
            }
        }
        .paper()
        .navigationTitle(title(now))
        .onAppear(perform: refresh)
        .navigationDestination(item: $opened) { destination($0) }
        .toolbar {
            ToolbarItem(placement: .topBarLeading) {
                NavigationLink { StatsView() } label: { Image(systemName: "chart.bar") }.accessibilityLabel("Мой прогресс")
            }
            ToolbarItem(placement: .topBarTrailing) {
                NavigationLink { SettingsView() } label: { Image(systemName: "gearshape") }.accessibilityLabel("Настройки")
            }
        }
    }

    private func refresh() {
        let st = store.study.state
        offerTest = st.vocabHistory.isEmpty
        current = store.library.stories.first { (st.readUpTo[$0.id] ?? 0) > 0 && !st.finished.contains($0.id) }
    }

    private func title(_ d: Date) -> String {
        let f = DateFormatter()
        f.locale = Locale(identifier: "ru_RU")
        f.dateFormat = "EEEE, d MMMM"
        let s = f.string(from: d)
        return s.prefix(1).uppercased() + s.dropFirst()
    }

    private func notice(_ title: String, _ text: String) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            Text(title).font(.headline).foregroundStyle(Theme.ink)
            Text(text).font(.subheadline).foregroundStyle(Theme.muted)
                .lineLimit(nil)
                .fixedSize(horizontal: false, vertical: true)
        }
        .card()
    }

    private func stepRow(_ step: Study.Step, done: Bool) -> some View {
        HStack(spacing: 14) {
            RowIcon(name: done ? "checkmark" : icon(step), filled: done)
            VStack(alignment: .leading, spacing: 2) {
                Text(name(step)).font(.headline).foregroundStyle(Theme.ink)
                Text(detail(step)).font(.subheadline).foregroundStyle(Theme.muted)
            }
            Spacer(minLength: 8)
            Text("\(step.minutes) мин").font(.subheadline).foregroundStyle(Theme.muted)
        }
        .padding(.vertical, 12)
        .contentShape(Rectangle())
        .accessibilityElement(children: .combine)
        .accessibilityValue(done ? "Готово" : "Не сделано")
    }

    private func open(_ step: Study.Step) {
        if step.kind == .input { tab = .read } else { opened = step }
    }

    @ViewBuilder
    private func destination(_ step: Study.Step) -> some View {
        switch step.kind {
        case .words: ReviewView()
        case .input: StoriesView()
        case .sound: SoundListView()
        case .grammar: GrammarListView()
        case .speaking: SpeakingListView()
        case .writing: WritingListView()
        }
    }

    private func icon(_ s: Study.Step) -> String {
        switch s.kind {
        case .words: return "rectangle.on.rectangle"
        case .input: return "book"
        case .sound: return "waveform"
        case .grammar: return "text.book.closed"
        case .speaking: return "mic"
        case .writing: return "square.and.pencil"
        }
    }

    private func start(_ s: Study.Step) -> String {
        switch s.kind {
        case .words: return "Учить слова"
        case .input: return "Почитать"
        case .sound: return "Потренировать звуки"
        case .grammar: return "Разобрать правило"
        case .speaking: return "Поговорить вслух"
        case .writing: return "Написать текст"
        }
    }

    private func name(_ s: Study.Step) -> String {
        switch s.kind {
        case .words: return "Слова"
        case .input: return "Чтение или аудио"
        case .sound: return "Произношение"
        case .grammar: return "Грамматика"
        case .speaking: return "Разговор"
        case .writing: return "Письмо"
        }
    }

    private func detail(_ s: Study.Step) -> String {
        let now = Date()
        switch s.kind {
        case .words:
            let d = store.study.dueIDs(at: now).count, n = store.study.freshToday(at: now).count
            return d + n == 0 ? "На сегодня всё" : "\(d) повторить, \(n) новых"
        case .input: return "Рассказ, басня или подкаст"
        case .sound: return "Пары звуков или повтор за диктором"
        case .grammar: return "Одна тема и восемь вопросов"
        case .speaking: return "Две минуты вслух на тему, лучше две темы"
        case .writing: return "Короткий текст, потом проверка"
        }
    }
}
