import Foundation
#if canImport(FoundationXML)
import FoundationXML
#endif

struct Episode: Identifiable, Hashable, Codable {
    var id: String { audio }
    var title: String
    var summary: String
    var audio: String
    var page: String?
    var date: Date?
    var seconds: Int
}

/// Разбирает RSS подкастов VOA Learning English.
final class FeedParser: NSObject, XMLParserDelegate {
    private var items: [Episode] = []
    private var inItem = false
    private var text = ""
    private var cur = Episode(title: "", summary: "", audio: "", page: nil, date: nil, seconds: 0)

    static func parse(_ data: Data) -> [Episode] {
        let d = FeedParser()
        let p = XMLParser(data: data)
        p.delegate = d
        _ = p.parse()
        return d.items
    }

    func parser(_ parser: XMLParser, didStartElement name: String, namespaceURI: String?, qualifiedName: String?,
                attributes: [String: String] = [:]) {
        text = ""
        if name == "item" {
            inItem = true
            cur = Episode(title: "", summary: "", audio: "", page: nil, date: nil, seconds: 0)
        } else if name == "enclosure", inItem, let url = attributes["url"] {
            cur.audio = url.replacingOccurrences(of: "http://", with: "https://")
        }
    }

    func parser(_ parser: XMLParser, foundCharacters string: String) { text += string }

    func parser(_ parser: XMLParser, foundCDATA block: Data) { text += String(data: block, encoding: .utf8) ?? "" }

    func parser(_ parser: XMLParser, didEndElement name: String, namespaceURI: String?, qualifiedName: String?) {
        guard inItem else { return }
        let t = text.trimmingCharacters(in: .whitespacesAndNewlines)
        switch name {
        case "title": cur.title = Self.title(t)
        case "description": cur.summary = Self.plain(t)
        case "link": cur.page = t
        case "pubDate": cur.date = Self.date(t)
        case "itunes:duration": cur.seconds = Self.duration(t)
        case "item":
            inItem = false
            if !cur.audio.isEmpty { items.append(cur) }
        default: break
        }
    }

    /// Убирает из названия дату: она показана отдельно.
    static func title(_ s: String) -> String {
        s.replacingOccurrences(of: "\\s+[-–]\\s+[A-Z][a-z]+ \\d{1,2}, \\d{4}$", with: "", options: .regularExpression)
    }
    static func duration(_ s: String) -> Int {
        s.split(separator: ":").reduce(0) { $0 * 60 + (Int($1) ?? 0) }
    }
    static func date(_ s: String) -> Date? {
        let f = DateFormatter()
        f.locale = Locale(identifier: "en_US_POSIX")
        f.dateFormat = "EEE, dd MMM yyyy HH:mm:ss Z"
        return f.date(from: s)
    }
    static func plain(_ s: String) -> String {
        s.replacingOccurrences(of: "<[^>]+>", with: "", options: .regularExpression)
            .replacingOccurrences(of: "&nbsp;", with: " ").replacingOccurrences(of: "&amp;", with: "&")
            .trimmingCharacters(in: .whitespacesAndNewlines)
    }
}

struct TatoebaSentence: Identifiable, Hashable {
    let id: Int
    let text: String
    let russian: String
    let owner: String?
}

/// Примеры с русским переводом из открытой базы Tatoeba. Лицензия предложений: CC BY 2.0 или CC0.
enum Tatoeba {
    static func url(for word: String) -> URL? {
        var c = URLComponents(string: "https://api.tatoeba.org/v1/sentences")
        c?.queryItems = [
            .init(name: "lang", value: "eng"),
            .init(name: "q", value: word.contains(" ") ? "\"\(word)\"" : word),
            .init(name: "word_count", value: "4-14"),
            .init(name: "trans:lang", value: "rus"),
            .init(name: "trans:is_direct", value: "yes"),
            .init(name: "showtrans:lang", value: "rus"),
            .init(name: "sort", value: "relevance"),
            .init(name: "limit", value: "8")
        ]
        return c?.url
    }

    private struct Reply: Decodable { let data: [Item] }
    private struct Item: Decodable {
        let id: Int
        let text: String
        let owner: String?
        let translations: [Translation]?
    }
    private struct Translation: Decodable { let text: String; let lang: String? }

    static func decode(_ data: Data) throws -> [TatoebaSentence] {
        try JSONDecoder().decode(Reply.self, from: data).data.compactMap { s in
            guard let t = s.translations?.first(where: { $0.lang == "rus" }) else { return nil }
            return TatoebaSentence(id: s.id, text: s.text, russian: t.text, owner: s.owner)
        }
    }
}
