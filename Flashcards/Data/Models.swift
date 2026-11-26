import Foundation

// A deck has a name and a card theme.
struct Deck: Identifiable, Codable, Hashable {
    var id: UUID
    var name: String
    var description: String
    var background: String      // no longer used (decks used to have a painting behind them)
    var cardStyle: String       // the card theme's id, see CardTheme
    var font: String
    var createdAt: Date

    enum CodingKeys: String, CodingKey {
        case id, name, description, background, font
        case cardStyle = "card_style"
        case createdAt = "created_at"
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
