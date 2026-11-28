import SwiftUI
import UniformTypeIdentifiers

// A deck's screen: its card stack, name and counts, its cards, and Add / Practice.
struct DeckView: View {
    let deckId: UUID
    @Binding var path: [Route]
    var zoom: Namespace.ID

    @Environment(Store.self) private var store
    @Environment(Toaster.self) private var toaster
    @Environment(\.dismiss) private var dismiss

    @State private var sheet: DeckSheet?
    @State private var editingDeck: Deck?
    @State private var uploading = false
    @State private var confirmDelete = false
    @State private var page = 0

    // Opening the deck: the pocket travels from where it was on the home screen to the middle of the
    // box, the cards fly out of it growing to full size, then the pocket drops and shrinks away.
    // `slots` are where the first page's cards sit, measured from the grid.
    @State private var slots: [UUID: CGRect] = [:]
    @State private var box: CGRect = .zero
    @State private var pocketArrived = false  // the pocket has reached the middle of the box
    @State private var staged = false         // the flying copies have taken over from the pocket's cards
    @State private var cardsOut = false       // the cards have left the pocket
    @State private var pocketGone = false     // the pocket has dropped away
    @State private var introDone = false      // the real grid has taken over
    @State private var headerIn = false

    // Starting practice: the page's cards gather into one pile in the box, then the pile rises to
    // where practice's Upcoming pile sits and becomes its small card with the deck's painting.
    @State private var gather: [Card] = []    // the cards gathering; empty when not
    @State private var gathered = false       // in one pile
    @State private var risen = false          // up at the Upcoming pile
    @State private var waiting: [UUID] = []   // back from practice: cards not shown again yet
    // Meanwhile the grey box the cards sit in grows to fill the screen, covering everything that isn't
    // in practice, and becomes practice's background. Coming back, it shrinks to the box again.
    @State private var covered = false        // the growing box is drawn over the screen
    @State private var expanded = false       // ...and fills it
    // where things are right now; written while scrolling and paging, so not @State (no redraws)
    @State private var live = LiveFrames()
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    private let columns = Array(repeating: GridItem(.flexible(), spacing: 16), count: 3)
    private static let perPage = 9

    var body: some View {
        if let deck = store.deck(deckId) {
            content(deck)
        } else {
            AppBackground().onAppear { dismiss() }
        }
    }

    private func content(_ deck: Deck) -> some View {
        let cards = store.cards(of: deck.id)
        let look = CardLook.of(deck)
        let firstPage = Array(cards.prefix(Self.perPage))
        return ZStack {
            AppBackground()
            ScrollView {
                VStack(spacing: 0) {
                  VStack(spacing: 0) {
                    DeckBadge(deck: deck, cards: cards.count)
                    Text(deck.name)
                        .font(.display)
                        .multilineTextAlignment(.center)
                        .padding(.top, 4)
                        .padding(.horizontal, 24)
                    // how many times it's been practised, and its stars
                    HStack(spacing: 6) {
                        WithTip(tip: "How many times you’ve practised this deck.",
                                label: deck.practiceCount.counted("practice")) {
                            InfoPill(text: "\(deck.practiceCount)", small: true, roomy: true) { Icon(name: .redo, size: $0) }
                        }
                        WithTip(tip: starsTip(deck), label: starsLabel(deck)) {
                            StarsPill(deck: deck)
                        }
                    }
                    .padding(.top, 8)
                    GlassEffectContainer(spacing: 12) {
                        HStack(spacing: 12) {
                            Button { sheet = .newCard } label: { Icon(name: .plus) }
                                .buttonStyle(.pill(.light, round: true))
                                .accessibilityLabel("Add a card")
                            Button { startPractice(deck, cards: cards) } label: {
                                HStack(spacing: 7) {
                                    Icon(name: .play)
                                        .offset(x: 1)   // a triangle's visual centre sits right of its box's
                                    Text("Practice")
                                }
                            }
                            .buttonStyle(.pill(.dark, leadingIcon: true))
                            .disabled(cards.isEmpty || !gather.isEmpty || !waiting.isEmpty)
                        }
                    }
                    // tighter than before the badges came, so the card box still fits on the screen
                    .padding(.top, 18)
                  }
                  .opacity(headerIn ? 1 : 0)
                  .offset(y: headerIn ? 0 : 8)

                    if cards.isEmpty {
                        EmptyNote(title: "No cards yet", text: "Tap + to make the first one.")
                    } else {
                        grid(cards, look: look)
                            .onGeometryChange(for: CGRect.self) { $0.frame(in: .global) } action: { f in
                                live.box = f
                                if !introDone { box = f }
                            }
                            .padding(.top, 22)
                    }
                }
                .frame(maxWidth: .infinity)
                .padding(.bottom, 40)
            }
            // the page stays put: it doesn't scroll (swiping between pages of cards still works)
            .scrollDisabled(true)
            if !introDone && !cards.isEmpty { opening(deck, cards: cards, firstPage: firstPage, look: look) }
            if covered { growingBox }
            if !gather.isEmpty { gathering(look, pileCount: cards.count) }
        }
        .onAppear {
            if cards.isEmpty || reduceMotion { introDone = true; headerIn = true }
            // back from practice without the box animation: everything straight back in place
            if !covered {
                gather = []; gathered = false; risen = false; waiting = []
                if introDone { headerIn = true }
            }
        }
        .onChange(of: path.last) { _, top in
            if top == .deck(deckId) && covered { closePractice() }
        }
        .onChange(of: slots.count >= firstPage.count && box != .zero) { _, ready in if ready { open(firstPage.count) } }
        .navigationBarBackButtonHidden(true)
        .toolbar {
            // the box covers the bar's buttons too: they fade as it grows and come back as it shrinks.
            // They stay in the bar, only see-through: taking them out would hide the bar and move the
            // whole page up under the growing box.
            ToolbarItem(placement: .topBarLeading) {
                Button { dismiss() } label: {
                    Label { Text("Back") } icon: { Icon(name: .arrowBack) }.labelStyle(.iconOnly)
                }
                .opacity(expanded ? 0 : 1)
                .disabled(covered)
            }
            .sharedBackgroundVisibility(expanded ? .hidden : .visible)
            ToolbarItem(placement: .topBarTrailing) {
                menu(deck)
                    .opacity(expanded ? 0 : 1)
                    .disabled(covered)
            }
            .sharedBackgroundVisibility(expanded ? .hidden : .visible)
        }
        .sheet(item: $sheet) { s in
            switch s {
            case .newCard: CardSheet(deckId: deck.id, card: nil)
            case .card(let id): CardSheet(deckId: deck.id, card: store.card(id))
            case .paste: PasteSheet(deckId: deck.id)
            case .table(let found): TableSheet(deckId: deck.id, found: found)
            }
        }
        .sheet(item: $editingDeck) { DeckEditor(deck: $0) }
        .fileImporter(isPresented: $uploading, allowedContentTypes: TableSheet.types) { result in readTable(result) }
        .confirmationDialog("Delete “\(deck.name)”?", isPresented: $confirmDelete, titleVisibility: .visible) {
            Button("Delete", role: .destructive) {
                store.deleteDeck(deck.id)
                dismiss()
                toaster.show("Deck deleted")
            }
        } message: {
            Text(cards.isEmpty ? "This can’t be undone." : "Its \(cards.count.counted("card")) will be deleted too. This can’t be undone.")
        }
    }

    // The pocket, and copies of the first page's cards flying out of it. The copies sit above
    // everything (the real grid is clipped by its box) and hand over to the real cards exactly where
    // those are. Everything is measured on screen; this layer may start lower (under the bars).
    private func opening(_ deck: Deck, cards: [Card], firstPage: [Card], look: CardLook) -> some View {
        GeometryReader { geo in
            let o = geo.frame(in: .global).origin
            let middle = CGPoint(x: box.midX - o.x, y: box.midY - o.y)
            let home = DeckTransit.from[deck.id].map { CGPoint(x: $0.midX - o.x, y: $0.midY - o.y) } ?? middle
            let pocketAt = pocketArrived ? middle : home
            // the pocket's front card: 8.5pt below the pocket's middle, 64pt wide
            let from = CGPoint(x: middle.x, y: middle.y + 8.5)
            ZStack {
                DeckPocket(deck: deck, cards: cards.count, showCards: !staged)
                    .scaleEffect(pocketGone ? 0.35 : 1)
                    .offset(y: pocketGone ? 50 : 0)
                    .opacity(pocketGone ? 0 : 1)
                    .position(pocketAt)
                    // above the flying cards: they come up out of the pocket, behind its glass front
                    .zIndex(100)
                ForEach(Array(firstPage.enumerated()), id: \.element.id) { i, card in
                    if let slot = slots[card.id] {
                        let to = CGPoint(x: slot.midX - o.x, y: slot.midY - o.y)
                        ArtCard(text: card.front, look: look)
                            .frame(width: slot.width, height: slot.height)
                            // start as small as the pocket's front card and grow into place
                            .scaleEffect(cardsOut ? 1 : 64 / slot.width)
                            .rotationEffect(.degrees(cardsOut ? 0 : Double(i % 3 - 1) * 4))
                            .position(cardsOut ? to : from)
                            // one after another, 35ms apart, landing with a touch of settle
                            .animation(.spring(duration: 0.45, bounce: 0.12).delay(Double(i) * 0.035), value: cardsOut)
                            .opacity(staged ? 1 : 0)
                            .zIndex(Double(firstPage.count - i))
                    }
                }
            }
        }
        .allowsHitTesting(false)
        .accessibilityHidden(true)
    }

    private func open(_ count: Int) {
        guard !introDone, !cardsOut else { return }
        let last = 0.45 + Double(max(0, count - 1)) * 0.035   // when the last card lands
        // the pocket travels from home to the middle of the box (no trip if it opened from elsewhere)
        let travel = DeckTransit.from[deckId] == nil ? 0.15 : 0.4
        DispatchQueue.main.async {
            withAnimation(.spring(duration: 0.4, bounce: 0.1)) { pocketArrived = true }
            withAnimation(.easeOut(duration: 0.3).delay(0.15)) { headerIn = true }
        }
        // then the copies take the pocket's cards' place in one frame, and fly
        DispatchQueue.main.asyncAfter(deadline: .now() + travel) {
            var still = Transaction()
            still.disablesAnimations = true
            withTransaction(still) { staged = true }
        }
        DispatchQueue.main.asyncAfter(deadline: .now() + travel + 0.02) {
            cardsOut = true
            // the pocket drops and shrinks away as soon as the first cards are out, so it's gone
            // before the cards land around it
            withAnimation(.easeIn(duration: 0.22).delay(0.12)) { pocketGone = true }
            DispatchQueue.main.asyncAfter(deadline: .now() + last + 0.05) {
                var still = Transaction()
                still.disablesAnimations = true
                withTransaction(still) { introDone = true }
            }
        }
    }

    // The page's cards gather into one pile in the middle of the box, then the pile rises to the
    // Upcoming pile's place in practice and turns into that small white card; then practice opens.
    private func startPractice(_ deck: Deck, cards: [Card]) {
        let first = page * Self.perPage
        let onPage = Array(cards[min(first, cards.count)..<min(first + Self.perPage, cards.count)])
            .filter { live.slots[$0.id] != nil }
        guard !reduceMotion, !onPage.isEmpty, live.box != .zero else { openPractice(deck); return }
        var still = Transaction()
        still.disablesAnimations = true
        // the solid box starts exactly over the grey box, so putting it there shows no change
        withTransaction(still) { gather = onPage; gathered = false; risen = false; covered = true; expanded = false }
        DispatchQueue.main.async {
            withAnimation(.spring(duration: 0.32, bounce: 0)) { gathered = true }
            withAnimation(.timingCurve(0.4, 0, 0.2, 1, duration: 0.38).delay(0.3)) { risen = true }
            withAnimation(.timingCurve(0.4, 0, 0.2, 1, duration: 0.5).delay(0.1)) { expanded = true }
            withAnimation(.easeOut(duration: 0.2)) { headerIn = false }
        }
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.7) { openPractice(deck) }
    }

    // Back from practice: the box shrinks back around the cards and the header fades back in; once
    // the box is back in place, the cards grow back in slightly one by one, no flying.
    private func closePractice() {
        var still = Transaction()
        still.disablesAnimations = true
        // the pile isn't drawn coming back: the page's cards stay hidden until it's their turn
        withTransaction(still) { waiting = gather.map(\.id); gather = []; gathered = false; risen = false }
        withAnimation(.timingCurve(0.4, 0, 0.2, 1, duration: 0.5)) { expanded = false }
        withAnimation(.easeOut(duration: 0.3).delay(0.25)) { headerIn = true }
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.5) {
            // the box is back where the grey box is: hand over
            withTransaction(still) { covered = false }
            let ids = waiting
            for (i, id) in ids.enumerated() {
                // each card grows in slightly (see the grid), overlapping the next
                DispatchQueue.main.asyncAfter(deadline: .now() + Double(i) * 0.06) {
                    waiting.removeAll { $0 == id }
                }
            }
        }
    }

    // The grey box as one solid colour, growing from where the box is to the whole screen.
    private var growingBox: some View {
        GeometryReader { geo in
            let o = geo.frame(in: .global).origin
            let r = expanded ? CGRect(origin: .zero, size: geo.size) : live.box.offsetBy(dx: -o.x, dy: -o.y)
            let shape = RoundedRectangle(cornerRadius: expanded ? 0 : Radius.xl, style: .continuous)
            shape
                .fill(Palette.table)
                .overlay(shape.strokeBorder(Color(red: 60 / 255, green: 60 / 255, blue: 67 / 255).opacity(expanded ? 0 : 0.05), lineWidth: 1))
                .frame(width: r.width, height: r.height)
                .position(x: r.midX, y: r.midY)
        }
        .ignoresSafeArea()
        .contentShape(Rectangle())   // nothing under it can be tapped while it's up
        .accessibilityHidden(true)
    }

    private func openPractice(_ deck: Deck) {
        // practice deals its first card off the Upcoming pile, so it appears without the push slide
        var still = Transaction()
        still.disablesAnimations = true
        withTransaction(still) { path.append(.practice(deck.id)) }
    }

    private func gathering(_ look: CardLook, pileCount: Int) -> some View {
        GeometryReader { geo in
            let o = geo.frame(in: .global).origin
            let middle = CGPoint(x: live.box.midX - o.x, y: live.box.midY - o.y)
            // practice's Upcoming pile: centred, 43pt below the top bar, 38 × 48
            let top = CGPoint(x: geo.size.width / 2, y: 43 + 24)
            ZStack {
                ForEach(Array(gather.enumerated()), id: \.element.id) { i, card in
                    if let slot = live.slots[card.id] {
                        let here = CGPoint(x: slot.midX - o.x, y: slot.midY - o.y)
                        let fan = Double(i % 3 - 1) * 3
                        // only the top card casts a shadow: nine stacked ones turn into a dark smudge
                        // risen, it's the Upcoming pile's card: the front shrunk down, with the
                        // count of cards to come in the panel (on the top card, the one that shows)
                        let k = (slot.width / 38 + slot.height / 48) / 2
                        let w: CGFloat = risen ? 1 : 0
                        ArtCard(text: card.front, look: look, radius: risen ? 10 * k : Radius.lg,
                                padding: PileCard.padding(4, k: k, w: w), inset: PileCard.inset(8, k: k, w: w),
                                panelRadius: PileCard.panelRadius(8, k: k, w: w),
                                counter: i == gather.count - 1 ? PileCard.counter(pileCount, k: k, w: w) : nil,
                                glow: i == gather.count - 1)
                            .frame(width: slot.width, height: slot.height)
                            .scaleEffect(x: risen ? 38 / slot.width : 1, y: risen ? 48 / slot.height : 1)
                            .rotationEffect(.degrees(risen ? 0 : (gathered ? fan : 0)))
                            .position(risen ? top : (gathered ? middle : here))
                            .zIndex(Double(i))
                    }
                }
            }
        }
        .allowsHitTesting(false)
        .accessibilityHidden(true)
    }

    private func starsTip(_ deck: Deck) -> String {
        if let left = deck.mastery() {
            let days = max(1, Int((left * Double(Deck.masteryDays)).rounded(.up)))
            return "Mastered! It lasts \(Deck.masteryDays) days: \(days.counted("day")) left. Then the stars start again."
        }
        return "Get every card right practising the whole deck to earn a star. \(Deck.starsToMaster) stars and you’ve mastered it for \(Deck.masteryDays) days."
    }

    private func starsLabel(_ deck: Deck) -> String {
        deck.mastery() != nil ? "Mastered" : "\(deck.shownStars()) of \(Deck.starsToMaster) stars"
    }

    private func menu(_ deck: Deck) -> some View {
        MenuPill(label: "Deck options") {
            Button("Edit deck") { editingDeck = deck }
            Button("Paste a list of cards") { sheet = .paste }
            Button("Upload a table") { uploading = true }
            Button("Delete deck", role: .destructive) { confirmDelete = true }
        }
    }

    // The cards, nine to a page in a grey rounded box, with page dots under them when there's more than one page.
    private func grid(_ cards: [Card], look: CardLook) -> some View {
        let pages = stride(from: 0, to: cards.count, by: Self.perPage).map { Array(cards[$0..<min($0 + Self.perPage, cards.count)]) }
        let rows = CGFloat(min(3, (cards.count + 2) / 3))
        // 3 columns of 96 × 119.67 cards in 368, 16 apart, 24 around
        let cardH: CGFloat = 119.67
        let height = 24 + rows * cardH + (rows - 1) * 16 + (pages.count > 1 ? 12 : 24)
        return VStack(spacing: 0) {
            TabView(selection: $page) {
                ForEach(pages.indices, id: \.self) { i in
                    LazyVGrid(columns: columns, spacing: 16) {
                        ForEach(pages[i]) { card in
                            Button { sheet = .card(card.id) } label: {
                                ArtCard(text: card.front, look: look).frame(height: cardH)
                            }
                            .buttonStyle(PressStyle())
                            .accessibilityLabel(card.front)
                            // back from practice, each card comes in a touch small and grows to size;
                            // it only needs a blink to become visible
                            .scaleEffect(waiting.contains(card.id) ? 0.94 : 1)
                            .animation(.spring(duration: 0.45, bounce: 0), value: waiting.contains(card.id))
                            .opacity(introDone && !gather.contains(where: { $0.id == card.id }) && !waiting.contains(card.id) ? 1 : 0)
                            .animation(.easeOut(duration: 0.08), value: waiting.contains(card.id))
                            .onGeometryChange(for: CGRect.self) { $0.frame(in: .global) } action: { f in
                                live.slots[card.id] = f
                                if i == 0 && !introDone { slots[card.id] = f }
                            }
                        }
                    }
                    .padding([.horizontal, .top], 24)
                    .frame(maxHeight: .infinity, alignment: .top)
                    .tag(i)
                }
            }
            .tabViewStyle(.page(indexDisplayMode: .never))
            .frame(height: height)
            if pages.count > 1 {
                PageDots(count: pages.count, current: min(page, pages.count - 1))
            }
        }
        .frame(width: 368)
        .background(Palette.tile, in: RoundedRectangle(cornerRadius: Radius.xl, style: .continuous))
        .overlay(RoundedRectangle(cornerRadius: Radius.xl, style: .continuous)
            .strokeBorder(Color(red: 60 / 255, green: 60 / 255, blue: 67 / 255).opacity(0.05), lineWidth: 1))
        .clipShape(RoundedRectangle(cornerRadius: Radius.xl, style: .continuous))
    }

    private func readTable(_ result: Result<URL, Error>) {
        guard case .success(let url) = result else { return }
        let ok = url.startAccessingSecurityScopedResource()
        defer { if ok { url.stopAccessingSecurityScopedResource() } }
        do {
            let found = try TableReader.read(url)
            guard !found.cards.isEmpty else {
                toaster.show("No cards found: put fronts in the left column, backs in the right"); return
            }
            sheet = .table(FoundTable(file: url.lastPathComponent, cards: found.cards.map { FoundTable.Pair(front: $0.front, back: $0.back) }, skipped: found.skipped))
        } catch {
            toaster.show(url.pathExtension.lowercased() == "numbers" ? "Export it from Numbers as Excel or CSV first" : "Couldn’t read that file. Try Excel (.xlsx) or CSV.")
        }
    }
}

enum DeckSheet: Identifiable {
    case newCard, card(UUID), paste, table(FoundTable)
    var id: String {
        switch self {
        case .newCard: "new"
        case .card(let id): "card-\(id)"
        case .paste: "paste"
        case .table(let t): "table-\(t.id)"
        }
    }
}

struct FoundTable: Identifiable {
    struct Pair: Hashable { var front: String; var back: String }
    let id = UUID()
    var file: String
    var cards: [Pair]
    var skipped: Int
}

// Frames that change while scrolling and paging, kept out of SwiftUI's state so updating them
// doesn't redraw the screen.
final class LiveFrames {
    var box: CGRect = .zero
    var slots: [UUID: CGRect] = [:]
}
