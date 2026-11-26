import SwiftUI
import UniformTypeIdentifiers

enum Route: Hashable {
    case deck(UUID)
    case practice(UUID)
}

// The app once you're signed in: home, then a deck, then practice. A deck's card stack zooms
// open into its screen, and the deck's cards zoom into practice.
struct MainView: View {
    @State private var path: [Route] = []
    @Namespace private var zoom

    var body: some View {
        NavigationStack(path: $path) {
            HomeView(path: $path, zoom: zoom)
                #if DEBUG
                .modifier(DemoRoute(path: $path))
                #endif
                .navigationDestination(for: Route.self) { route in
                    switch route {
                    case .deck(let id):
                        DeckView(deckId: id, path: $path, zoom: zoom)
                    case .practice(let id):
                        PracticeView(deckId: id)
                    }
                }
        }
    }
}

// Where each deck's pocket sits on the home screen, so the deck screen can start its opening there.
// Not observed: it's read once when a deck opens.
@MainActor
enum DeckTransit {
    static var from: [UUID: CGRect] = [:]
}

struct HomeView: View {
    @Environment(Store.self) private var store
    @Environment(AccountModel.self) private var account
    @Environment(Toaster.self) private var toaster
    @Binding var path: [Route]
    var zoom: Namespace.ID

    @State private var creating = false
    @State private var importing = false
    @State private var pendingBackup: Backup?

    private let columns = [GridItem(.flexible(), spacing: 16), GridItem(.flexible(), spacing: 16)]

    var body: some View {
        ZStack(alignment: .bottom) {
            AppBackground()
            ScrollView {
                if store.decks.isEmpty {
                    if store.loaded {
                        EmptyNote(title: "No decks yet", text: "Tap Create to make your first deck.")
                    } else {
                        ProgressView().padding(.top, 64)
                    }
                } else {
                    LazyVGrid(columns: columns, spacing: 42) {
                        ForEach(store.sortedDecks) { deck in tile(deck) }
                    }
                    .padding(.horizontal, 17)
                    .padding(.top, 46)
                    .frame(maxWidth: 560)
                    .frame(maxWidth: .infinity)
                }
            }
            .contentMargins(.bottom, 110, for: .scrollContent)
            .refreshable { await store.refresh() }

            Dock {
                Button("Create") { creating = true }.buttonStyle(.pill(.dark))
            }
        }
        .toolbar {
            ToolbarItem(placement: .topBarTrailing) {
                MenuPill(label: "Account", icon: .person) {
                    Section("\(store.decks.count.counted("deck")), \(store.cards.count.counted("card")). Signed in as \(account.email ?? "you").") {
                        Button("Import a backup from the web app") { importing = true }
                    }
                    Button("Sign out", role: .destructive) { Task { await account.signOut() } }
                }
            }
        }
        .sheet(isPresented: $creating) {
            DeckEditor(deck: nil) { id in path.append(.deck(id)) }
        }
        .fileImporter(isPresented: $importing, allowedContentTypes: [.json]) { result in
            guard case .success(let url) = result else { return }
            let ok = url.startAccessingSecurityScopedResource()
            defer { if ok { url.stopAccessingSecurityScopedResource() } }
            guard let data = try? Data(contentsOf: url), let backup = Backup.read(data) else {
                toaster.show("That file isn’t a flashcards backup"); return
            }
            pendingBackup = backup
        }
        .confirmationDialog(importTitle, isPresented: Binding(get: { pendingBackup != nil }, set: { if !$0 { pendingBackup = nil } }), titleVisibility: .visible) {
            Button("Import") {
                guard let backup = pendingBackup else { return }
                Task { if await store.importBackup(backup) { toaster.show("Backup imported") } }
            }
            Button("Cancel", role: .cancel) {}
        } message: {
            Text("They’re added to the decks you already have.")
        }
    }

    private var importTitle: String {
        guard let b = pendingBackup else { return "" }
        return "Add \(b.decks.count.counted("deck")) and \(b.cards.count.counted("card")) from this backup?"
    }

    private func tile(_ deck: Deck) -> some View {
        let cards = store.cards(of: deck.id)
        return Button {
            // the deck screen plays its own opening, so it appears without the push slide
            var still = Transaction()
            still.disablesAnimations = true
            withTransaction(still) { path.append(.deck(deck.id)) }
        } label: {
            VStack(spacing: 8) {
                DeckPocket(deck: deck, cards: cards.count, known: cards.filter { $0.known == true }.count)
                    .onGeometryChange(for: CGRect.self) { $0.frame(in: .global) } action: { DeckTransit.from[deck.id] = $0 }
                Text(deck.name)
                    .font(.label)
                    .multilineTextAlignment(.center)
                    .lineLimit(2)
                    .frame(maxWidth: .infinity)
            }
            .contentShape(Rectangle())
        }
        .buttonStyle(PressStyle())
        .foregroundStyle(Palette.ink)
        .accessibilityLabel("\(deck.name), \(cards.count.counted("card"))")
    }
}

#if DEBUG
// For checking screens in the simulator: launch with FC_DEMO=deck, practice, flip, results, editor or
// card, and FC_SEED=1 to add the test decks.
private struct DemoRoute: ViewModifier {
    @Binding var path: [Route]
    @Environment(Store.self) private var store
    @State private var editor: Deck?
    @State private var cardOf: Deck?
    func body(content: Content) -> some View {
        content
        .sheet(item: $editor) { DeckEditor(deck: $0) }
        .sheet(item: $cardOf) { d in CardSheet(deckId: d.id, card: store.cards(of: d.id).first) }
        .task(id: store.loaded) {
            if store.loaded, UserDefaults.standard.string(forKey: "FC_SEED") == "1" { await SeedDecks.add(to: store) }
        }
        .task(id: store.decks.count) {
            guard let demo = UserDefaults.standard.string(forKey: "FC_DEMO"), path.isEmpty,
                  let deck = store.sortedDecks.first(where: { d in
                      UserDefaults.standard.string(forKey: "FC_DECK").map { $0 == d.name } ?? true
                  }).flatMap({ d in store.cards(of: d.id).isEmpty ? store.sortedDecks.first { !store.cards(of: $0.id).isEmpty && $0.name == d.name } ?? d : d })
            else { return }
            switch demo {
            case "deck": path = [.deck(deck.id)]
            case "practice", "flip", "results": path = [.deck(deck.id), .practice(deck.id)]
            case "editor": editor = deck
            case "card": cardOf = deck
            default: break
            }
        }
    }
}
#endif
