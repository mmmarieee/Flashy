import SwiftUI

// Practice, played like a real deck of cards on a table.
// Four piles: Upcoming (top), and Forgot, Partly and Got it along the bottom, and one card in your hand.
// Swipe the card right if you knew it, left if you forgot, down if you partly knew it: it glides onto that pile. The next card
// lifts off Upcoming as soon as you start moving the card in your hand and travels in step with it;
// let go early and both go back. Tap the card to turn it over.
struct PracticeView: View {
    let deckId: UUID

    @Environment(Store.self) private var store
    @Environment(\.dismiss) private var dismiss
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    @State private var round = Round(deckCards: [])
    @State private var flipped = false
    @State private var flipAngle: Double = 0
    @State private var turning: UUID?            // the card being turned over
    @State private var drag: CGSize = .zero      // how far your finger has pulled the card in hand
    @State private var dragMoved = false
    @State private var lifted = false            // the next card has left Upcoming
    @State private var nextP: CGFloat = 0        // how far the next card is from Upcoming (0) to the middle (1)
    @State private var handT = CardT.home        // the card in hand's glide in from Upcoming
    @State private var handW: CGFloat = 0        // how much the card in hand still looks like a pile card
    @State private var flyers: [Flyer] = []      // thrown cards on their way to a pile
    @State private var slot: CGRect = .zero
    @State private var upFrame: CGRect = .zero
    @State private var forgotFrame: CGRect = .zero
    @State private var knewFrame: CGRect = .zero
    @State private var partlyFrame: CGRect = .zero
    @State private var startedAt = Date()
    @State private var endedAt: Date?
    @State private var started = false
    @State private var flips = 0
    @State private var tosses = 0
    @FocusState private var focused: Bool

    private static let rot = 0.06        // degrees of swing per point of drag
    private static let flick: CGFloat = 500 // points per second that count as a flick

    var body: some View {
        let deck = store.deck(deckId)
        let look = CardLook.of(deck)
        GeometryReader { geo in
            ZStack {
                AppBackground().zIndex(0)

                // the card's place
                Color.clear
                    .frame(maxWidth: 298, maxHeight: 397)
                    .measure($slot)
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
                    .padding(.top, 154)
                    .padding(.bottom, 176)
                    .padding(.horizontal, 24)
                    .allowsHitTesting(false)

                if !finished { upcomingPile.zIndex(1) }

                if finished { result.zIndex(1.5) }

                ForEach(shownIds, id: \.self) { id in
                    cardLayer(id, look: look)
                }

                if !finished { piles.zIndex(3) }
            }
            .coordinateSpace(.named("table"))
        }
        .navigationBarBackButtonHidden(true)
        .navigationBarTitleDisplayMode(.inline)
        .toolbar { toolbar(deck) }
        .sensoryFeedback(.impact(weight: .light), trigger: flips)
        .sensoryFeedback(.impact(weight: .medium), trigger: tosses)
        .focusable()
        .focused($focused)
        .focusEffectDisabled()
        .onKeyPress(.space) { turn(); return .handled }
        .onKeyPress(.return) { turn(); return .handled }
        .onKeyPress(.leftArrow) { toss(.forgot); return .handled }
        .onKeyPress(.downArrow) { toss(.partly); return .handled }
        .onKeyPress(.rightArrow) { toss(.knew); return .handled }
        .onAppear {
            focused = true
            if !started { round = Round(deckCards: store.cards(of: deckId).map(\.id)) }
        }
        .onChange(of: ready) { _, ok in
            // a moment for the top bar to settle, so the Upcoming pile is measured where it ends up
            if ok && !started {
                DispatchQueue.main.asyncAfter(deadline: .now() + 0.1) {
                    guard !started else { return }
                    started = true; startedAt = .now; deal()
                }
            }
            #if DEBUG
            let demo = UserDefaults.standard.string(forKey: "FC_DEMO")
            if demo == "flip" { DispatchQueue.main.asyncAfter(deadline: .now() + 1) { turn() } }
            if demo == "results" {
                for i in 0..<round.queue.count {
                    DispatchQueue.main.asyncAfter(deadline: .now() + 1 + Double(i) * 0.7) { toss([Answer.forgot, .knew, .knew, .partly][i % 4]) }
                }
            }
            #endif
        }
        .onChange(of: finished) { _, done in if done { endedAt = .now } }
        .onChange(of: round.queue.isEmpty) { _, empty in if empty { dismiss() } }
    }

    // MARK: where things are

    private var pos: Int {
        var i = round.pos
        while i < round.queue.count && store.card(round.queue[i]) == nil { i += 1 }
        return i
    }
    private var current: Card? { pos < round.queue.count ? store.card(round.queue[pos]) : nil }
    private var nextIndex: Int {
        var i = pos + 1
        while i < round.queue.count && store.card(round.queue[i]) == nil { i += 1 }
        return i
    }
    private var nextCard: Card? { current != nil && nextIndex < round.queue.count ? store.card(round.queue[nextIndex]) : nil }
    private var upcoming: Int { current == nil ? 0 : max(0, round.queue.count - pos - 1 - (lifted ? 1 : 0)) }
    private var finished: Bool { current == nil && flyers.isEmpty && started }
    private var ready: Bool { slot.width > 0 && upFrame.width > 0 }

    // cards on the table, each keeping its view as it moves from Upcoming to your hand to a pile
    private var shownIds: [UUID] {
        var ids = flyers.map(\.id)
        if let c = current { ids.append(c.id) }
        if let n = nextCard { ids.append(n.id) }
        return ids
    }

    private var upT: CardT { pileT(upFrame) }

    // Where a pile's card sits, from the middle of the card's place, and its size there.
    private func pileT(_ frame: CGRect) -> CardT {
        guard slot.width > 0 else { return .home }
        return CardT(x: frame.midX - slot.midX, y: frame.midY - slot.midY, r: 0,
                     sx: 38 / slot.width, sy: 48 / slot.height)
    }

    // The card in hand swings from a point 40% of its height below its middle, like a hand holding it low.
    private func swing(_ d: CGSize) -> CardT {
        let h = slot.height * 0.4
        let r = d.width * Self.rot, rad = r * .pi / 180
        return CardT(x: d.width + h * sin(rad), y: d.height + h * (1 - cos(rad)), r: r, sx: 1, sy: 1)
    }

    // MARK: drawing

    @ViewBuilder
    private func cardLayer(_ id: UUID, look: CardLook) -> some View {
        if let f = flyers.first(where: { $0.id == id }) {
            CardFace(card: f.card, back: f.back, w: f.w, t: f.t, look: look)
                .modifier(Place(t: f.t, slot: slot, flipAngle: 0))
                .allowsHitTesting(false)
                .zIndex(5)
        } else if let c = current, c.id == id {
            let t = handT.compose(swing(drag))
            CardFace(card: c, back: flipped, w: handW, t: t, look: look)
                .modifier(Place(t: t, slot: slot, flipAngle: flipAngle))
                .gesture(handGesture)
                .accessibilityElement(children: .combine)
                .accessibilityLabel(flipped ? "Answer: \(c.back)" : "Question: \(c.front)")
                .accessibilityHint(flipped ? "Swipe right if you knew it, down if you partly knew it, left if you forgot." : "Tap to turn over.")
                .accessibilityAddTraits(.isButton)
                .accessibilityAction { turn() }
                .accessibilityAction(named: "Got it") { toss(.knew) }
                .accessibilityAction(named: "Partly") { toss(.partly) }
                .accessibilityAction(named: "Forgot") { toss(.forgot) }
                .opacity(started ? 1 : 0)   // hidden until it's dealt off the Upcoming pile
                .zIndex(4)
        } else if let n = nextCard, n.id == id {
            let t = CardT.mix(upT, .home, nextP)
            CardFace(card: n, back: false, w: 1 - smooth(nextP), t: t, look: look)
                .modifier(Place(t: t, slot: slot, flipAngle: 0))
                .opacity(lifted ? 1 : 0)
                .allowsHitTesting(false)
                .accessibilityHidden(true)
                .zIndex(2)
        }
    }

    @ToolbarContentBuilder
    private func toolbar(_ deck: Deck?) -> some ToolbarContent {
        if finished {
            ToolbarItem(placement: .principal) {
                Text(deck?.name ?? "").font(.heading)
            }
        } else {
            ToolbarItem(placement: .topBarLeading) {
                Button { dismiss() } label: {
                    Label { Text("End practice") } icon: { Icon(name: .close) }.labelStyle(.iconOnly)
                }
            }
            ToolbarItem(placement: .principal) {
                Text(deck?.name ?? "").font(.heading)
            }
            ToolbarItem(placement: .topBarTrailing) {
                TimelineView(.periodic(from: startedAt, by: 1)) { ctx in
                    TimerPill(seconds: elapsed(at: ctx.date))
                }
            }
            .sharedBackgroundVisibility(.hidden)
        }
    }

    private func elapsed(at now: Date) -> Int {
        started ? max(0, Int((endedAt ?? now).timeIntervalSince(startedAt))) : 0
    }

    private var upcomingPile: some View {
        // before the round is set up, the whole deck but the first card
        Pile(count: started ? upcoming : max(0, store.cards(of: deckId).count - 1))
            .measure($upFrame)
            .padding(.top, 43)
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
            .accessibilityElement()
            .accessibilityLabel("\(upcoming) cards to come")
    }

    private var piles: some View {
        HStack(alignment: .top) {
            pileButton("Forgot", count: round.forgot.count, frame: $forgotFrame) { toss(.forgot) }
            Spacer()
            pileButton("Partly", count: round.partly.count, frame: $partlyFrame) { toss(.partly) }
            Spacer()
            pileButton("Got it", count: round.knew.count, frame: $knewFrame) { toss(.knew) }
        }
        .padding(.horizontal, 55)
        .padding(.bottom, 20)
        .frame(maxHeight: .infinity, alignment: .bottom)
    }

    private func pileButton(_ label: String, count: Int, frame: Binding<CGRect>, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            VStack(spacing: 8) {
                Pile(count: count).measure(frame)
                Text(label).font(.footnote).foregroundStyle(Palette.ink70).fixedSize()
            }
            .frame(width: 42)
        }
        .buttonStyle(PressStyle())
        .disabled(current == nil)
        .accessibilityLabel(label)
    }

    private var result: some View {
        let n = round.knew.count + round.partly.count + round.forgot.count
        let misses = round.forgot + round.partly
        return VStack(spacing: 0) {
            ResultStar()
            VStack(spacing: 24) {
                StretchText(text: verdict(knew: round.knew.count, total: n)).font(.title1)
                TimerPill(seconds: elapsed(at: .now))
                HStack(spacing: 14) {
                    PileColumn(label: "Forgot", count: round.forgot.count)
                    PileColumn(label: "Partly", count: round.partly.count)
                    PileColumn(label: "Got it", count: round.knew.count)
                }
                .accessibilityElement(children: .ignore)
                .accessibilityLabel("Forgot \(round.forgot.count), partly \(round.partly.count), got it \(round.knew.count)")
            }
            .padding(.top, 30)
            Spacer(minLength: 24)
            VStack(spacing: 16) {
                Button { restart(misses.isEmpty ? nil : misses) } label: {
                    HStack(spacing: 7) {
                        Icon(name: .redo)
                        Text("Redo")
                    }
                }
                .buttonStyle(.pill(.dark, grow: true, leadingIcon: true))
                .accessibilityLabel(misses.isEmpty ? "Run it all back" : "Redo the misses")
                Button("Close") { dismiss() }.buttonStyle(.pill(.light, grow: true))
            }
            .frame(maxWidth: 307)
            .padding(.bottom, 24)
        }
        .padding(.top, 142)
        .padding(.horizontal, 32)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .id(round.id)
        .transition(.opacity.combined(with: .scale(scale: 0.96)))
    }

    // MARK: moving cards

    private var handGesture: some Gesture {
        DragGesture(minimumDistance: 0, coordinateSpace: .named("table"))
            .onChanged { value in
                let d = value.translation
                let moved = hypot(d.width, d.height)
                if !dragMoved && moved < 6 { return }
                if !dragMoved { dragMoved = true; lifted = nextCard != nil }
                drag = d
                // the next card comes off Upcoming exactly as far as the card in hand has moved
                let L = max(1, hypot(upT.x, upT.y))
                nextP = min(1, moved / L)
            }
            .onEnded { value in
                defer { dragMoved = false }
                guard dragMoved else { turn(); return }   // a tap turns the card over
                let dx = value.translation.width, dy = value.translation.height
                let vx = value.velocity.width, vy = value.velocity.height
                if dy > abs(dx) {
                    // down, towards the middle pile: partly
                    let far = dy > min(140, slot.height * 0.25)
                    let flick = vy > Self.flick && dy > 30
                    if far || flick { toss(.partly) } else { settleBack() }
                    return
                }
                let far = abs(dx) > min(120, slot.width * 0.25)
                let flick = abs(vx) > Self.flick && abs(dx) > 30 && (vx > 0) == (dx > 0)
                if far || flick { toss(dx > 0 ? .knew : .forgot) } else { settleBack() }
            }
    }

    // Put the card in hand back, and the next card back on Upcoming, in step.
    private func settleBack() {
        withAnimation(.spring(duration: 0.34, bounce: 0)) {
            drag = .zero
            nextP = 0
        } completion: {
            if drag == .zero { lifted = false }
        }
    }

    // Throw the card in hand onto a pile; the next card carries on into the middle.
    private func toss(_ answer: Answer) {
        guard let card = current, slot.width > 0 else { return }
        let from = handT.compose(swing(drag))
        let target = pileT(answer == .knew ? knewFrame : answer == .partly ? partlyFrame : forgotFrame)
        let carried = CardT.mix(upT, .home, nextP)
        let carriedW = 1 - smooth(nextP)
        let p0 = nextP

        var still = Transaction()
        still.disablesAnimations = true
        withTransaction(still) {
            flyers.append(Flyer(id: card.id, card: card, back: flipped, answer: answer, t: from, w: 0))
            round.pos = pos + 1
            handT = carried
            handW = carriedW
            drag = .zero
            nextP = 0
            lifted = false
            flipped = false
            flipAngle = 0
            turning = nil
        }
        tosses += 1

        if reduceMotion {
            land(card.id, answer)
            withTransaction(still) { handT = .home; handW = 0 }
            return
        }
        withAnimation(.timingCurve(0.25, 0.6, 0.3, 1, duration: 0.35)) {
            if let i = flyers.firstIndex(where: { $0.id == card.id }) {
                flyers[i].t = target
                flyers[i].w = 1
            }
        } completion: {
            land(card.id, answer)
        }
        let ms = 0.2 + 0.15 * (1 - p0)
        withAnimation(.timingCurve(0.2, 0.7, 0.3, 1, duration: ms)) { handT = .home }
        withAnimation(.easeInOut(duration: ms)) { handW = 0 }
    }

    // on the pile, and remembered: the deck screen counts the cards you knew the last time they came up
    private func land(_ id: UUID, _ answer: Answer) {
        flyers.removeAll { $0.id == id }
        switch answer {
        case .knew: round.knew.append(id)
        case .partly: round.partly.append(id)
        case .forgot: round.forgot.append(id)
        }
        store.setKnown(id, answer == .knew)
    }

    // Turn the card over: a quick spin about the upright axis to edge-on, swap sides, on round to flat.
    private func turn() {
        guard let card = current, turning == nil else { return }
        flips += 1
        if reduceMotion { flipped.toggle(); return }
        turning = card.id
        withAnimation(.timingCurve(0.45, 0, 0.75, 0.6, duration: 0.11)) { flipAngle = -90 } completion: {
            guard turning == card.id else { return }
            var still = Transaction()
            still.disablesAnimations = true
            withTransaction(still) { flipped.toggle(); flipAngle = 90 }
            withAnimation(.timingCurve(0.18, 0.58, 0.35, 1, duration: 0.2)) { flipAngle = 0 } completion: {
                if turning == card.id { turning = nil }
            }
        }
    }

    // A new round: deal the first card off Upcoming into the middle.
    private func deal() {
        guard !reduceMotion, current != nil else { handT = .home; handW = 0; return }
        var still = Transaction()
        still.disablesAnimations = true
        withTransaction(still) { handT = upT; handW = 1 }
        withAnimation(.timingCurve(0.2, 0.7, 0.3, 1, duration: 0.4).delay(0.1)) { handT = .home }
        withAnimation(.easeInOut(duration: 0.4).delay(0.1)) { handW = 0 }
    }

    private func restart(_ ids: [UUID]?) {
        withAnimation(.smooth(duration: 0.25)) {
            round = Round(deckCards: ids ?? store.cards(of: deckId).map(\.id), id: round.id + 1)
            startedAt = .now
            endedAt = nil
            flyers = []
            flipped = false
            flipAngle = 0
            turning = nil
            drag = .zero
            nextP = 0
            lifted = false
        }
        deal()
    }

    // What the end of a round says, by how many cards you knew: 70% and up, 50–69%, under 50%.
    private func verdict(knew: Int, total: Int) -> String {
        let share = total > 0 ? Double(knew) / Double(total) : 0
        if share >= 0.7 { return "Okay, show-off." }
        if share >= 0.5 { return "Not good not bad" }
        return "Yikes. Did you even study?"
    }
}

// MARK: - pieces

private struct Round {
    var id = 0
    var queue: [UUID]
    var pos = 0
    var knew: [UUID] = []
    var partly: [UUID] = []
    var forgot: [UUID] = []

    init(deckCards: [UUID], id: Int = 0) {
        self.id = id
        queue = deckCards.shuffled()
    }
}

private enum Answer { case forgot, partly, knew }

private struct Flyer: Identifiable {
    let id: UUID
    let card: Card
    let back: Bool
    let answer: Answer
    var t: CardT
    var w: CGFloat
}

// Where a card is drawn: moved, turned and scaled from the middle of the card's place.
struct CardT: Equatable {
    var x: CGFloat = 0, y: CGFloat = 0, r: Double = 0, sx: CGFloat = 1, sy: CGFloat = 1
    static let home = CardT()

    func compose(_ b: CardT) -> CardT {
        CardT(x: x + b.x, y: y + b.y, r: r + b.r, sx: sx * b.sx, sy: sy * b.sy)
    }
    static func mix(_ a: CardT, _ b: CardT, _ p: CGFloat) -> CardT {
        CardT(x: a.x + (b.x - a.x) * p, y: a.y + (b.y - a.y) * p, r: a.r + (b.r - a.r) * Double(p),
              sx: a.sx + (b.sx - a.sx) * p, sy: a.sy + (b.sy - a.sy) * p)
    }
}

private func smooth(_ v: CGFloat) -> CGFloat {
    let c = max(0, min(1, v))
    return c * c * (3 - 2 * c)
}

// One face of a practice card: the question (the framed painting) or the answer (plain white).
// `w` turns it into a pile's little white card: the art and words fade, and the corners round from
// the big card's 32pt to a pile card's 10pt as it shrinks, so it morphs rather than pops.
private struct CardFace: View {
    let card: Card
    let back: Bool
    let w: CGFloat
    let t: CardT
    let look: CardLook

    var body: some View {
        // the card is drawn full size and scaled by t, so the radius is set in full-size points
        let s = max(0.01, (t.sx + t.sy) / 2)
        let r = min((Radius.xl + (10 - Radius.xl) * w) / s, 140)
        if back {
            CardBackFace(text: card.back, radius: r).overlay {
                if w > 0 { CardBackFace(text: "", radius: r).opacity(Double(w)) }
            }
        } else {
            ArtCard(text: card.front, look: look, size: .large, radius: r, plain: w)
        }
    }
}

private struct Place: ViewModifier {
    let t: CardT
    let slot: CGRect
    let flipAngle: Double

    func body(content: Content) -> some View {
        content
            .frame(width: max(slot.width, 1), height: max(slot.height, 1))
            .rotation3DEffect(.degrees(flipAngle), axis: (x: 0, y: 1, z: 0), perspective: 0.5)
            .scaleEffect(x: t.sx, y: t.sy)
            .rotationEffect(.degrees(t.r))
            .offset(x: t.x, y: t.y)
            .position(x: slot.midX, y: slot.midY)
    }
}

extension View {
    /// Keeps `frame` up to date with where this view is on the practice table.
    func measure(_ frame: Binding<CGRect>) -> some View {
        onGeometryChange(for: CGRect.self) { $0.frame(in: .named("table")) } action: { frame.wrappedValue = $0 }
    }
}
