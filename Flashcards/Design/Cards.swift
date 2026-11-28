import SwiftUI

// A card: a white frame around the deck's painting, and a dark panel in the middle with the question.
// `.tile` is the 96 × 120 card in a deck's grid, `.large` the card you hold in practice.
struct ArtCard: View {
    enum Size { case tile, large }
    var text: String
    var look: CardLook
    var size: Size = .tile
    /// the frame's corner radius, when it's changing (a card morphing into a pile card)
    var radius: CGFloat? = nil
    /// 0 shows the card, 1 turns it into a plain white pile card (the art and words fade out).
    var plain: CGFloat = 0
    /// the white frame's width, when it's changing (a card shrinking into a pile keeps a 2pt frame)
    var padding: CGFloat? = nil
    /// how far the panel sits inside the painting, and its corners, when they're changing
    var inset: CGFloat? = nil
    var panelRadius: CGFloat? = nil
    /// the Upcoming pile's count, written in the panel in place of the question: `show` 1 shows the
    /// count, 0 the question, in between one fades into the other as the card grows or shrinks
    var counter: Counter? = nil

    struct Counter {
        var text: String
        var size: CGFloat
        var show: CGFloat
        /// the pile's own count rolls to its new number; a card leaving the pile keeps its number
        var rolls = false
    }
    /// false leaves out the soft shadow (cards stacked in a pile, where only the top one shows it)
    var glow = true

    private var m: (outer: CGFloat, pad: CGFloat, inset: CGFloat, panel: CGFloat, font: Font, ink: Color) {
        switch size {
        case .tile: (Radius.lg, 4, 8, 8, .ui(10, .semibold), look.panelInk)   // panel 8 = 16 − 8, concentric
        case .large: (Radius.xl, 4, 32, 24, .cardTitle, look.panelInkLarge)
        }
    }

    var body: some View {
        let m = m
        let outer = radius ?? m.outer
        let pad = padding ?? m.pad
        let inner = RoundedRectangle(cornerRadius: max(0, outer - pad), style: .continuous)
        let panel: CGFloat = look.capsule ? 999 : (panelRadius ?? m.panel)
        let show = counter?.show ?? 0
        CardFrame(radius: outer, padding: pad, fill: size == .tile ? Palette.surface : .white, glow: glow) {
            ZStack {
                Color.white
                Color.clear
                    .overlay {
                        Image(look.art)
                            .resizable()
                            .scaledToFill()
                    }
                    .clipped()
                    .opacity(1 - plain)
                RoundedRectangle(cornerRadius: panel, style: .continuous)
                    .fill(look.panel)
                    .overlay {
                        if let ring = look.ring {
                            RoundedRectangle(cornerRadius: panel, style: .continuous)
                                .strokeBorder(ring, lineWidth: size == .tile ? max(1, look.ringWidth * 0.4) : look.ringWidth)
                        }
                    }
                    .overlay {
                        Text(text)
                            .font(m.font)
                            .foregroundStyle(m.ink)
                            .multilineTextAlignment(.center)
                            // one size for every card in a grid: small enough that long words fit whole
                            .lineLimit(size == .tile ? 4 : 8)
                            .minimumScaleFactor(size == .tile ? 0.9 : 0.6)
                            .padding(.horizontal, size == .tile ? 4 : 24)
                            .padding(.vertical, size == .tile ? 4 : 24)
                            .modifier(CounterFade(show: show, isCounter: false))
                    }
                    .overlay {
                        if let counter {
                            Text(counter.text)
                                .font(.ui(counter.size, .semibold))
                                .monospacedDigit()
                                .foregroundStyle(m.ink)
                                .lineLimit(1)
                                .minimumScaleFactor(0.5)
                                .contentTransition(counter.rolls ? .numericText() : .identity)
                                .modifier(CounterFade(show: show, isCounter: true))
                        }
                    }
                    .padding(inset ?? m.inset)
                    .opacity(1 - plain)
            }
            .clipShape(inner)
            .overlay(inner.strokeBorder(Color.black.opacity(0.05), lineWidth: 0.5))
        }
    }
}

// The count and the question take each other's place, quickly and with a bounce: as a card leaves the
// pile its count shrinks away in the first 15% of the way, and the question pops up from small,
// overshooting a touch before it settles. Coming back onto the pile it all runs the other way.
// Animatable, so the curve holds while a card glides as well as while it's dragged.
struct CounterFade: ViewModifier, Animatable {
    var show: CGFloat
    var isCounter: Bool
    var animatableData: CGFloat {
        get { show }
        set { show = newValue }
    }
    func body(content: Content) -> some View {
        if isCounter {
            // 0 on the pile, 1 gone
            let t = max(0, min(1, (1 - show) / 0.15))
            content
                .scaleEffect(1 - 0.7 * t * t)
                .opacity(Double(1 - t))
        } else {
            // 0 not yet there, 1 in place: starts as the count is going
            let t = max(0, min(1, (0.88 - show) / 0.25))
            content
                .scaleEffect(0.3 + 0.7 * Self.backOut(t))
                .opacity(Double(min(1, t * 3)))
        }
    }

    // ease out with an overshoot: past 1 a little, then back
    private static func backOut(_ t: CGFloat) -> CGFloat {
        let c1: CGFloat = 2.6, c3 = c1 + 1
        let u = t - 1
        return 1 + c3 * u * u * u + c1 * u * u
    }
}

// The Upcoming pile's card, 38 × 48: the card's front shrunk down, with a 2pt white frame, the
// panel filling it 3pt in from the painting's edge, and the count in the panel in the question's
// colour. Cards drawn bigger and scaled down to the pile give these in their own points (`k` of
// their points to one of the pile's), and `w` (0 a full card, 1 the pile's card) blends to them
// from the card's own frame, inset and corners.
enum PileCard {
    static let frame: CGFloat = 2, inset: CGFloat = 3, panelRadius: CGFloat = 5, countSize: CGFloat = 12

    static func padding(_ base: CGFloat, k: CGFloat, w: CGFloat) -> CGFloat { base + (frame * k - base) * w }
    static func inset(_ base: CGFloat, k: CGFloat, w: CGFloat) -> CGFloat { base + (inset * k - base) * w }
    static func panelRadius(_ base: CGFloat, k: CGFloat, w: CGFloat) -> CGFloat { base + (panelRadius * k - base) * w }
    static func counter(_ count: Int, k: CGFloat, w: CGFloat, rolls: Bool = false) -> ArtCard.Counter {
        .init(text: "\(count)", size: countSize * k, show: w, rolls: rolls)
    }
}

// The back of a practice card: plain white, the answer in the middle.
struct CardBackFace: View {
    var text: String
    /// the outer corner radius: the big practice card's by default, `Radius.lg` to match a small `.tile` card
    var radius: CGFloat = Radius.xl
    @Environment(\.font) private var font
    var body: some View {
        CardFrame(radius: radius, padding: 4, fill: .white) {
            RoundedRectangle(cornerRadius: radius - 4, style: .continuous)
                .fill(.white)
                .overlay(RoundedRectangle(cornerRadius: radius - 4, style: .continuous).strokeBorder(Color.black.opacity(0.05), lineWidth: 0.5))
                .overlay {
                    Text(text)
                        .font(font ?? .bodyText)
                        .foregroundStyle(Palette.ink)
                        .multilineTextAlignment(.center)
                        .minimumScaleFactor(0.6)
                        .padding(font == nil ? 40 : 12)
                }
        }
    }
}

// The white frame every card has: a thin edge, a little padding, and a soft glow around it.
struct CardFrame<Content: View>: View {
    var radius: CGFloat
    var padding: CGFloat
    var fill: Color
    var glow = true
    @ViewBuilder var content: Content

    var body: some View {
        let shape = RoundedRectangle(cornerRadius: radius, style: .continuous)
        content
            .padding(padding)
            .background { shape.fill(fill).shadow(color: .black.opacity(glow ? 0.25 : 0), radius: 6) }
            .overlay(shape.strokeBorder(Color.black.opacity(0.1), lineWidth: 0.5))
    }
}

// A small card with the deck's painting (the cards peeking out of a deck's pocket, the deck's icon).
struct MiniCard: View {
    var look: CardLook
    var width: CGFloat
    var height: CGFloat

    var body: some View {
        let shape = RoundedRectangle(cornerRadius: Radius.md, style: .continuous)
        let inner = RoundedRectangle(cornerRadius: Radius.md - 4, style: .continuous)
        Color.clear
            .frame(width: width - 8, height: height - 8)
            .overlay { Image(look.art).resizable().scaledToFill() }
            .clipShape(inner)
            .overlay(inner.strokeBorder(Color.black.opacity(0.1), lineWidth: 0.5))
            .padding(4)
            .background(.white, in: shape)
            .overlay(shape.strokeBorder(Color.black.opacity(0.1), lineWidth: 0.5))
    }
}

// A deck on the home screen: three cards in a glass pocket, a paper clip, and a badge on the pocket
// with the number of cards. 78 × 105, as in Figma.
struct DeckPocket: View {
    var deck: Deck
    var cards: Int
    /// false once the cards have left the pocket (opening a deck)
    var showCards = true

    var body: some View {
        let look = CardLook.of(deck)
        ZStack(alignment: .topLeading) {
            Image("fig-pocket-back")
                .shadow(color: .black.opacity(0.16), radius: 1, y: 1)
                .position(x: 39, y: 73.5)
            Group {
                MiniCard(look: look, width: 56, height: 80).offset(x: 11, y: 9)
                MiniCard(look: look, width: 60, height: 80).offset(x: 9, y: 13)
                MiniCard(look: look, width: 64, height: 88).offset(x: 7, y: 17)
            }
            .opacity(showCards ? 1 : 0)
            // the pocket's front: Liquid Glass, so the cards behind it show through blurred
            Color.clear
                .frame(width: 78, height: 49)
                .glassEffect(.regular.tint(Color(hex: 0x787878).opacity(0.2)), in: PocketFront())
                .overlay(PocketFront().stroke(Color.black.opacity(0.05), lineWidth: 1))
                .shadow(color: .black.opacity(0.16), radius: 1, y: 1)
                .shadow(color: .black.opacity(0.05), radius: 6, y: 1)
                .position(x: 39, y: 80.5)
            // the badge on the pocket holds the number of cards in the deck
            Image("fig-badge").resizable().frame(width: 22.05, height: 22.52).position(x: 39, y: 89)
            BadgeCount(count: cards, size: 10)
                .frame(width: 17)
                .position(x: 39, y: 89)
            Image("fig-clip")
                .resizable()
                .frame(width: 15, height: 17)
                .rotationEffect(.degrees(10.16))
                .position(x: 39.88, y: 78.5)
        }
        .frame(width: 78, height: 105)
        .accessibilityHidden(true)
    }
}

// The front of a deck's pocket on the home screen, 78 × 49: a dip in the middle of the top edge
// where the cards come out (the "Rectangle 2" path in Figma).
struct PocketFront: Shape {
    func path(in rect: CGRect) -> Path {
        let sx = rect.width / 78, sy = rect.height / 49
        func p(_ x: CGFloat, _ y: CGFloat) -> CGPoint { CGPoint(x: rect.minX + x * sx, y: rect.minY + y * sy) }
        var path = Path()
        path.move(to: p(0, 5.4319))
        path.addCurve(to: p(5.4319, 0), control1: p(0, 2.432), control2: p(2.432, 0))
        path.addCurve(to: p(8.2405, 0.7824), control1: p(6.4219, 0), control2: p(7.3931, 0.2706))
        path.addLine(to: p(21.517, 8.8022))
        path.addCurve(to: p(24.5361, 12.0721), control1: p(22.8124, 9.5846), control2: p(23.8593, 10.7185))
        path.addLine(to: p(25.2889, 13.5777))
        path.addCurve(to: p(32.4443, 18), control1: p(26.644, 16.288), control2: p(29.4141, 18))
        path.addLine(to: p(45.5557, 18))
        path.addCurve(to: p(52.7111, 13.5777), control1: p(48.5859, 18), control2: p(51.356, 16.288))
        path.addLine(to: p(53.4639, 12.0721))
        path.addCurve(to: p(56.483, 8.8022), control1: p(54.1407, 10.7185), control2: p(55.1876, 9.5846))
        path.addLine(to: p(69.7595, 0.7824))
        path.addCurve(to: p(72.5681, 0), control1: p(70.6069, 0.2706), control2: p(71.5781, 0))
        path.addCurve(to: p(78, 5.4319), control1: p(75.568, 0), control2: p(78, 2.432))
        path.addLine(to: p(78, 37))
        path.addCurve(to: p(66, 49), control1: p(78, 43.6274), control2: p(72.6274, 49))
        path.addLine(to: p(12, 49))
        path.addCurve(to: p(0, 37), control1: p(5.3726, 49), control2: p(0, 43.6274))
        path.closeSubpath()
        return path
    }
}

// The number of cards on a deck's badge: semibold, set a little tight.
struct BadgeCount: View {
    var count: Int
    var size: CGFloat
    var body: some View {
        Text("\(count)")
            .font(.ui(size, .semibold))
            .monospacedDigit()
            .tracking(-0.06 * size)
            .foregroundStyle(Palette.ink)
            .lineLimit(1)
            .minimumScaleFactor(0.7)   // three-digit counts
            // optical centring, measured on the badge: tight tracking pushes the digits right,
            // and figures sit a touch low in their line box
            .offset(x: -0.03 * size, y: -0.015 * size)
            .accessibilityLabel(count.counted("card"))
    }
}

// The deck's icon at the top of its screen: one card, the badge with the number of cards, and the paper clip.
struct DeckBadge: View {
    var deck: Deck
    var cards: Int

    var body: some View {
        ZStack(alignment: .topLeading) {
            MiniCard(look: CardLook.of(deck), width: 64, height: 64)
            Image("fig-badge").resizable().frame(width: 32.83, height: 33.53).position(x: 32, y: 30)
            BadgeCount(count: cards, size: 15)
                .frame(width: 25)
                .position(x: 32, y: 30)
            Image("fig-clip")
                .resizable()
                .frame(width: 38.3, height: 41.34)
                .rotationEffect(.degrees(1.52))
                .position(x: 33.5, y: 10.7)
        }
        .frame(width: 64, height: 64)
        .accessibilityHidden(true)
    }
}

// The big star at the end of a round: a glass star, the yellow filling up to `level` (0 empty,
// 1 full) and a face that goes from sad, through straight, to a smile as it fills.
struct ResultStar: View {
    var level: CGFloat = 0.7
    /// 0 calm, 1 scared (wide eyes, worried brows, an O mouth): while it's dragged and flung about
    var scared: CGFloat = 0
    /// how far it's turned, in radians. Pass it here rather than rotating the view: Liquid Glass
    /// doesn't turn with a rotation effect (it's redrawn to fit the turned box, so the star seems to
    /// grow and shrink), so the glass's shape is turned instead
    var angle: Double = 0

    var body: some View {
        ZStack(alignment: .topLeading) {
            // the yellow, filling the whole star up to the level, behind the glass: the glass frosts
            // it and softens its top edge
            // (a mask, not a path intersection: on iOS the intersection came back as a plain box)
            StarGlass()
                .fill(Color(hex: 0xFFCC00))
                .mask(StarLevel(level: level))
                .frame(width: 116, height: 116)
                .rotationEffect(.radians(angle))
                .position(x: 60, y: 60)
            // the star itself: Liquid Glass like the pocket on the home screen
            Color.clear
                .frame(width: 116, height: 116)
                .glassEffect(.regular.tint(Color(hex: 0x787878).opacity(0.2)), in: StarGlass(angle: angle))
                .overlay(StarGlass(angle: angle).stroke(Color.black.opacity(0.05), lineWidth: 1))
                .position(x: 60, y: 60)
            ZStack(alignment: .topLeading) {
                StarFace(level: level, scared: scared)
                    .frame(width: 29.6, height: 27.2)
                    .foregroundStyle(Palette.icon)
                    .position(x: 60, y: 67)
            }
            .frame(width: 120, height: 120)
            .rotationEffect(.radians(angle))
        }
        .frame(width: 120, height: 120)
        .shadow(color: Color(red: 12 / 255, green: 12 / 255, blue: 13 / 255).opacity(0.1), radius: 8, y: 16)
        .shadow(color: Color(red: 12 / 255, green: 12 / 255, blue: 13 / 255).opacity(0.05), radius: 2, y: 4)
        .accessibilityHidden(true)
    }
}

// The star's outline, from fig-result-star, in its 108 × 108 box.
private func starPath(in rect: CGRect) -> Path {
    let sx = rect.width / 108.016, sy = rect.height / 108.008
    func p(_ x: CGFloat, _ y: CGFloat) -> CGPoint { CGPoint(x: rect.minX + x * sx, y: rect.minY + y * sy) }
    var path = Path()
    path.move(to: p(62.646, 11.2209))
    path.addLine(to: p(71.4451, 28.9644))
    path.addCurve(to: p(78.5443, 34.2572), control1: p(72.6449, 31.4344), control2: p(75.8446, 33.8035))
    path.addLine(to: p(94.4925, 36.9288))
    path.addCurve(to: p(99.7419, 53.4625), control1: p(104.691, 38.6426), control2: p(107.091, 46.103))
    path.addLine(to: p(87.3433, 65.9636))
    path.addCurve(to: p(84.7436, 75.0873), control1: p(85.2435, 68.0807), control2: p(84.0937, 72.1637))
    path.addLine(to: p(88.2932, 90.5625))
    path.addCurve(to: p(73.8948, 101.148), control1: p(91.0929, 102.812), control2: p(84.6436, 107.55))
    path.addLine(to: p(58.9465, 92.2259))
    path.addCurve(to: p(49.0475, 92.2259), control1: p(56.2468, 90.6129), control2: p(51.7972, 90.6129))
    path.addLine(to: p(34.0992, 101.148))
    path.addCurve(to: p(19.7008, 90.5625), control1: p(23.4004, 107.55), control2: p(16.9011, 102.761))
    path.addLine(to: p(23.2504, 75.0873))
    path.addCurve(to: p(20.6507, 65.9636), control1: p(23.9003, 72.1637), control2: p(22.7504, 68.0807))
    path.addLine(to: p(8.25205, 53.4625))
    path.addCurve(to: p(13.5015, 36.9288), control1: p(0.952853, 46.103), control2: p(3.3026, 38.6426))
    path.addLine(to: p(29.4497, 34.2572))
    path.addCurve(to: p(36.4989, 28.9644), control1: p(32.0994, 33.8035), control2: p(35.2991, 31.4344))
    path.addLine(to: p(45.298, 11.2209))
    path.addCurve(to: p(62.646, 11.2209), control1: p(50.0974, 1.59304), control2: p(57.8966, 1.59304))
    path.closeSubpath()
    return path
}

// The glass star: the outline's shape with its 8pt rounded stroke filled in, so it keeps the outline
// image's size and soft points, in a 116 × 116 box (the 108 one plus the stroke's 4 all round).
private struct StarGlass: Shape {
    var angle: Double = 0
    var animatableData: Double {
        get { angle }
        set { angle = newValue }
    }

    func path(in rect: CGRect) -> Path {
        let k = rect.width / 116
        let star = starPath(in: CGRect(x: rect.minX + 4 * k, y: rect.minY + 4 * k, width: 108.016 * k, height: 108.008 * k))
        let whole = star.union(star.strokedPath(StrokeStyle(lineWidth: 8 * k, lineCap: .round, lineJoin: .round)))
        guard angle != 0 else { return whole }
        // turned about the middle of its box
        let turn = CGAffineTransform(translationX: rect.midX, y: rect.midY)
            .rotated(by: angle)
            .translatedBy(x: -rect.midX, y: -rect.midY)
        return whole.applying(turn)
    }
}

// The part of the star's box below the level: the yellow shows through it.
private struct StarLevel: Shape {
    var level: CGFloat
    var animatableData: CGFloat {
        get { level }
        set { level = newValue }
    }

    func path(in rect: CGRect) -> Path {
        let b = StarGlass().path(in: rect).boundingRect
        let top = b.maxY - b.height * max(0, min(1, level))
        return Path(CGRect(x: rect.minX, y: top, width: rect.width, height: rect.maxY - top))
    }
}

// The star's face, drawn in an 18.5 × 17 box (fig-result-face's) and shown bigger, rounded like the icons, with some attitude that changes as it
// fills: nearly empty it's unimpressed (heavy lids, one eyebrow up, a lopsided frown); around half
// it's "meh" (half-lidded, a flat crooked mouth); from about three quarters it's smug (eyes shut
// in a happy squint and a lopsided grin). Everything morphs in between.
private struct StarFace: Shape {
    /// how full the star is: the face morphs with it as it fills
    var level: CGFloat
    var scared: CGFloat = 0
    var blink: CGFloat = 0
    var animatableData: AnimatablePair<CGFloat, CGFloat> {
        get { AnimatablePair(level, scared) }
        set { level = newValue.first; scared = newValue.second }
    }

    // 0 unimpressed, 1 meh, 2 smug, from the level: unimpressed under half, meh from half, smug from
    // about three quarters, morphing in between
    private var mood: CGFloat {
        let l = max(0, min(1, level))
        let stops: [(CGFloat, CGFloat)] = [(0, 0), (0.45, 0.15), (0.55, 1), (0.62, 1), (0.75, 2), (1, 2)]
        for i in 1..<stops.count where l <= stops[i].0 {
            let (a, b) = (stops[i - 1], stops[i])
            return a.1 + (b.1 - a.1) * (l - a.0) / (b.0 - a.0)
        }
        return 2
    }

    private struct Look {
        var lid: CGFloat     // 0 open, 1 heavy half-closed lids
        var squint: CGFloat  // 0 dot eyes, 1 happy ^ ^ eyes
        var brow: CGFloat    // 0 none, 1 one eyebrow raised
        var smile: CGFloat   // -1 frown, 0 flat, 1 smile
        var tilt: CGFloat    // the mouth's slant: + right corner up
        var width: CGFloat   // half the mouth's width
    }

    // unimpressed, meh, smug
    private static let looks: [Look] = [
        Look(lid: 1, squint: 0, brow: 1, smile: -0.7, tilt: -0.6, width: 5.5),
        Look(lid: 0.55, squint: 0, brow: 0, smile: 0, tilt: 0.45, width: 4.5),
        Look(lid: 0, squint: 1, brow: 0, smile: 1.15, tilt: 0.65, width: 7),
    ]

    // between two looks; a spring's overshoot past either end carries on a little, so the face
    // over-reacts and settles
    private var look: Look {
        let m = max(-0.3, min(2.3, mood))
        let i = m < 1 ? 0 : 1
        let (a, b) = (Self.looks[i], Self.looks[i + 1])
        let t = m - CGFloat(i)
        func mix(_ x: CGFloat, _ y: CGFloat) -> CGFloat { x + (y - x) * t }
        return Look(lid: max(0, mix(a.lid, b.lid)), squint: max(0, min(1, mix(a.squint, b.squint))),
                    brow: max(0, mix(a.brow, b.brow)), smile: mix(a.smile, b.smile),
                    tilt: mix(a.tilt, b.tilt), width: max(0, mix(a.width, b.width)))
    }

    func path(in rect: CGRect) -> Path {
        let k = rect.width / 18.5
        func p(_ x: CGFloat, _ y: CGFloat) -> CGPoint { CGPoint(x: rect.minX + x * k, y: rect.minY + y * k) }
        func stroke(_ path: Path, _ w: CGFloat) -> Path {
            w > 0.05 ? path.strokedPath(StrokeStyle(lineWidth: w * k, lineCap: .round, lineJoin: .round)) : Path()
        }
        let f = look
        // scared takes over from the look: lids up, eyes open wide, the mouth goes from its line to an O
        let sc = max(0, min(1, scared)), calm = 1 - sc
        var out = Path()
        for cx in [2.75, 15.75] as [CGFloat] {
            let cy: CGFloat = 3
            let lid = f.lid * calm, squint = f.squint * calm
            // the eye: a round dot that stretches into a short rounded dash as the lids get heavy,
            // and fades out of the way as the eye squints shut; round ends, like the icons.
            // Scared, it's a big round dot
            let open = (2.4 - 0.5 * lid) * (1 - squint) + 1.3 * sc
            let w = open + (min(open, 1.1) - open) * blink   // a blink shuts it to a thin line
            let h = 1.1 * lid + (1.6 - 1.1 * lid) * blink * (1 - squint)
            var eye = Path()
            eye.move(to: p(cx - h, cy + 0.3 * lid))
            eye.addLine(to: p(cx + h + 0.001, cy + 0.3 * lid))
            out.addPath(stroke(eye, w))
            // the happy squint: a soft ^
            var arc = Path()
            arc.move(to: p(cx - 2.3, cy + 1.2))
            arc.addCurve(to: p(cx + 2.3, cy + 1.2), control1: p(cx - 1.9, cy - 1.8), control2: p(cx + 1.9, cy - 1.8))
            out.addPath(stroke(arc, 1.25 * squint))
            // worried brows, both up, their inner ends higher
            let inward: CGFloat = cx < 9 ? 1 : -1
            var worry = Path()
            worry.move(to: p(cx - 2 * inward, -1.2))
            worry.addQuadCurve(to: p(cx + 1.8 * inward, -3.2), control: p(cx, -2.6))
            out.addPath(stroke(worry, 1.15 * sc))
        }
        // one eyebrow up, over the right eye: "excuse me?"
        var brow = Path()
        brow.move(to: p(13.5, -1.2 - 0.6 * f.brow))
        brow.addQuadCurve(to: p(18, -2.2 - 1.6 * f.brow), control: p(15.5, -3 - 1.4 * f.brow))
        out.addPath(stroke(brow, 1.15 * f.brow * calm))
        // the mouth: slanted by tilt, bent by smile, drawing in to nothing as the O opens
        let mx: CGFloat = 9.25, my: CGFloat = 13
        let half = f.width * calm, tilt = f.tilt * calm, smile = f.smile * calm
        if half > 0.2 {
            let left = p(mx - half, my + 1.6 * tilt), right = p(mx + half, my - 1.6 * tilt)
            let mid = CGPoint(x: (left.x + right.x) / 2, y: (left.y + right.y) / 2 + 2.6 * smile * k)
            var mouth = Path()
            mouth.move(to: left)
            mouth.addQuadCurve(to: right, control: CGPoint(x: 2 * mid.x - (left.x + right.x) / 2, y: 2 * mid.y - (left.y + right.y) / 2))
            out.addPath(stroke(mouth, 1.25))
        }
        // the O
        if sc > 0.02 {
            let ow = 4 * sc, oh = 5 * sc
            out.addPath(stroke(Path(ellipseIn: CGRect(origin: p(mx - ow / 2, my + 0.5 - oh / 2), size: CGSize(width: ow * k, height: oh * k))), 1.25))
        }
        return out
    }
}

// A practice pile: one small white card with its count (an empty, dashed spot when it holds none).
struct Pile: View {
    var count: Int
    var dim: Double = 0.1
    /// whether it holds cards; by default, whether `count` is above 0 (the results count up from 0
    /// on a pile that's already full)
    var filled: Bool?

    var body: some View {
        let outer = RoundedRectangle(cornerRadius: Radius.sm, style: .continuous)
        let inner = RoundedRectangle(cornerRadius: 8, style: .continuous)
        let empty = !(filled ?? (count > 0))
        ZStack {
            if empty {
                inner.strokeBorder(Color.black.opacity(0.15), style: StrokeStyle(lineWidth: 0.5, dash: [2, 2]))
            } else {
                inner.fill(.white)
                inner.strokeBorder(Color.black.opacity(0.05), lineWidth: 0.5)
            }
            Text("\(count)")
                .font(.label)
                .monospacedDigit()
                .foregroundStyle(Palette.ink35)
                .contentTransition(.numericText(value: Double(count)))
        }
        .padding(2)
        .background(empty ? Color.clear : .white, in: outer)
        .overlay(outer.strokeBorder(Color.black.opacity(empty ? 0.2 : 0.1), lineWidth: 0.5))
        .frame(width: 38, height: 48)
        .animation(.spring(duration: 0.3, bounce: 0), value: count)
        .accessibilityHidden(true)
    }
}

// A pile and its name, as under the practice card and on the results.
struct PileColumn: View {
    var label: String
    var count: Int
    var body: some View {
        VStack(spacing: 8) {
            Pile(count: count)
            Text(label).font(.footnote).foregroundStyle(Palette.ink70).fixedSize()
        }
        .frame(width: 42)
    }
}

// A card's front and back side by side, tilted apart, as they look in practice: the preview in the
// deck editor and on the add/edit card sheet.
struct CardPairPreview: View {
    var front: String
    var back: String
    var look: CardLook

    var body: some View {
        HStack(spacing: -26) {
            ArtCard(text: front, look: look)
                .frame(width: 109, height: 136)
                .rotationEffect(.degrees(-15)).zIndex(2)
            CardBackFace(text: back, radius: Radius.lg)
                .font(.ui(11))
                .frame(width: 109, height: 136)
                .rotationEffect(.degrees(15)).zIndex(1)
        }
        .frame(height: 200)
        .frame(maxWidth: .infinity)
        .accessibilityHidden(true)
    }
}
