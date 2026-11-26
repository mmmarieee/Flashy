import Foundation

// Reading a backup made by the web app (Back up on its home screen): its decks and cards. Old backups (folders → packs → cards) work too, as on the web.
struct Backup {
    var decks: [Deck]
    var cards: [Card]

    static func read(_ data: Data) -> Backup? {
        guard let root = try? JSONSerialization.jsonObject(with: data) as? [String: Any] else { return nil }
        var deckObjs = root["decks"] as? [[String: Any]]
        var cardObjs = root["cards"] as? [[String: Any]]
        // the first version: folders of packs; each pack becomes a deck, its folder's name kept as the description
        if deckObjs == nil, let packs = root["packs"] as? [[String: Any]] {
            deckObjs = packs.map { p -> [String: Any] in ["id": p["id"] ?? "", "name": p["name"] ?? "Deck", "created": p["created"] ?? 0, "background": "lilies"] }
            cardObjs = (root["cards"] as? [[String: Any]])?.map { o -> [String: Any] in var c = o; c["deckId"] = c["packId"]; return c }
        }
        guard let deckObjs, let cardObjs else { return nil }

        var ids: [String: UUID] = [:]        // the web app's ids → new ones
        var decks: [Deck] = []
        let now = Date()
        for (i, o) in deckObjs.enumerated() {
            let webId = string(o["id"]) ?? UUID().uuidString
            let id = UUID()
            ids[webId] = id
            let deck0 = Deck(id: id, name: string(o["name"]) ?? "Deck", description: string(o["description"]) ?? "",
                            background: "", cardStyle: "paper", font: "besley",
                            createdAt: date(o["created"]) ?? now.addingTimeInterval(Double(i)))
            var deck = deck0
            deck.cardStyle = CardTheme.leaves.id
            decks.append(deck)
        }

        var cards: [Card] = []
        for (i, o) in cardObjs.enumerated() {
            guard let webDeck = string(o["deckId"]), let deckId = ids[webDeck],
                  let front = string(o["front"]), let back = string(o["back"]) else { continue }
            cards.append(Card(id: UUID(), deckId: deckId, front: front, back: back, known: o["known"] as? Bool,
                              createdAt: date(o["created"]) ?? now.addingTimeInterval(Double(i) / 1000)))
        }
        return Backup(decks: decks, cards: cards)
    }

    private static func string(_ v: Any?) -> String? {
        if let s = v as? String { return s }
        if let n = v as? NSNumber { return n.stringValue }
        return nil
    }
    // the web app saves times as milliseconds since 1970
    private static func date(_ v: Any?) -> Date? {
        guard let n = v as? NSNumber, n.doubleValue > 0 else { return nil }
        return Date(timeIntervalSince1970: n.doubleValue / 1000)
    }
}
