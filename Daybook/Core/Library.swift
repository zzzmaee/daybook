import Foundation

struct Gloss: Identifiable, Hashable {
    let id = UUID()
    let shown: String        // как слово стоит в тексте
    let lemma: String
    let word: Word?          // есть в учебной колоде
    let ipa: String
    let definition: String
    let sentence: String
}

/// Все материалы приложения. Файлы лежат в папке Resources и читаются один раз.
final class Library {
    static let shared = Library()

    let words: [Word]
    let stories: [Story]
    let glossary: Glossary
    let grammar: [GrammarTopic]
    let sounds: [SoundContrast]
    let speaking: [SpeakingTopic]
    let placement: Placement
    let feeds: [Feed]
    let sources: [Source]
    let topics: [String]
    private let byText: [String: Word]

    private init() {
        words = Self.load("words")
        stories = Self.load("stories")
        glossary = Self.load("glossary")
        grammar = Self.load("grammar")
        sounds = Self.load("pairs")
        speaking = Self.load("speaking")
        placement = Self.load("placement")
        feeds = Self.load("feeds")
        sources = Self.load("sources")
        var seen = Set<String>()
        topics = words.map(\.t).filter { seen.insert($0).inserted }
        byText = Dictionary(words.filter { !$0.isPhrase }.map { ($0.w, $0) }, uniquingKeysWith: { a, _ in a })
    }

    private static func load<T: Decodable>(_ name: String) -> T {
        guard let url = Bundle.main.url(forResource: name, withExtension: "json") else {
            fatalError("Нет файла \(name).json. Проверьте, что папка Resources добавлена в цель сборки.")
        }
        do { return try JSONDecoder().decode(T.self, from: Data(contentsOf: url)) }
        catch { fatalError("Файл \(name).json не читается: \(error)") }
    }

    func lemma(_ token: String) -> String {
        let t = token.lowercased().replacingOccurrences(of: "’", with: "'")
        let base = t.hasSuffix("'s") ? String(t.dropLast(2)) : t
        return glossary.forms[base] ?? base
    }

    func deckWord(_ token: String) -> Word? {
        let t = token.lowercased()
        return byText[t] ?? byText[lemma(token)]
    }

    func gloss(_ token: String, sentence: String) -> Gloss {
        let l = lemma(token)
        let w = deckWord(token)
        let g = glossary.entries[l]
        return Gloss(shown: token, lemma: w?.w ?? l, word: w, ipa: w?.i ?? g?.first ?? "",
                     definition: w?.d ?? g?.last ?? "", sentence: sentence)
    }

    /// Слова колоды, которые встречаются в рассказе, от частых к редким.
    func deckWords(in story: Story) -> [Word] {
        var seen = Set<String>()
        return story.p.flatMap { TextTools.tokens($0) }.filter(\.isWord)
            .compactMap { deckWord($0.text) }
            .filter { seen.insert($0.id).inserted }
            .sorted { $0.r < $1.r }
    }
}
