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

    private var m: (outer: CGFloat, pad: CGFloat, inset: CGFloat, panel: CGFloat, font: Font, ink: Color) {
        switch size {
        case .tile: (Radius.lg, 4, 8, 8, .ui(10, .semibold), look.panelInk)   // panel 8 = 16 − 8, concentric
        case .large: (Radius.xl, 4, 32, 24, .cardTitle, look.panelInkLarge)
        }
    }

    var body: some View {
        let m = m
        let outer = radius ?? m.outer
        let inner = RoundedRectangle(cornerRadius: max(0, outer - m.pad), style: .continuous)
        CardFrame(radius: outer, padding: m.pad, fill: size == .tile ? Palette.surface : .white) {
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
                RoundedRectangle(cornerRadius: look.capsule ? 999 : m.panel, style: .continuous)
                    .fill(look.panel)
                    .overlay {
                        if let ring = look.ring {
                            RoundedRectangle(cornerRadius: look.capsule ? 999 : m.panel, style: .continuous)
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
                    }
                    .padding(m.inset)
                    .opacity(1 - plain)
            }
            .clipShape(inner)
            .overlay(inner.strokeBorder(Color.black.opacity(0.05), lineWidth: 0.5))
        }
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

// A deck on the home screen: three cards in a glass pocket, a paper clip, a yellow star with how many
// cards you knew, and a badge on the pocket with the number of cards. 78 × 105, as in Figma.
struct DeckPocket: View {
    var deck: Deck
    var cards: Int
    var known: Int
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
            Image("fig-star-yellow")
                .rotationEffect(.degrees(-14.33))
                .shadow(color: Color(red: 12 / 255, green: 12 / 255, blue: 13 / 255).opacity(0.05), radius: 2, y: 1)
                .position(x: 55.1, y: 61.1)
            Text("\(known)")
                .font(.caption)
                .monospacedDigit()
                .foregroundStyle(Palette.ink70)
                .rotationEffect(.degrees(-14.33))
                .position(x: 55.4, y: 61.7)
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

// The big star at the end of a round: a glassy outline, the yellow filling and a smile.
struct ResultStar: View {
    var body: some View {
        ZStack(alignment: .topLeading) {
            Image("fig-result-star").position(x: 60, y: 60)
            Image("fig-result-fill").position(x: 59, y: 74)
            Image("fig-result-face")
                .renderingMode(.template)
                .foregroundStyle(Palette.icon)
                .scaleEffect(y: -1)
                .position(x: 59, y: 64.5)
        }
        .frame(width: 120, height: 120)
        .shadow(color: Color(red: 12 / 255, green: 12 / 255, blue: 13 / 255).opacity(0.1), radius: 8, y: 16)
        .shadow(color: Color(red: 12 / 255, green: 12 / 255, blue: 13 / 255).opacity(0.05), radius: 2, y: 4)
        .accessibilityHidden(true)
    }
}

// A practice pile: one small white card with its count (an empty, dashed spot when it holds none).
struct Pile: View {
    var count: Int
    var dim: Double = 0.1

    var body: some View {
        let outer = RoundedRectangle(cornerRadius: Radius.sm, style: .continuous)
        let inner = RoundedRectangle(cornerRadius: 8, style: .continuous)
        ZStack {
            if count == 0 {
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
        .background(count == 0 ? Color.clear : .white, in: outer)
        .overlay(outer.strokeBorder(Color.black.opacity(count == 0 ? 0.2 : 0.1), lineWidth: 0.5))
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
