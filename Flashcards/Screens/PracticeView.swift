import SwiftUI

// Practice, played like a real deck of cards on a table.
// Four piles: Upcoming (top), and Forgot, Partly and Got it along the bottom, and one card in your hand.
// Swipe the card right if you knew it, left if you forgot, down if you partly knew it: it glides onto that pile. The next card
// lifts off Upcoming as soon as you start moving the card in your hand and travels in step with it;
// let go early and both go back. Tap the card to turn it over.
struct PracticeView: View {
    let deckId: UUID
    @Binding var path: [Route]

    @Environment(Store.self) private var store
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
    @State private var pilesHome: CGRect = .zero    // where the three piles sit during the round
    @State private var pilesResult: CGRect = .zero  // their place under the star on the results
    @State private var tosses = 0
    // the results come in in steps: 1 the star grows in and the piles move up,
    // counting up while the star fills; 2 the verdict; 3 the buttons
    @State private var stage = 0
    @State private var tally = [0, 0, 0]        // Forgot, Partly, Got it as shown, counting up from 0
    @State private var starLevel: CGFloat = 0
    // the star on the results is a sticker you can push about: it swings round the point you hold,
    // spins when flicked, and drifts home, righting itself
    @State private var starP: CGSize = .zero       // how far it is from its place
    @State private var starV: CGSize = .zero       // its speed, points per second
    @State private var starAngle: Double = 0       // radians
    @State private var starSpin: Double = 0        // radians per second
    @State private var starGrab: StarGrab?
    @State private var starScared: CGFloat = 0
    @State private var starHome: CGRect = .zero    // its place on the table
    @State private var starFlight: Task<Void, Never>?
    @FocusState private var focused: Bool
    @State private var showingOptions = false
    /// the small timer under the deck's name; remembered between practices
    @AppStorage("practiceTimer") private var timerOn = true

    private static let rot = 0.06        // degrees of swing per point of drag
    private static let flick: CGFloat = 500 // points per second that count as a flick

    var body: some View {
        let deck = store.deck(deckId)
        let look = CardLook.of(deck)
        GeometryReader { geo in
            ZStack {
                // the deck screen's grey card box, grown to fill the screen
                TableBackground().zIndex(0)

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
                // the time under the deck's name; on the results it stays, stopped at the round's time
                if timerOn || finished { clock.zIndex(1).transition(.opacity) }

                // above the piles, so the star flies over them when it's flung about
                if finished { result.zIndex(3.5) }

                ForEach(shownIds, id: \.self) { id in
                    cardLayer(id, look: look)
                }

                // during the round along the bottom; at the end they move up under the star
                pilesAnchor
                piles(width: geo.size.width).zIndex(3)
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
            // in case the card's place and the Upcoming pile were measured before anything watched
            // for it: start anyway once they're there
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.4) { if ready { begin() } }
        }
        .onChange(of: ready, initial: true) { _, ok in
            // a moment for the top bar to settle, so the Upcoming pile is measured where it ends up
            if ok && !started {
                DispatchQueue.main.asyncAfter(deadline: .now() + 0.1) { begin() }
            }
            guard ok else { return }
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
        .onChange(of: finished) { _, done in if done { endedAt = .now; showResults() } }
        .onChange(of: round.queue.isEmpty) { _, empty in if empty { exit() } }
    }

    private func begin() {
        guard !started else { return }
        started = true; startedAt = .now; deal()
    }

    // Back to the deck without the push slide: the deck screen shrinks this background back into its
    // card box and the Upcoming pile spreads back into its cards.
    private func exit() {
        var still = Transaction()
        still.disablesAnimations = true
        withTransaction(still) {
            if case .practice = path.last { path.removeLast() }
        }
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
    private var pileScale: CGFloat { slot.width > 0 ? (38 / slot.width + 48 / slot.height) / 2 : 0.125 }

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
            // dealt off Upcoming, it was the top of the pile, with itself counted
            CardFace(card: c, back: flipped, w: handW, t: t, look: look, toUpcoming: true,
                     count: max(1, round.queue.count - pos), pileScale: pileScale)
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
            CardFace(card: n, back: false, w: 1 - smooth(nextP), t: t, look: look, toUpcoming: true,
                     count: max(1, round.queue.count - pos - 1), pileScale: pileScale)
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
                Button { exit() } label: {
                    Label { Text("End practice") } icon: { Icon(name: .close) }.labelStyle(.iconOnly)
                }
            }
            ToolbarItem(placement: .principal) {
                Text(deck?.name ?? "").font(.heading)
            }
            ToolbarItem(placement: .topBarTrailing) {
                Button { showingOptions = true } label: {
                    Label { Text("Practice options") } icon: { Icon(name: .more) }.labelStyle(.iconOnly)
                }
                // a small bubble under the button, with a switch for the timer
                .popover(isPresented: $showingOptions, arrowEdge: .top) {
                    Toggle("Timer", isOn: $timerOn.animation(.easeOut(duration: 0.2)))
                        .font(.bodyText)
                        .toggleStyle(.switch)
                        .padding(.horizontal, 20)
                        .padding(.vertical, 14)
                        .frame(width: 220)
                        .presentationCompactAdaptation(.popover)
                }
            }
        }
    }

    private func elapsed(at now: Date) -> Int {
        started ? max(0, Int((endedAt ?? now).timeIntervalSince(startedAt))) : 0
    }

    // the time so far, small, just under the deck's name in the top bar
    private var clock: some View {
        TimelineView(.periodic(from: startedAt, by: 1)) { ctx in
            TimerPill(seconds: elapsed(at: ctx.date), small: true)
        }
        // tucked up into the bottom of the bar, a few points under the name
        .offset(y: -15)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
    }

    private var upcomingPile: some View {
        // before the first card is dealt, the whole deck: it counts down as that card leaves
        UpcomingPile(count: started ? upcoming : store.cards(of: deckId).count,
                     look: CardLook.of(store.deck(deckId)), slot: slot.size)
            .measure($upFrame)
            .padding(.top, 43)
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
            .accessibilityElement()
            .accessibilityLabel("\(upcoming) cards to come")
    }

    private static let resultSpacing: CGFloat = 14
    private static let resultWidth: CGFloat = 42 * 3 + 2 * resultSpacing

    // Where the piles sit during the round, laid out but not drawn, so the real piles can be moved
    // away from it and back.
    private var pilesAnchor: some View {
        PileColumn(label: "Forgot", count: 0)
            .hidden()
            .measure($pilesHome)
            .padding(.bottom, 20)
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .bottom)
            .allowsHitTesting(false)
            .accessibilityHidden(true)
    }

    // The three piles. When the round is over they slide up, closing in, to their place under the star.
    private func piles(width: CGFloat) -> some View {
        let up = finished && pilesResult.height > 0 && pilesHome.height > 0
        let dy = up ? pilesResult.midY - pilesHome.midY : 0
        // on the results the counts start at 0 and count up to what's in each pile
        let shown = finished ? tally : [round.forgot.count, round.partly.count, round.knew.count]
        return HStack(alignment: .top, spacing: 0) {
            pileButton("Forgot", count: shown[0], real: round.forgot.count, frame: $forgotFrame) { toss(.forgot) }
            Spacer(minLength: Self.resultSpacing)
            pileButton("Partly", count: shown[1], real: round.partly.count, frame: $partlyFrame) { toss(.partly) }
            Spacer(minLength: Self.resultSpacing)
            pileButton("Got it", count: shown[2], real: round.knew.count, frame: $knewFrame) { toss(.knew) }
        }
        .frame(width: up ? Self.resultWidth : max(Self.resultWidth, width - 110))
        .offset(y: dy)
        .padding(.bottom, 20)
        .frame(maxHeight: .infinity, alignment: .bottom)
        .animation(.spring(duration: 0.55, bounce: 0.12), value: up)
    }

    private func pileButton(_ label: String, count: Int, real: Int, frame: Binding<CGRect>, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            VStack(spacing: 8) {
                Pile(count: count, filled: real > 0).measure(frame)
                Text(label).font(.footnote).foregroundStyle(Palette.ink70).fixedSize()
            }
            .frame(width: 42)
        }
        .buttonStyle(PressStyle())
        .disabled(current == nil)
        .accessibilityLabel(label)
        .accessibilityValue("\(real)")
    }

    private var result: some View {
        let n = round.knew.count + round.partly.count + round.forgot.count
        let misses = round.forgot + round.partly
        let says = verdict(knew: round.knew.count, total: n)
        // the whole group, star to buttons, centred on the screen
        return VStack(spacing: 0) {
            Spacer(minLength: 0)
            // grows in from the top as the piles come up
            // turned by its angle inside (glass can't be rotated as a view)
            ResultStar(level: starLevel, scared: starScared, angle: starAngle)
                .scaleEffect(stage >= 1 ? 1 : 0.3, anchor: .top)
                .offset(y: stage >= 1 ? 0 : -60)
                .opacity(stage >= 1 ? 1 : 0)
                .offset(starP)
                .contentShape(Rectangle())
                .gesture(starDrag)
                .allowsHitTesting(stage >= 1)
                // its place, measured without the drag
                .background(Color.clear.measure($starHome).allowsHitTesting(false))
                // drawn over the title, piles and buttons when it's dragged across them
                .zIndex(1)
            // the verdict, under the star; its room is kept from the start so nothing moves when it comes
            ZStack {
                Text(says).font(.title1).multilineTextAlignment(.center).hidden()
                if stage >= 2 {
                    StretchText(text: says, delay: 0).font(.title1)
                        .transition(.opacity)
                }
            }
            .padding(.top, 24)
            // the piles' place: the round's own piles move up into it
            HStack(alignment: .top, spacing: Self.resultSpacing) {
                PileColumn(label: "Forgot", count: 0)
                PileColumn(label: "Partly", count: 0)
                PileColumn(label: "Got it", count: 0)
            }
            .hidden()
            .measure($pilesResult)
            .accessibilityHidden(true)
            .padding(.top, 28)
            HStack(spacing: 12) {
                Button { restart(misses.isEmpty ? nil : misses) } label: {
                    HStack(spacing: 7) {
                        Icon(name: .redo)
                        Text("Redo")
                    }
                }
                // all correct: Done is the main button, Redo the plain one
                .buttonStyle(.pill(misses.isEmpty ? .light : .dark, grow: true, leadingIcon: true))
                .accessibilityLabel(misses.isEmpty ? "Run it all back" : "Redo the misses")
                Button("Done") { exit() }.buttonStyle(.pill(misses.isEmpty ? .dark : .light, grow: true))
            }
            .frame(maxWidth: 307)
            .padding(.top, 36)
            .opacity(stage >= 3 ? 1 : 0)
            .offset(y: stage >= 3 ? 0 : 16)
            .allowsHitTesting(stage >= 3)
            Spacer(minLength: 0)
        }
        .padding(.horizontal, 32)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .id(round.id)
    }

    // MARK: the star toy

    // Hold it anywhere: that point stays under your finger. Pulled off-centre it swings round, the
    // way a sticker does when you push it by its corner; it looks scared the whole time.
    private var starDrag: some Gesture {
        DragGesture(minimumDistance: 0, coordinateSpace: .named("table"))
            .onChanged { value in
                let center = CGPoint(x: starHome.midX + starP.width, y: starHome.midY + starP.height)
                if starGrab == nil {
                    starFlight?.cancel()
                    // where it's held, in the star's own (unturned) frame
                    let r = CGPoint(x: value.startLocation.x - center.x, y: value.startLocation.y - center.y)
                    starGrab = StarGrab(r: r.rotated(by: -starAngle), finger: value.startLocation, time: value.time)
                    starSpin = 0
                    withAnimation(.spring(duration: 0.25, bounce: 0.3)) { starScared = 1 }
                }
                guard var g = starGrab else { return }
                let d = CGPoint(x: value.location.x - g.finger.x, y: value.location.y - g.finger.y)
                let r = g.r.rotated(by: starAngle)
                // the push turns it about its middle, more the further out it's held
                let turn = Double(r.x * d.y - r.y * d.x) / Double(r.x * r.x + r.y * r.y + Self.starRadius * Self.starRadius)
                starAngle += turn
                let held = g.r.rotated(by: starAngle)
                let dt = max(value.time.timeIntervalSince(g.time), 1.0 / 240)
                starSpin = starSpin * 0.6 + (turn / dt) * 0.4
                starP = CGSize(width: value.location.x - held.x - starHome.midX, height: value.location.y - held.y - starHome.midY)
                g.finger = value.location; g.time = value.time
                starGrab = g
            }
            .onEnded { value in
                // a flick carries on: it keeps the finger's speed, and the spin from being flicked off-centre
                if let g = starGrab {
                    let r = g.r.rotated(by: starAngle)
                    let v = value.velocity
                    let flick = Double(r.x * v.height - r.y * v.width) / Double(r.x * r.x + r.y * r.y + Self.starRadius * Self.starRadius)
                    starSpin = abs(flick) > abs(starSpin) ? flick : starSpin
                    starV = CGSize(width: v.width, height: v.height)
                }
                starGrab = nil
                flyStarHome()
            }
    }

    private static let starRadius: CGFloat = 55

    // Let go: it drifts home on a soft spring, carrying on in the direction it was flung first (off
    // the screen, if it was flung hard), and spins down until it rights itself with a wobble.
    private func flyStarHome() {
        starFlight?.cancel()
        if reduceMotion {
            withAnimation(.smooth(duration: 0.35)) {
                starP = .zero; starV = .zero; starAngle = (starAngle / (2 * .pi)).rounded() * 2 * .pi; starSpin = 0; starScared = 0
            }
            return
        }
        starFlight = Task { @MainActor in
            // the pull home and how quickly the throw dies down
            let k: CGFloat = 55, damping: CGFloat = 9
            // turning upright works like a pendulum, so a hard spin goes round a few times first
            let upright = 40.0, friction = 3.5
            var p = starP, v = starV, a = starAngle, w = starSpin
            var last = Date.now
            while !Task.isCancelled {
                try? await Task.sleep(for: .milliseconds(8))
                let now = Date.now
                let dt = min(now.timeIntervalSince(last), 1.0 / 30)
                last = now
                let n = 4
                for _ in 0..<n {
                    let h = dt / Double(n)
                    v.width += (-k * p.width - damping * v.width) * CGFloat(h)
                    v.height += (-k * p.height - damping * v.height) * CGFloat(h)
                    p.width += v.width * CGFloat(h)
                    p.height += v.height * CGFloat(h)
                    w += (-upright * sin(a) - friction * w) * h
                    a += w * h
                }
                starP = p; starV = v; starAngle = a; starSpin = w
                if hypot(p.width, p.height) < 0.5 && hypot(v.width, v.height) < 8 && abs(sin(a)) < 0.01 && cos(a) > 0 && abs(w) < 0.05 { break }
            }
            guard !Task.isCancelled else { return }
            starP = .zero; starV = .zero; starSpin = 0
            starAngle = 0
            withAnimation(.spring(duration: 0.4, bounce: 0.2)) { starScared = 0 }
        }
    }

    // The end of a round, in steps: the star grows in from the top while the piles move
    // up under it; then the counts tick up from 0 one by one as the star fills to the share you knew,
    // its face morphing with it; then the verdict, then the buttons.
    private func showResults() {
        let counts = [round.forgot.count, round.partly.count, round.knew.count]
        let total = counts.reduce(0, +)
        let level = total > 0 ? CGFloat(round.knew.count) / CGFloat(total) : 0
        // counted on the deck: a practice, and a star for the whole deck with nothing missed
        store.recordPractice(deckId, perfect: round.wholeDeck && total > 0 && round.knew.count == total)
        var still = Transaction()
        still.disablesAnimations = true
        withTransaction(still) { stage = 0; tally = [0, 0, 0]; starLevel = 0 }
        if reduceMotion {
            stage = 3; tally = counts; starLevel = level
            return
        }
        let rid = round.id
        func later(_ t: Double, _ f: @escaping () -> Void) {
            DispatchQueue.main.asyncAfter(deadline: .now() + t) { if round.id == rid && finished { f() } }
        }
        // no bounce: the star grows to its size without overshooting it
        DispatchQueue.main.async { withAnimation(.spring(duration: 0.55, bounce: 0)) { stage = 1 } }

        let count0 = 0.45, countFor = 1.1   // when the counting starts, and how long it takes
        // the face morphs with the yellow as it rises
        later(count0) { withAnimation(.easeInOut(duration: countFor)) { starLevel = level } }
        for (i, c) in counts.enumerated() where c > 0 {
            for k in 1...c {
                later(count0 + countFor * Double(k) / Double(c)) { tally[i] = k }
            }
        }
        later(count0 + countFor + 0.15) { withAnimation(.easeOut(duration: 0.2)) { stage = 2 } }
        later(count0 + countFor + 0.75) { withAnimation(.spring(duration: 0.45, bounce: 0)) { stage = 3 } }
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
            round = Round(deckCards: ids ?? store.cards(of: deckId).map(\.id), id: round.id + 1, wholeDeck: ids == nil)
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
        stage = 0; tally = [0, 0, 0]; starLevel = 0
        starFlight?.cancel(); starP = .zero; starV = .zero; starAngle = 0; starSpin = 0; starScared = 0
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
    /// the whole deck, not a redo of the misses: only these can earn a star
    var wholeDeck = true

    init(deckCards: [UUID], id: Int = 0, wholeDeck: Bool = true) {
        self.id = id
        self.wholeDeck = wholeDeck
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

// The Upcoming pile: one small card, the front of a card shrunk down, with how many cards are still
// to come written in its panel. It's drawn as the big practice card shrunk down, exactly as the cards coming
// off it start out, so nothing jumps when one is dealt. Empty, it's a dashed spot like the others.
private struct UpcomingPile: View {
    var count: Int
    var look: CardLook
    var slot: CGSize

    var body: some View {
        let size = slot.width > 0 ? slot : CGSize(width: 298, height: 397)
        let s = (38 / size.width + 48 / size.height) / 2
        ZStack {
            if count == 0 {
                Pile(count: 0)
            } else {
                // the same 10pt corners and 2pt white frame the other piles have, once shrunk
                let k = 1 / s
                ArtCard(text: "", look: look, size: .large, radius: min(10 * k, 140),
                        padding: PileCard.frame * k, inset: PileCard.inset * k,
                        panelRadius: PileCard.panelRadius * k, counter: PileCard.counter(count, k: k, w: 1, rolls: true))
                    .frame(width: size.width, height: size.height)
                    .scaleEffect(x: 38 / size.width, y: 48 / size.height)
                    .frame(width: 38, height: 48)
            }
        }
        .frame(width: 38, height: 48)
        .animation(.spring(duration: 0.3, bounce: 0), value: count)
        .accessibilityHidden(true)
    }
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
    /// true: morphs into the Upcoming pile's card (the front shrunk down, the count in its panel);
    /// false: into a plain white card on Forgot, Partly or Got it
    var toUpcoming = false
    /// the count the Upcoming pile showed with this card on top
    var count = 0
    /// the pile's size over the card's: 38 / 298 or so
    var pileScale: CGFloat = 0.125

    var body: some View {
        // the card is drawn full size and scaled by t, so the radius is set in full-size points
        let s = max(0.01, (t.sx + t.sy) / 2)
        let r = min((Radius.xl + (10 - Radius.xl) * w) / s, 140)
        if back {
            CardBackFace(text: card.back, radius: r).overlay {
                if w > 0 { CardBackFace(text: "", radius: r).opacity(Double(w)) }
            }
        } else {
            if toUpcoming {
                // frame, panel and count blend to the Upcoming pile's, set in full-size points so
                // they come out at the pile's sizes once shrunk; the count stays one size, growing
                // with the card while it fades into the question
                let k = 1 / max(0.01, pileScale)
                // the white border is set by how big it looks on screen (the pile's 2pt to the card's
                // 4pt), like the radius, so it doesn't swell while the card grows faster than w changes
                let border = min((4 + (PileCard.frame - 4) * w) / s, PileCard.frame * k)
                ArtCard(text: card.front, look: look, size: .large, radius: r,
                        padding: border, inset: PileCard.inset(32, k: k, w: w),
                        panelRadius: PileCard.panelRadius(24, k: k, w: w), counter: PileCard.counter(count, k: k, w: w))
            } else {
                ArtCard(text: card.front, look: look, size: .large, radius: r, plain: w)
            }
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

// Where the star is held: the point under the finger in the star's own frame, and the finger's last
// place and time.
private struct StarGrab {
    var r: CGPoint
    var finger: CGPoint
    var time: Date
}

private extension CGPoint {
    func rotated(by a: Double) -> CGPoint {
        let c = CGFloat(cos(a)), s = CGFloat(sin(a))
        return CGPoint(x: x * c - y * s, y: x * s + y * c)
    }
}
