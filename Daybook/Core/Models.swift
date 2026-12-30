import Foundation

// MARK: - Материалы (только чтение, лежат в Resources)

struct Word: Codable, Identifiable, Hashable {
    let id: String
    let w: String        // слово или выражение
    let p: String        // n, v, a, r, p (phrase)
    var ru: String
    let t: String        // тема
    let l: String        // уровень CEFR
    let le: Bool         // уровень оценён по частоте, а не взят из списка
    let i: String        // IPA
    let d: String        // определение
    let e: String        // пример
    let es: Int          // номер предложения в Tatoeba, 0 если пример свой
    let r: Int           // место в частотном списке

    var isPhrase: Bool { p == "p" }

    var partOfSpeech: String {
        switch p {
        case "n": return "сущ."
        case "v": return "глагол"
        case "a": return "прил."
        case "r": return "наречие"
        case "p": return "выражение"
        default: return ""
        }
    }
}

struct QuizQuestion: Codable, Hashable {
    let q: String
    let o: [String]      // первый вариант верный, экран перемешивает
}

struct Story: Codable, Identifiable, Hashable {
    let id: String
    let title: String
    let author: String
    let level: String
    let desc: String
    let kind: String     // fable, story
    let words: Int
    let cover: Double    // доля знакомых слов при словаре около 3500 слов, %
    let part: Int?
    let parts: Int?
    let audio: String?
    let credit: String
    let p: [String]
    let quiz: [QuizQuestion]

    var fullTitle: String {
        if let part, let parts { return "\(title) · \(part) из \(parts)" }
        return title
    }
    var minutes: Int { max(1, Int((Double(words) / 150).rounded())) }
}

struct Glossary: Codable {
    let entries: [String: [String]]   // лемма: [IPA, часть речи, определение]
    let forms: [String: String]       // форма: лемма
}

struct GrammarQuestion: Codable, Hashable {
    let q: String
    let o: [String]
    let why: String
}

struct GrammarTopic: Codable, Identifiable, Hashable {
    let id: String
    let title: String
    let level: String
    let intro: String
    let rules: [String]
    let examples: [String]
    let q: [GrammarQuestion]
}

struct SoundPair: Codable, Hashable {
    let a: String
    let b: String
    let ia: String
    let ib: String
}

struct SoundContrast: Codable, Identifiable, Hashable {
    let id: String
    let title: String
    let a: String
    let b: String
    let tip: String
    let pairs: [SoundPair]
}

struct SpeakingTopic: Codable, Identifiable, Hashable {
    let id: Int
    let topic: String
    let phrases: [String]
}

struct Placement: Codable {
    let bands: [[String]]    // по тысячам самых частых слов
    let fake: [String]       // выдуманные слова для проверки честности
}

struct Feed: Codable, Identifiable, Hashable {
    let id: Int
    let title: String
    let ru: String
    let level: String
    var url: URL { URL(string: "https://learningenglish.voanews.com/podcast/?zoneId=\(id)")! }
}

struct Source: Codable, Identifiable, Hashable {
    let id: String
    let what: String
    let license: String
    let url: String
}

// MARK: - Состояние ученика

enum CardState: String, Codable { case learning, review, relearning }

struct Card: Codable, Hashable {
    var state: CardState = .learning
    var step: Int? = 0
    var stability: Double?
    var difficulty: Double?
    var due: Date
    var last: Date?
    var reps: Int = 0
    var lapses: Int = 0
}

enum Rating: Int, Codable, CaseIterable {
    case again = 1, hard, good, easy
    var title: String {
        switch self {
        case .again: return "Снова"
        case .hard: return "Трудно"
        case .good: return "Хорошо"
        case .easy: return "Легко"
        }
    }
}

/// Четыре направления Пола Нейшна: занятия должны делить время между ними примерно поровну.
enum Strand: String, Codable, CaseIterable, Identifiable {
    case input, output, study, fluency
    var id: String { rawValue }
    var title: String {
        switch self {
        case .input: return "Чтение и слушание"
        case .output: return "Речь и письмо"
        case .study: return "Слова и грамматика"
        case .fluency: return "Произношение и беглость"
        }
    }
}

struct DayLog: Codable, Hashable {
    var seconds: [String: Double] = [:]   // по Strand.rawValue
    var newWords = 0
    var extra = 0             // дополнительные новые слова сверх нормы
    var reviews = 0
    var correct = 0
    var total: Double { seconds.values.reduce(0, +) }
}

struct WritingEntry: Codable, Identifiable, Hashable {
    var id = UUID()
    var date: Date
    var topic: String
    var text: String
    var wordCount: Int { text.split { $0.isWhitespace }.count }
}

struct VocabResult: Codable, Hashable {
    let date: Date
    let size: Int
    let falseAlarms: Double
}

struct Settings: Codable, Hashable {
    var minutesPerDay = 30
    var newPerDay = 12
    var britishVoice = false
    var typeAnswers = false
    var speechRate = 0.46
    var reminderOn = false
    var reminderHour = 20
    var reminderMinute = 0
}

struct StudyState: Codable {
    var version = 1
    var created = Date()
    var settings = Settings()
    var vocabSize = 3500
    var vocabHistory: [VocabResult] = []
    var cards: [String: Card] = [:]
    var known: Set<String> = []
    var queueFirst: [String] = []          // слова, которые человек добавил сам
    var gapChecked: Set<String> = []
    var custom: [Word] = []
    var days: [String: DayLog] = [:]
    var readUpTo: [String: Int] = [:]
    var finished: Set<String> = []
    var quizBest: [String: Int] = [:]
    var grammarBest: [String: Int] = [:]
    var grammarMistakes: [String] = []     // "тема#номер"
    var heard: Set<String> = []
    var writing: [WritingEntry] = []
}
