import Foundation
import UserNotifications

enum FeedLoader {
    private static func cache(_ id: Int) -> URL {
        FileManager.default.urls(for: .cachesDirectory, in: .userDomainMask)[0].appendingPathComponent("feed-\(id).json")
    }

    static func cached(_ feed: Feed) -> [Episode] {
        guard let d = try? Data(contentsOf: cache(feed.id)) else { return [] }
        return (try? JSONDecoder().decode([Episode].self, from: d)) ?? []
    }

    static func load(_ feed: Feed) async throws -> [Episode] {
        var r = URLRequest(url: feed.url)
        r.timeoutInterval = 25
        let (data, response) = try await URLSession.shared.data(for: r)
        guard (response as? HTTPURLResponse)?.statusCode == 200 else { throw URLError(.badServerResponse) }
        let list = FeedParser.parse(data)
        guard !list.isEmpty else { throw URLError(.cannotParseResponse) }
        if let d = try? JSONEncoder().encode(list) { try? d.write(to: cache(feed.id), options: .atomic) }
        return list
    }
}

extension Tatoeba {
    static func load(_ word: String) async throws -> [TatoebaSentence] {
        guard let url = url(for: word) else { throw URLError(.badURL) }
        let (data, response) = try await URLSession.shared.data(from: url)
        guard (response as? HTTPURLResponse)?.statusCode == 200 else { throw URLError(.badServerResponse) }
        return try decode(data)
    }
}

enum Reminders {
    /// Возвращает false, если уведомления запрещены.
    static func set(on: Bool, hour: Int, minute: Int) async -> Bool {
        let center = UNUserNotificationCenter.current()
        center.removePendingNotificationRequests(withIdentifiers: ["daily"])
        guard on else { return true }
        guard (try? await center.requestAuthorization(options: [.alert, .sound])) == true else { return false }
        let content = UNMutableNotificationContent()
        content.title = "Пора заниматься английским"
        content.body = "Если времени мало, хватит и пяти минут."
        content.sound = .default
        let trigger = UNCalendarNotificationTrigger(dateMatching: DateComponents(hour: hour, minute: minute), repeats: true)
        do { try await center.add(UNNotificationRequest(identifier: "daily", content: content, trigger: trigger)); return true }
        catch { return false }
    }
}

/// Готовые запросы для любого ИИ-чата: приложение их копирует, ключи и подписки не нужны.
enum AIPrompts {
    static func talk(_ topic: SpeakingTopic) -> String {
        """
        You are my English conversation partner. My level is B1-B2, my native language is Russian.
        Topic: \(topic.topic).
        Ask one question at a time and keep your turns short. I want to practise: \(topic.phrases.joined(separator: ", ")).
        When I make a mistake, do not correct it silently: point to it and let me fix it myself first. Watch my articles and tenses.
        After ten turns, list my three most frequent mistakes with corrected examples.
        """
    }

    static func check(_ text: String) -> String {
        """
        Check my English text. My level is B1-B2, my native language is Russian.
        1. Quote each sentence with a mistake and give a hint, but do not show the correct version yet.
        2. After I answer, show the corrected text and explain each change in one line in Russian.
        3. Suggest two more natural phrases I could have used.

        My text:
        \(text)
        """
    }
}
