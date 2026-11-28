import Foundation

// A deck has a name and a card theme.
struct Deck: Identifiable, Codable, Hashable {
    var id: UUID
    var name: String
    var description: String
    var background: String      // no longer used (decks used to have a painting behind them)
    var cardStyle: String       // the card theme's id, see CardTheme
    var createdAt: Date
    var practiceCount = 0       // rounds of practice finished
    var stars = 0               // whole-deck rounds with every card in Got it, up to 5
    var masteredAt: Date?       // when the fifth star came: mastered for 30 days from then

    enum CodingKeys: String, CodingKey {
        case id, name, description, background, stars
        case cardStyle = "card_style"
        case createdAt = "created_at"
        case practiceCount = "practice_count"
        case masteredAt = "mastered_at"
    }

    static let starsToMaster = 5
    static let masteryDays = 30

    /// how much of the 30 days of mastery is left, 1 to 0; nil when it isn't mastered
    func mastery(at now: Date = .now) -> Double? {
        guard let m = masteredAt else { return nil }
        let left = 1 - now.timeIntervalSince(m) / (Double(Self.masteryDays) * 86_400)
        return left > 0 ? left : nil
    }

    /// the stars that count: none once a mastery has run out
    func shownStars(at now: Date = .now) -> Int {
        if masteredAt != nil && mastery(at: now) == nil { return 0 }
        return min(stars, Self.starsToMaster)
    }
}

extension Deck {
    // decks saved before practices and stars were counted (and web-app backups) have neither: 0
    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        id = try c.decode(UUID.self, forKey: .id)
        name = try c.decode(String.self, forKey: .name)
        description = try c.decode(String.self, forKey: .description)
        background = try c.decode(String.self, forKey: .background)
        cardStyle = try c.decode(String.self, forKey: .cardStyle)
        createdAt = try c.decode(Date.self, forKey: .createdAt)
        practiceCount = try c.decodeIfPresent(Int.self, forKey: .practiceCount) ?? 0
        stars = try c.decodeIfPresent(Int.self, forKey: .stars) ?? 0
        masteredAt = try c.decodeIfPresent(Date.self, forKey: .masteredAt)
    }
}

struct Card: Identifiable, Codable, Hashable {
    var id: UUID
    var deckId: UUID
    var front: String
    var back: String
    var known: Bool?            // knew it the last time it came up
    var createdAt: Date

    enum CodingKeys: String, CodingKey {
        case id, front, back, known
        case deckId = "deck_id"
        case createdAt = "created_at"
    }
}

extension Int {
    func counted(_ word: String) -> String { "\(self) \(self == 1 ? word : word + "s")" }
}
