import Foundation
import Observation
import Supabase

// Everything about reading and saving decks and cards. Supabase is the source of truth; the app
// keeps a copy on the device so it opens instantly and still shows your cards without a connection.
// Changes show at once and are saved in the background; if saving fails, they're undone and a
// toast says so.
@Observable @MainActor
final class Store {
    let userId: UUID
    private let toaster: Toaster

    private(set) var decks: [Deck] = []
    private(set) var cards: [Card] = []
    private(set) var loaded = false

    init(userId: UUID, toaster: Toaster) {
        self.userId = userId
        self.toaster = toaster
        readCache()
        Task { await refresh() }
    }

    // MARK: queries

    var sortedDecks: [Deck] { decks.sorted { $0.createdAt < $1.createdAt } }
    func deck(_ id: UUID) -> Deck? { decks.first { $0.id == id } }
    func card(_ id: UUID) -> Card? { cards.first { $0.id == id } }
    func cards(of deckId: UUID) -> [Card] {
        cards.filter { $0.deckId == deckId }.sorted { $0.createdAt < $1.createdAt }
    }

    // MARK: loading

    func refresh() async {
        do {
            let d: [Deck] = try await supabase.from("decks").select().order("created_at").execute().value
            let c: [Card] = try await supabase.from("cards").select().order("created_at").execute().value
            decks = d
            cards = c
            loaded = true
            writeCache()
        } catch {
            loaded = true
            if decks.isEmpty && cards.isEmpty { toaster.show("Couldn’t load your cards. Check your connection.") }
        }
    }

    // MARK: decks

    struct DeckDraft {
        var name: String
        var background = ""
        var cardStyle = CardTheme.leaves.id
    }

    /// Creates the deck and returns its id (shown at once; saved in the background).
    @discardableResult
    func createDeck(_ draft: DeckDraft) -> UUID {
        let deck = Deck(id: UUID(), name: draft.name, description: "", background: draft.background,
                        cardStyle: draft.cardStyle, createdAt: Date())
        decks.append(deck)
        writeCache()
        Task {
            do { try await supabase.from("decks").insert(deck).execute() }
            catch { decks.removeAll { $0.id == deck.id }; failed() }
        }
        return deck.id
    }

    func updateDeck(_ id: UUID, with draft: DeckDraft) {
        guard let old = deck(id) else { return }
        var deck = old
        deck.name = draft.name
        deck.background = draft.background
        deck.cardStyle = draft.cardStyle
        replace(deck)
        Task {
            do { try await supabase.from("decks").update(DeckPatch(deck)).eq("id", value: id.uuidString).execute() }
            catch { replace(old); failed() }
        }
    }

    func deleteDeck(_ id: UUID) {
        guard let old = deck(id) else { return }
        let oldCards = cards(of: id)
        decks.removeAll { $0.id == id }
        cards.removeAll { $0.deckId == id }
        writeCache()
        Task {
            do { try await supabase.from("decks").delete().eq("id", value: id.uuidString).execute() } // its cards go with it
            catch {
                decks.append(old)
                cards.append(contentsOf: oldCards)
                failed()
            }
        }
    }

    // MARK: cards

    func addCards(to deckId: UUID, _ pairs: [(front: String, back: String)]) {
        let start = Date()
        let new = pairs.enumerated().map { i, p in
            Card(id: UUID(), deckId: deckId, front: p.front, back: p.back, known: nil, createdAt: start.addingTimeInterval(Double(i) / 1000))
        }
        cards.append(contentsOf: new)
        writeCache()
        Task {
            do {
                for chunk in new.chunked(500) { try await supabase.from("cards").insert(chunk).execute() }
            } catch {
                let ids = Set(new.map(\.id))
                cards.removeAll { ids.contains($0.id) }
                failed()
            }
        }
    }

    func updateCard(_ id: UUID, front: String, back: String) {
        guard let old = card(id) else { return }
        var c = old; c.front = front; c.back = back
        replace(c)
        Task {
            do { try await supabase.from("cards").update(["front": front, "back": back]).eq("id", value: id.uuidString).execute() }
            catch { replace(old); failed() }
        }
    }

    func deleteCard(_ id: UUID) {
        guard let old = card(id) else { return }
        cards.removeAll { $0.id == id }
        writeCache()
        Task {
            do { try await supabase.from("cards").delete().eq("id", value: id.uuidString).execute() }
            catch { cards.append(old); failed() }
        }
    }

    /// A round of practice finished: count it, and give the deck a star if it was the whole deck
    /// with every card in Got it. The fifth star masters it for 30 days; when that runs out the
    /// stars start again from none.
    func recordPractice(_ deckId: UUID, perfect: Bool) {
        guard var d = deck(deckId) else { return }
        let now = Date.now
        if d.masteredAt != nil && d.mastery(at: now) == nil { d.stars = 0; d.masteredAt = nil }
        d.practiceCount += 1
        if perfect && d.stars < Deck.starsToMaster {
            d.stars += 1
            if d.stars == Deck.starsToMaster { d.masteredAt = now }
        }
        replace(d)
        let patch = PracticePatch(practice_count: d.practiceCount, stars: d.stars, mastered_at: d.masteredAt)
        Task { _ = try? await supabase.from("decks").update(patch).eq("id", value: deckId.uuidString).execute() }
    }

    /// Practice: remember whether you knew it, so the deck screen can count the cards you know.
    func setKnown(_ id: UUID, _ knew: Bool) {
        guard var c = card(id), c.known != knew else { return }
        c.known = knew
        replace(c)
        Task { _ = try? await supabase.from("cards").update(["known": knew]).eq("id", value: id.uuidString).execute() }
    }

    // MARK: backups from the web app

    /// Adds everything in a web-app backup to this account.
    func importBackup(_ backup: Backup) async -> Bool {
        do {
            let newDecks = backup.decks
            if !newDecks.isEmpty { try await supabase.from("decks").insert(newDecks).execute() }
            for chunk in backup.cards.chunked(500) { try await supabase.from("cards").insert(chunk).execute() }
            decks.append(contentsOf: newDecks)
            cards.append(contentsOf: backup.cards)
            writeCache()
            return true
        } catch {
            failed("Couldn’t import that backup. Check your connection and try again.")
            return false
        }
    }

    // MARK: helpers

    private func replace(_ deck: Deck) {
        if let i = decks.firstIndex(where: { $0.id == deck.id }) { decks[i] = deck; writeCache() }
    }
    private func replace(_ card: Card) {
        if let i = cards.firstIndex(where: { $0.id == card.id }) { cards[i] = card; writeCache() }
    }
    private func failed(_ message: String = "Couldn’t save. Check your connection.") {
        writeCache()
        toaster.show(message)
    }

    // the copy on the device, one file per account
    private struct Snapshot: Codable { var decks: [Deck]; var cards: [Card] }
    private var cacheURL: URL {
        let dir = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0]
        try? FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        return dir.appendingPathComponent("flashcards-\(userId.uuidString).json")
    }
    private func readCache() {
        guard let data = try? Data(contentsOf: cacheURL), let s = try? JSONDecoder().decode(Snapshot.self, from: data) else { return }
        decks = s.decks
        cards = s.cards
        loaded = true
    }
    private func writeCache() {
        let s = Snapshot(decks: decks, cards: cards)
        if let data = try? JSONEncoder().encode(s) { try? data.write(to: cacheURL, options: .atomic) }
    }
}

private struct PracticePatch: Encodable {
    let practice_count: Int
    let stars: Int
    let mastered_at: Date?

    // mastered_at is sent even when empty, so a run-out mastery is cleared
    enum CodingKeys: String, CodingKey { case practice_count, stars, mastered_at }
    func encode(to encoder: Encoder) throws {
        var c = encoder.container(keyedBy: CodingKeys.self)
        try c.encode(practice_count, forKey: .practice_count)
        try c.encode(stars, forKey: .stars)
        if let m = mastered_at { try c.encode(m, forKey: .mastered_at) } else { try c.encodeNil(forKey: .mastered_at) }
    }
}

// What changes when a deck is edited.
private struct DeckPatch: Encodable {
    let name: String
    let background: String
    let cardStyle: String
    init(_ d: Deck) { name = d.name; background = d.background; cardStyle = d.cardStyle }
    enum CodingKeys: String, CodingKey {
        case name, background
        case cardStyle = "card_style"
    }
}

extension Array {
    func chunked(_ size: Int) -> [[Element]] {
        stride(from: 0, to: count, by: size).map { Array(self[$0 ..< Swift.min($0 + size, count)]) }
    }
}
