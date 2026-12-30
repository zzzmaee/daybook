import SwiftUI
import UniformTypeIdentifiers

struct StatsView: View {
    @EnvironmentObject private var store: AppStore

    var body: some View {
        let study = store.study
        let now = Date()
        ScrollView {
            VStack(alignment: .leading, spacing: 20) {
                VStack(alignment: .leading, spacing: 12) {
                    Text("Последние 14 дней").font(.headline)
                    bars(now)
                }
                .card()

                VStack(alignment: .leading, spacing: 12) {
                    Text("Баланс за неделю").font(.headline)
                    let s = study.strandSeconds(lastDays: 7, at: now)
                    let total = max(s.values.reduce(0, +), 1)
                    ForEach(Strand.allCases) { k in
                        VStack(alignment: .leading, spacing: 4) {
                            HStack {
                                Text(k.title).font(.subheadline)
                                Spacer()
                                Text(hours(s[k] ?? 0)).font(.subheadline).foregroundStyle(Theme.muted)
                            }
                            MarkerBar(value: (s[k] ?? 0) / total)
                        }
                    }
                    Text("Ориентир: примерно четверть времени на каждое направление.").font(.footnote).foregroundStyle(Theme.muted)
                }
                .card()

                VStack(spacing: 0) {
                    line("Всего занимались", hours(study.totalSeconds))
                    line("Дней подряд", "\(study.streak(at: now))")
                    line("Слов выучено", "\(study.learnedCount)")
                    line("Слов в работе", "\(study.learningCount)")
                    line("Отмечено знакомыми", "\(study.state.known.count)")
                    line("Верных ответов при повторении", study.retention(at: now).map { "\(Int(($0 * 100).rounded())) %" } ?? "пока мало данных")
                    line("Прочитано текстов", "\(study.state.finished.count)", last: true)
                }
                .card()
                Text("Хорошая доля верных ответов: 85–90 %. Если меньше 80 %, уменьшите число новых слов в настройках.")
                    .font(.footnote).foregroundStyle(Theme.muted)

                if !study.state.vocabHistory.isEmpty {
                    VStack(spacing: 0) {
                        Text("Словарный запас по тесту").font(.headline).frame(maxWidth: .infinity, alignment: .leading)
                        ForEach(study.state.vocabHistory.reversed(), id: \.date) { r in
                            line(ruDate(r.date, year: true), "около \(r.size)",
                                 last: r.date == study.state.vocabHistory.first?.date)
                        }
                    }
                    .card()
                }
            }
            .padding(16)
        }
        .paper()
        .navigationTitle("Мой прогресс")
        .navigationBarTitleDisplayMode(.inline)
    }

    private func bars(_ now: Date) -> some View {
        let study = store.study
        let days = (0..<14).reversed().compactMap { study.calendar.date(byAdding: .day, value: -$0, to: now) }
        let mins = days.map { study.log($0).total / 60 }
        let top = max(mins.max() ?? 0, Double(store.settings.minutesPerDay), 1)
        return HStack(alignment: .bottom, spacing: 5) {
            ForEach(Array(days.enumerated()), id: \.offset) { i, d in
                VStack(spacing: 4) {
                    RoundedRectangle(cornerRadius: 3)
                        .fill(mins[i] >= Double(store.settings.minutesPerDay) ? Theme.accent : Theme.progress)
                        .frame(height: max(3, 90 * mins[i] / top))
                    Text("\(study.calendar.component(.day, from: d))").font(.caption2).foregroundStyle(Theme.muted)
                }
                .frame(maxWidth: .infinity)
                .accessibilityElement()
                .accessibilityLabel("\(study.calendar.component(.day, from: d)) число: \(Int(mins[i])) минут")
            }
        }
        .frame(height: 112, alignment: .bottom)
    }

    private func line(_ a: String, _ b: String, last: Bool = false) -> some View {
        VStack(spacing: 0) {
            HStack { Text(a); Spacer(); Text(b).foregroundStyle(Theme.muted).monospacedDigit() }.padding(.vertical, 10)
            if !last { Divider().overlay(Theme.line) }
        }
    }
}

struct SettingsView: View {
    @EnvironmentObject private var store: AppStore
    @EnvironmentObject private var speaker: Speaker
    @State private var backup: URL?
    @State private var importing = false
    @State private var message: String?

    var body: some View {
        Form {
            Section("Нагрузка") {
                Picker("Минут в день", selection: store.binding(\.minutesPerDay)) {
                    ForEach([15, 30, 45, 60], id: \.self) { Text("\($0)").tag($0) }
                }
                Stepper("Новых слов в день: \(store.settings.newPerDay)", value: store.binding(\.newPerDay), in: 0...40)
                Stepper("Словарный запас: \(store.study.state.vocabSize)", value: Binding(
                    get: { store.study.state.vocabSize }, set: { v in store.update { $0.state.vocabSize = v } }), in: 1000...10000, step: 250)
            }
            .listRowBackground(Theme.card)
            Section {
                Toggle("Печатать ответ", isOn: store.binding(\.typeAnswers))
                Toggle("Британский голос", isOn: store.binding(\.britishVoice))
                VStack(alignment: .leading) {
                    Text("Скорость голоса")
                    Slider(value: store.binding(\.speechRate), in: 0.3...0.6) { editing in
                        if !editing { speaker.say("This is how fast I am going to speak.", store.settings) }
                    }
                }
            } header: { Text("Слова и голос") } footer: {
                Text("Естественнее звучат улучшенные голоса. Их можно скачать в Настройках iOS: Универсальный доступ, Устный контент, Голоса.")
            }
            .listRowBackground(Theme.card)
            Section("Напоминание") {
                Toggle("Каждый день", isOn: Binding(get: { store.settings.reminderOn }, set: { v in setReminder(v, store.settings.reminderHour, store.settings.reminderMinute) }))
                if store.settings.reminderOn {
                    DatePicker("Время", selection: Binding(
                        get: { Calendar.current.date(from: DateComponents(hour: store.settings.reminderHour, minute: store.settings.reminderMinute)) ?? Date() },
                        set: { d in
                            let c = Calendar.current.dateComponents([.hour, .minute], from: d)
                            setReminder(true, c.hour ?? 20, c.minute ?? 0)
                        }), displayedComponents: .hourAndMinute)
                }
            }
            .listRowBackground(Theme.card)
            Section {
                if let backup { ShareLink("Сохранить копию прогресса", item: backup) }
                Button("Восстановить из копии") { importing = true }
            } header: { Text("Данные") } footer: { Text("Прогресс хранится только на этом iPhone. Восстановление заменит текущий прогресс.") }
            .listRowBackground(Theme.card)
            Section { NavigationLink("Источники и лицензии") { SourcesView() } }.listRowBackground(Theme.card)
        }
        .paper()
        .navigationTitle("Настройки")
        .navigationBarTitleDisplayMode(.inline)
        .onAppear { backup = store.exportFile() }
        .fileImporter(isPresented: $importing, allowedContentTypes: [.json]) { result in
            do { try store.importFile(result.get()); message = "Прогресс восстановлен." }
            catch { message = "Этот файл не похож на копию Daybook. Прогресс не изменён." }
        }
        .alert(message ?? "", isPresented: Binding(get: { message != nil }, set: { if !$0 { message = nil } })) { Button("Понятно", role: .cancel) {} }
    }

    private func setReminder(_ on: Bool, _ h: Int, _ m: Int) {
        store.update { $0.state.settings.reminderOn = on; $0.state.settings.reminderHour = h; $0.state.settings.reminderMinute = m }
        Task {
            if await !Reminders.set(on: on, hour: h, minute: m) {
                store.update { $0.state.settings.reminderOn = false }
                message = "Уведомления запрещены. Разрешите их в Настройках iOS, раздел Daybook."
            }
        }
    }
}

struct SourcesView: View {
    @EnvironmentObject private var store: AppStore
    var body: some View {
        List {
            Section {
                ForEach(store.library.sources) { s in
                    VStack(alignment: .leading, spacing: 4) {
                        Text(s.id).font(.headline)
                        Text(s.what).font(.subheadline)
                        Text(s.license).font(.footnote).foregroundStyle(Theme.muted)
                        if let u = URL(string: s.url) { Link("Открыть страницу", destination: u).font(.footnote) }
                    }
                    .padding(.vertical, 4)
                }
            } footer: {
                Text("Русские переводы слов, правила, упражнения, вопросы к текстам и примеры без номера Tatoeba написаны для этого приложения.")
            }
            .listRowBackground(Theme.card)
        }
        .paper()
        .navigationTitle("Источники")
        .navigationBarTitleDisplayMode(.inline)
    }
}
