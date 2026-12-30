import Foundation

/// Вся логика занятий без интерфейса: её можно проверять тестами.
struct Study {
    var state: StudyState
    let words: [Word]
    let byID: [String: Word]
    var calendar = Calendar.current
    var fsrs = FSRS()

    init(state: StudyState, words: [Word]) {
        self.state = state
        self.words = words
        self.byID = Dictionary(uniqueKeysWithValues: words.map { ($0.id, $0) })
    }

    func word(_ id: String) -> Word? { byID[id] ?? state.custom.first { $0.id == id } }

    // MARK: Дни

    func key(_ date: Date) -> String {
        let c = calendar.dateComponents([.year, .month, .day], from: date)
        return String(format: "%04d-%02d-%02d", c.year ?? 0, c.month ?? 0, c.day ?? 0)
    }
    func log(_ date: Date) -> DayLog { state.days[key(date)] ?? DayLog() }

    mutating func addTime(_ seconds: Double, _ strand: Strand, at now: Date) {
        guard seconds > 0 else { return }
        state.days[key(now), default: DayLog()].seconds[strand.rawValue, default: 0] += seconds
    }

    /// День засчитан, если набрано хотя бы 5 минут. Сегодняшний пропуск серию ещё не обрывает.
    func streak(at now: Date) -> Int {
        var n = 0
        var day = calendar.startOfDay(for: now)
        if log(day).total >= 300 { n += 1 }
        while let prev = calendar.date(byAdding: .day, value: -1, to: day), log(prev).total >= 300 {
            n += 1
            day = prev
        }
        return n
    }

    // MARK: Слова

    /// Слова из частотной зоны, которую человек почти наверняка знает: в новые не попадают, но их можно проверить.
    var assumedKnownRank: Int { max(500, Int(Double(state.vocabSize) * 0.85)) }

    func isAssumedKnown(_ w: Word) -> Bool {
        !w.isPhrase && w.r <= assumedKnownRank && state.cards[w.id] == nil
            && !state.known.contains(w.id) && !state.queueFirst.contains(w.id)
    }

    enum Status { case fresh, assumed, learning, review, known }
    func status(_ w: Word) -> Status {
        if state.known.contains(w.id) { return .known }
        if let c = state.cards[w.id] { return c.state == .review ? .review : .learning }
        return isAssumedKnown(w) ? .assumed : .fresh
    }

    func endOfDay(_ now: Date) -> Date {
        calendar.date(byAdding: .day, value: 1, to: calendar.startOfDay(for: now)) ?? now
    }

    /// Карточки, которые пора повторить: дневные считаем до конца суток, минутные только когда подошёл срок.
    func dueIDs(at now: Date) -> [String] {
        let end = endOfDay(now)
        return state.cards
            .filter { id, c in word(id) != nil && !state.known.contains(id) && (c.state == .review ? c.due < end : c.due <= now) }
            .sorted { $0.value.due == $1.value.due ? $0.key < $1.key : $0.value.due < $1.value.due }
            .map(\.key)
    }

    /// Очередь новых слов: сначала добавленные вручную, потом колода от частых к редким, каждое пятое место у выражений.
    func freshIDs(limit: Int) -> [String] {
        guard limit > 0 else { return [] }
        var out: [String] = []
        var seen = Set<String>()
        func take(_ id: String) {
            if out.count < limit, state.cards[id] == nil, !state.known.contains(id), seen.insert(id).inserted { out.append(id) }
        }
        state.queueFirst.forEach(take)
        let pool = words.filter { state.cards[$0.id] == nil && !state.known.contains($0.id) && !isAssumedKnown($0) }
        let single = pool.filter { !$0.isPhrase }.sorted { $0.r == $1.r ? $0.id < $1.id : $0.r < $1.r }
        let phrases = pool.filter(\.isPhrase)
        var i = 0, j = 0
        while out.count < limit, i < single.count || j < phrases.count {
            if (out.count % 5 == 4 || i >= single.count), j < phrases.count { take(phrases[j].id); j += 1 }
            else if i < single.count { take(single[i].id); i += 1 }
            else { break }
        }
        return out
    }

    func freshToday(at now: Date) -> [String] {
        let l = log(now)
        return freshIDs(limit: max(0, state.settings.newPerDay + l.extra - l.newWords))
    }

    mutating func bonusNew(_ n: Int, at now: Date) {
        let l = log(now)
        state.days[key(now), default: DayLog()].extra = max(l.extra, l.newWords - state.settings.newPerDay) + n
    }

    /// Слова из «почти наверняка знакомых», которые ещё не проверяли.
    func gapCheck(limit: Int) -> [Word] {
        Array(words.filter { isAssumedKnown($0) && !state.gapChecked.contains($0.id) }
            .sorted { $0.r == $1.r ? $0.id < $1.id : $0.r > $1.r }
            .prefix(limit))
    }

    mutating func markKnown(_ id: String) {
        state.known.insert(id)
        state.gapChecked.insert(id)
        state.cards[id] = nil
        state.queueFirst.removeAll { $0 == id }
    }

    mutating func enqueue(_ id: String) {
        state.known.remove(id)
        state.gapChecked.insert(id)
        if state.cards[id] == nil, !state.queueFirst.contains(id) { state.queueFirst.append(id) }
    }

    mutating func rate(_ id: String, _ rating: Rating, at now: Date) {
        let isNew = state.cards[id] == nil
        let old = state.cards[id] ?? Card(due: now)
        state.cards[id] = fsrs.review(old, rating, at: now)
        state.queueFirst.removeAll { $0 == id }
        var l = log(now)
        if isNew { l.newWords += 1 }
        if old.state == .review {
            l.reviews += 1
            if rating != .again { l.correct += 1 }
        }
        state.days[key(now)] = l
    }

    func preview(_ id: String, _ rating: Rating, at now: Date) -> TimeInterval {
        fsrs.review(state.cards[id] ?? Card(due: now), rating, at: now).due.timeIntervalSince(now)
    }

    /// Доля верных ответов при повторении за последние 30 дней. Ориентир: 85–90 %.
    func retention(at now: Date) -> Double? {
        var r = 0, c = 0
        for k in 0..<30 {
            guard let d = calendar.date(byAdding: .day, value: -k, to: now) else { continue }
            r += log(d).reviews
            c += log(d).correct
        }
        return r >= 20 ? Double(c) / Double(r) : nil
    }

    var learnedCount: Int { state.cards.values.filter { $0.state == .review }.count }
    var learningCount: Int { state.cards.values.filter { $0.state != .review }.count }
    var totalSeconds: Double { state.days.values.reduce(0) { $0 + $1.total } }

    func strandSeconds(lastDays: Int, at now: Date) -> [Strand: Double] {
        var out: [Strand: Double] = [:]
        for k in 0..<lastDays {
            guard let d = calendar.date(byAdding: .day, value: -k, to: now) else { continue }
            let l = log(d)
            for s in Strand.allCases { out[s, default: 0] += l.seconds[s.rawValue] ?? 0 }
        }
        return out
    }

    // MARK: План дня

    struct Step: Identifiable, Hashable {
        enum Kind: String { case words, input, sound, grammar, speaking, writing }
        let kind: Kind
        let minutes: Int
        var id: String { kind.rawValue }
        var strand: Strand {
            switch kind {
            case .words, .grammar: return .study
            case .input: return .input
            case .sound: return .fluency
            case .speaking, .writing: return .output
            }
        }
    }

    /// Расписание B1–B2: в будни слова, чтение или слушание и произношение, в субботу разговор, в воскресенье письмо и ошибки.
    func plan(for date: Date) -> [Step] {
        let m = state.settings.minutesPerDay
        func part(_ share: Double) -> Int { max(3, Int((Double(m) * share).rounded())) }
        switch calendar.component(.weekday, from: date) {
        case 7: return [Step(kind: .words, minutes: part(0.3)), Step(kind: .speaking, minutes: part(0.7))]
        case 1: return [Step(kind: .words, minutes: part(0.25)), Step(kind: .writing, minutes: part(0.5)),
                        Step(kind: .grammar, minutes: part(0.25))]
        case 3, 5: return [Step(kind: .words, minutes: part(0.33)), Step(kind: .input, minutes: part(0.42)),
                           Step(kind: .grammar, minutes: part(0.25))]
        default: return [Step(kind: .words, minutes: part(0.33)), Step(kind: .input, minutes: part(0.5)),
                         Step(kind: .sound, minutes: part(0.17))]
        }
    }

    /// Сколько минут уже ушло на шаг. Слова и грамматика делят одно направление: сначала заполняются слова.
    func done(_ step: Step, on date: Date) -> Bool {
        let l = log(date)
        let spent = (l.seconds[step.strand.rawValue] ?? 0) / 60
        let same = plan(for: date).filter { $0.strand == step.strand }
        guard let i = same.firstIndex(of: step) else { return false }
        let need = same.prefix(i + 1).reduce(0) { $0 + $1.minutes }
        if step.kind == .words, dueIDs(at: date).isEmpty, freshToday(at: date).isEmpty { return true }
        return spent >= Double(need) * 0.9
    }
}

// MARK: - Тест словарного запаса

enum VocabTest {
    /// Каждая группа представляет тысячу слов. Ответы «знаю» на выдуманные слова уменьшают оценку.
    static func estimate(known: Set<String>, placement: Placement) -> VocabResult {
        let fa = placement.fake.isEmpty ? 0 : Double(placement.fake.filter(known.contains).count) / Double(placement.fake.count)
        var total = 0.0
        for band in placement.bands where !band.isEmpty {
            let hit = Double(band.filter(known.contains).count) / Double(band.count)
            total += fa >= 1 ? 0 : max(0, (hit - fa) / (1 - fa)) * 1000
        }
        return VocabResult(date: Date(), size: Int((total / 100).rounded()) * 100, falseAlarms: fa)
    }
}

// MARK: - Текст

enum TextTools {
    /// Прячет слово и его формы, чтобы подсказка не выдавала ответ.
    static func mask(_ text: String, word: String) -> String {
        let parts = word.lowercased().split(separator: " ").map(String.init)
        guard let first = parts.first else { return text }
        if parts.count == 1 { return maskWord(text, first) }
        var out = text
        for p in parts where p.count > 2 || parts.count == 2 { out = maskWord(out, p) }
        return out
    }

    private static func maskWord(_ text: String, _ w: String) -> String {
        if let irregular = irregular[w] {
            return ([w] + irregular).reduce(text) { maskStem($0, $1, exact: true) }
        }
        var stem = w
        if w.count > 3, let l = w.last, "ey".contains(l) { stem.removeLast() }
        return maskStem(text, stem, exact: false)
    }

    private static func maskStem(_ text: String, _ stem: String, exact: Bool) -> String {
        let esc = NSRegularExpression.escapedPattern(for: stem)
        let tail = exact ? "(?:s|es|ing)?" : "[a-z]{0,5}"
        guard let re = try? NSRegularExpression(pattern: "\\b\(esc)\(tail)\\b", options: .caseInsensitive) else { return text }
        return re.stringByReplacingMatches(in: text, range: NSRange(text.startIndex..., in: text), withTemplate: "____")
    }

    private static let irregular: [String: [String]] = [
        "arise": ["arose", "arisen"], "bend": ["bent"], "bind": ["bound"], "bleed": ["bled"], "break": ["broke", "broken"],
        "bring": ["brought"], "catch": ["caught"], "cling": ["clung"], "come": ["came"], "draw": ["drew", "drawn"],
        "fall": ["fell", "fallen"], "find": ["found"], "flee": ["fled"], "forbid": ["forbade", "forbidden"],
        "forgive": ["forgave", "forgiven"], "get": ["got", "getting"], "give": ["gave", "given"], "go": ["went", "gone", "goes"],
        "grow": ["grew", "grown"], "have": ["has", "had", "having"], "hold": ["held"], "keep": ["kept"], "let": ["letting"],
        "mislead": ["misled"], "overcome": ["overcame"], "overwhelm": [], "pay": ["paid"], "put": ["putting"],
        "rebuild": ["rebuilt"], "run": ["ran", "running"], "seek": ["sought"], "set": ["setting"], "show": ["shown", "showed"],
        "shrink": ["shrank", "shrunk"], "spend": ["spent"], "stand": ["stood"], "stick": ["stuck"], "strive": ["strove", "striven"],
        "sweep": ["swept"], "take": ["took", "taken", "taking"], "tell": ["told"], "throw": ["threw", "thrown"],
        "undertake": ["undertook", "undertaken"], "wear": ["wore", "worn", "wearing"], "withdraw": ["withdrew", "withdrawn"],
        "withstand": ["withstood"], "write": ["wrote", "written", "writing"], "make": ["made", "making"], "do": ["did", "done", "does", "doing"],
        "be": ["am", "is", "are", "was", "were"], "lie": ["lying"], "leap": ["leapt", "leaped"], "meet": ["met"]
    ]

    static func normalize(_ s: String) -> String {
        s.lowercased().replacingOccurrences(of: "’", with: "'")
            .filter { $0.isLetter || $0 == "'" || $0 == " " || $0 == "-" }
            .split(separator: " ").joined(separator: " ")
    }

    /// Британское и американское написание считаем одинаково верными.
    static func sameAnswer(_ a: String, _ b: String) -> Bool {
        func canon(_ s: String) -> String {
            normalize(s).replacingOccurrences(of: "our", with: "or").replacingOccurrences(of: "ise", with: "ize")
                .replacingOccurrences(of: "fulfill", with: "fulfil").replacingOccurrences(of: "sceptical", with: "skeptical")
        }
        return !canon(a).isEmpty && canon(a) == canon(b)
    }

    struct Token: Hashable { let text: String; let isWord: Bool }

    static func tokens(_ text: String) -> [Token] {
        var out: [Token] = []
        var cur = ""
        var curWord = false
        let chars = Array(text)
        for (i, ch) in chars.enumerated() {
            let inner = (ch == "'" || ch == "’") && i > 0 && i + 1 < chars.count && chars[i - 1].isLetter && chars[i + 1].isLetter
            let w = ch.isLetter || inner
            if w != curWord, !cur.isEmpty { out.append(Token(text: cur, isWord: curWord)); cur = "" }
            curWord = w
            cur.append(ch)
        }
        if !cur.isEmpty { out.append(Token(text: cur, isWord: curWord)) }
        return out
    }

    /// Предложение абзаца, в котором стоит нажатое слово.
    static func sentence(around token: Int, in paragraph: String) -> String {
        let tokens = tokens(paragraph)
        var out = ""
        for (i, t) in tokens.enumerated() {
            out += t.text
            let ends = !t.isWord && t.text.contains(where: { ".!?".contains($0) }) && t.text.contains(" ")
            let abbreviation = i > 0 && ["mr", "mrs", "dr", "st", "ms"].contains(tokens[i - 1].text.lowercased())
            if ends && !abbreviation {
                if i >= token { break }
                out = t.text.contains("“") ? "“" : String(t.text.reversed().prefix { !".!?".contains($0) && $0 != " " }.reversed())
            }
        }
        while let l = out.last, l == " " || l == "“" { out.removeLast() }
        return out.trimmingCharacters(in: .whitespaces)
    }

    /// Какие слова образца прозвучали в распознанной речи (по порядку, через наибольшую общую подпоследовательность).
    static func matched(target: String, heard: String) -> [Bool] {
        let a = normalize(target).split(separator: " ").map(String.init)
        let b = normalize(heard).split(separator: " ").map(String.init)
        guard !a.isEmpty else { return [] }
        var dp = Array(repeating: Array(repeating: 0, count: b.count + 1), count: a.count + 1)
        for i in stride(from: a.count - 1, through: 0, by: -1) {
            for j in stride(from: b.count - 1, through: 0, by: -1) {
                dp[i][j] = a[i] == b[j] ? dp[i + 1][j + 1] + 1 : max(dp[i + 1][j], dp[i][j + 1])
            }
        }
        var res = Array(repeating: false, count: a.count)
        var i = 0, j = 0
        while i < a.count, j < b.count {
            if a[i] == b[j] { res[i] = true; i += 1; j += 1 }
            else if dp[i + 1][j] >= dp[i][j + 1] { i += 1 } else { j += 1 }
        }
        return res
    }
}

/// Разбор заголовка и предложения из списка: «Text with ___» превращается в готовую фразу.
enum Gap {
    static func fill(_ sentence: String, with option: String) -> String {
        let parts = option.components(separatedBy: " / ")
        var out = ""
        var rest = Substring(sentence)
        var i = 0
        while let r = rest.range(of: "___") {
            out += rest[..<r.lowerBound]
            let piece = parts[min(i, parts.count - 1)]
            out += piece == "—" ? "" : piece
            rest = rest[r.upperBound...]
            i += 1
        }
        out += rest
        let joined = out.split(separator: " ").joined(separator: " ")
        guard let f = joined.first else { return joined }
        return f.uppercased() + joined.dropFirst()
    }
}

// MARK: - Очередь одного занятия

struct Session {
    struct Later: Hashable { let id: String; let due: Date }
    private(set) var pending: [String]
    private(set) var later: [Later] = []
    private(set) var introduced: Set<String> = []
    private(set) var current: String?
    private(set) var finished = 0

    /// Повторения идут первыми, новое слово появляется после каждых трёх.
    init(due: [String], fresh: [String]) {
        var out: [String] = []
        var f = fresh[...]
        for (i, id) in due.enumerated() {
            out.append(id)
            if i % 3 == 2, let n = f.popFirst() { out.append(n) }
        }
        pending = out + f
    }

    var remaining: Int { pending.count + later.count + (current == nil ? 0 : 1) }

    mutating func next(at now: Date) {
        if let i = later.firstIndex(where: { $0.due <= now }) { current = later.remove(at: i).id }
        else if !pending.isEmpty { current = pending.removeFirst() }
        else if let i = later.indices.min(by: { later[$0].due < later[$1].due }) { current = later.remove(at: i).id }
        else { current = nil }
    }

    /// Новое слово показали с переводом: через минуту его нужно вспомнить.
    mutating func introduce(at now: Date) {
        guard let id = current else { return }
        introduced.insert(id)
        later.append(Later(id: id, due: now + 60))
        next(at: now)
    }

    mutating func answered(nextDue: Date, at now: Date) {
        guard let id = current else { return }
        if nextDue.timeIntervalSince(now) < 1200 { later.append(Later(id: id, due: nextDue)) } else { finished += 1 }
        next(at: now)
    }

    mutating func skip(at now: Date) { finished += 1; next(at: now) }
}

// MARK: - Сохранение

extension StudyState {
    /// Читает файл прошлых версий: недостающие поля берутся из значений по умолчанию.
    static func decode(_ data: Data) throws -> StudyState {
        let fresh = try JSONSerialization.jsonObject(with: JSONEncoder().encode(StudyState())) as? [String: Any] ?? [:]
        guard var loaded = try JSONSerialization.jsonObject(with: data) as? [String: Any], loaded["cards"] != nil else {
            throw CocoaError(.fileReadCorruptFile)
        }
        if let s = loaded["settings"] as? [String: Any], let base = fresh["settings"] as? [String: Any] {
            loaded["settings"] = base.merging(s) { _, new in new }
        }
        return try JSONDecoder().decode(StudyState.self, from: JSONSerialization.data(withJSONObject: fresh.merging(loaded) { _, new in new }))
    }
}
