#if DEBUG
import Foundation

// Test decks, added when the app is launched with FC_SEED=1 (Debug builds only). A deck that
// already exists by name is left alone.
enum SeedDecks {
    static let decks: [(name: String, theme: String, cards: [(String, String)])] = [
        ("Cognitive Biases", "swirl", [
            ("narrative bias", "We're evolutionarily wired to make sense of the world through stories. This makes it easier for our brain to process and recall more information."),
            ("Confirmation Bias", "People tend to search for, interpret, prefer, and recall information in a way that reinforces their personal beliefs or hypotheses."),
            ("Anchoring Bias", "The initial information that users get affects subsequent judgments."),
            ("Expectations Bias", "Person's pre-existing beliefs, hopes, or assumptions unconsciously influence how they perceive, interpret, or respond to information and events around them."),
            ("Familiarity Bias", "Users have an innate desire for things they’re already familiar with. And the more we experience something, the more likely we are to like it."),
            ("Unit Bias", "People view a single \"unit\" of something as the appropriate or optimal amount to consume or complete, regardless of the unit's actual size, weight, or value."),
            ("Hindsight Bias", "The tendency to look at a past event and wrongly believe it was obvious or predictable all along, even though there was no way to foresee it at the time."),
            ("Default Bias", "Unless the incentive to change is compelling, people are more likely to stick to the default situation presented to them."),
            ("Self-serving bias", "People take credits for positive events and blame others if negative"),
            ("Negativity Bias", "Users recall negative events more than positive ones")
        ]),
        ("UX Laws", "deco", [
            ("miller’s law", "The average person's can only keep 7±2 items in their working memory."),
            ("hick’s law", "The time and the effort it takes to make a decision increases with the number of options."),
            ("Fitts's Law", "the time to acquire a target is a function of the distance to and size of the target."),
            ("Law of Proximity", "Elements close to each other are usually considered related"),
            ("Tesler's Law", "For any system there is a certain amount of complexity which cannot be reduced. If you simplify too much, you'll transfer some complexity to the users"),
            ("Law of Prägnanz", "People will perceive and interpret ambiguous or complex images as the simplest form possible, because it is the interpretation that requires the least cognitive effort of us."),
            ("the law of the hammer", "If all you have is a hammer, everything looks like a nail. When we acquire a new skill, we tend to see opportunities to use it everywhere."),
            ("Weber's Law", "Users adapt better to small incremental changes"),
            ("Parkinson’s Law", "Work expands so as to fill the time available for its completion.")
        ]),
    ]

    @MainActor
    static func add(to store: Store) async {
        // once per install: the deck list can be reloaded from the server before new decks are saved
        let key = "seededTestDecks"
        guard !UserDefaults.standard.bool(forKey: key) else { return }
        UserDefaults.standard.set(true, forKey: key)
        var made: [(UUID, [(String, String)])] = []
        for d in decks where !store.decks.contains(where: { $0.name == d.name }) {
            made.append((store.createDeck(Store.DeckDraft(name: d.name, cardStyle: d.theme)), d.cards))
        }
        guard !made.isEmpty else { return }
        // the decks are saved in the background; give them a moment before their cards follow
        try? await Task.sleep(for: .seconds(2))
        for (id, cards) in made { store.addCards(to: id, cards.map { (front: $0.0, back: $0.1) }) }
    }
}
#endif
