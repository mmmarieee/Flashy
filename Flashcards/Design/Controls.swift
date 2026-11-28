import SwiftUI

// Icons: Hugeicons (stroke, rounded), the library on the kit's Icons page, all on the same 24pt grid
// with a 1.5 stroke, drawn in the label colour and at one size in buttons and toolbars.
struct Icon: View {
    enum Name: String {
        case arrowBack = "hi-back", more = "hi-more", person = "hi-user", plus = "hi-plus",
             play = "hi-play", close = "hi-close", stopwatch = "hi-stopwatch", stopwatchFill = "hi-stopwatch-fill", redo = "hi-redo"
    }
    /// the one icon size for buttons and toolbars
    static let buttonSize: CGFloat = 20

    let name: Name
    var size: CGFloat = Icon.buttonSize

    var body: some View {
        Image(name.rawValue)
            .renderingMode(.template)
            .resizable()
            .frame(width: size, height: size)
            .accessibilityHidden(true)
    }
}

// The kit's Liquid Glass buttons, 50 tall: solid black glass (the main action) or plain
// Glass. `round` is the 50 × 50 icon button.
struct PillStyle: ButtonStyle {
    enum Tone { case light, dark }
    var tone: Tone = .light
    var round = false
    var grow = false
    /// a leading icon: 2pt less padding on that side, so icon and text look centred
    var leadingIcon = false
    @Environment(\.isEnabled) private var isEnabled

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(.button)
            .lineLimit(1)
            .foregroundStyle(tone == .dark ? Palette.onDark : Palette.ink)
            .padding(.leading, round ? 0 : (leadingIcon ? 22 : 24))
            .padding(.trailing, round ? 0 : 24)
            .frame(width: round ? 50 : nil, height: 50)
            .frame(maxWidth: grow ? .infinity : nil)
            .contentShape(Capsule())
            // the dark buttons are solid black: glass alone lightens any tint to a grey
            .background(tone == .dark ? Color.black : Color.clear, in: Capsule())
            .glassEffect(tone == .dark ? .regular.tint(.black).interactive() : .regular.interactive(), in: Capsule())
            .scaleEffect(configuration.isPressed ? 0.96 : 1)
            .animation(.spring(duration: configuration.isPressed ? 0.08 : 0.18), value: configuration.isPressed)
            .opacity(isEnabled ? 1 : 0.45)
    }
}

extension ButtonStyle where Self == PillStyle {
    static var pill: PillStyle { PillStyle() }
    static func pill(_ tone: PillStyle.Tone, round: Bool = false, grow: Bool = false, leadingIcon: Bool = false) -> PillStyle {
        PillStyle(tone: tone, round: round, grow: grow, leadingIcon: leadingIcon)
    }
}

// The kit's small grey capsule (Bordered, Medium): an icon and a short value, like the practice
// timer and a deck's practices and stars.
struct InfoPill<Glyph: View>: View {
    var text: String
    /// the small one, as under the deck's name in practice's top bar
    var small = false
    /// roomier than the timer: the deck's practices and stars badges
    var roomy = false
    @ViewBuilder var icon: (CGFloat) -> Glyph   // given the icon size

    var body: some View {
        HStack(spacing: small ? 3 : 4) {
            icon(small ? 11 : 17)
            Text(text)
                .font(small ? .ui(12) : .bodyText)
                .monospacedDigit()
                .contentTransition(.numericText())
        }
        .foregroundStyle(small ? Palette.ink70 : Palette.ink)
        .padding(.horizontal, roomy ? 10 : (small ? 6 : 16))
        .frame(height: roomy ? 26 : (small ? 20 : 34))
        .background(Palette.pill, in: Capsule())
    }
}

// The practice timer.
struct TimerPill: View {
    var seconds: Int
    var small = false
    var body: some View {
        InfoPill(text: String(format: "%d:%02d", seconds / 60, seconds % 60), small: small) { Icon(name: .stopwatchFill, size: $0) }
            .accessibilityElement(children: .ignore)
            .accessibilityLabel("Time \(seconds / 60) minutes \(seconds % 60) seconds")
    }
}

// Something small that explains itself: a bubble with `tip` when it's tapped, and on iPad and Mac
// when the pointer rests on it.
struct WithTip<Content: View>: View {
    var tip: String
    var label: String
    @ViewBuilder var content: Content
    @State private var showing = false

    var body: some View {
        Button { showing = true } label: { content }
        .buttonStyle(PressStyle())
        .help(tip)
        .popover(isPresented: $showing, arrowEdge: .top) {
            Text(tip)
                .font(.footnote)
                .foregroundStyle(Palette.ink)
                .multilineTextAlignment(.leading)
                .fixedSize(horizontal: false, vertical: true)
                .padding(.horizontal, 14)
                .padding(.vertical, 10)
                .frame(width: 220, alignment: .leading)
                .presentationCompactAdaptation(.popover)
        }
        .accessibilityLabel(label)
        .accessibilityHint(tip)
    }
}

// A deck's stars: five outlined stars that fill one by one, each a whole-deck practice with every
// card right, and a crown that fills with the fifth: mastered. Mastery lasts 30 days, shown by a
// darker bar behind them that shrinks from the right; when it's gone, they all empty again.
struct StarsPill: View {
    var deck: Deck

    var body: some View {
        TimelineView(.periodic(from: .now, by: 60)) { ctx in
            let stars = deck.shownStars(at: ctx.date)
            let left = deck.mastery(at: ctx.date)
            HStack(spacing: 5) {
                ForEach(0..<Deck.starsToMaster, id: \.self) { i in
                    TinyStar(filled: i < stars)
                }
                // a short grey line between the stars and the crown
                Capsule()
                    .fill(Palette.ink35)
                    .frame(width: 1, height: 12)
                    .padding(.horizontal, 1)
                Crown(filled: left != nil)
            }
            .padding(.horizontal, 10)
            .frame(height: 26)
            .background(alignment: .leading) {
                GeometryReader { g in
                    Rectangle()
                        .fill(Color.black.opacity(0.1))
                        .frame(width: g.size.width * (left ?? 0))
                }
            }
            .background(Palette.pill)
            .clipShape(Capsule())
        }
    }
}

private struct TinyStar: View {
    var filled: Bool
    var body: some View {
        ZStack {
            // filled: solid black
            if filled { StarShape().fill(Palette.ink) }
            StarShape().stroke(Palette.ink, style: StrokeStyle(lineWidth: 1, lineJoin: .round))
        }
        .frame(width: 11, height: 11)
    }
}

private struct Crown: View {
    var filled: Bool
    var body: some View {
        ZStack {
            if filled { CrownShape().fill(Palette.ink) }
            CrownShape().stroke(Palette.ink, style: StrokeStyle(lineWidth: 1, lineJoin: .round))
        }
        .frame(width: 13, height: 11)
    }
}

// The rounded star of fig-star-yellow, in its 30.78 box.
struct StarShape: Shape {
    func path(in rect: CGRect) -> Path {
        let sx = rect.width / 30.7771, sy = rect.height / 30.7766
        func p(_ x: CGFloat, _ y: CGFloat) -> CGPoint { CGPoint(x: rect.minX + x * sx, y: rect.minY + y * sy) }
        var path = Path()
        path.move(to: p(18.0039, 2.43621))
        path.addLine(to: p(20.6679, 7.80825))
        path.addCurve(to: p(22.8172, 9.41071), control1: p(21.0312, 8.55606), control2: p(21.9999, 9.27335))
        path.addLine(to: p(27.6458, 10.2196))
        path.addCurve(to: p(29.2351, 15.2253), control1: p(30.7336, 10.7385), control2: p(31.4601, 12.9972))
        path.addLine(to: p(25.4813, 19.0102))
        path.addCurve(to: p(24.6942, 21.7725), control1: p(24.8455, 19.6512), control2: p(24.4974, 20.8873))
        path.addLine(to: p(25.7688, 26.4578))
        path.addCurve(to: p(21.4096, 29.6627), control1: p(26.6165, 30.1663), control2: p(24.6639, 31.6009))
        path.addLine(to: p(16.8838, 26.9614))
        path.addCurve(to: p(13.8868, 26.9614), control1: p(16.0664, 26.473), control2: p(14.7193, 26.473))
        path.addLine(to: p(9.36099, 29.6627))
        path.addCurve(to: p(5.0017, 26.4578), control1: p(6.1218, 31.6009), control2: p(4.15407, 30.1511))
        path.addLine(to: p(6.07639, 21.7725))
        path.addCurve(to: p(5.2893, 19.0102), control1: p(6.27316, 20.8873), control2: p(5.92503, 19.6512))
        path.addLine(to: p(1.53547, 15.2253))
        path.addCurve(to: p(3.12479, 10.2196), control1: p(-0.674446, 12.9972), control2: p(0.0369659, 10.7385))
        path.addLine(to: p(7.9533, 9.41071))
        path.addCurve(to: p(10.0875, 7.80825), control1: p(8.75553, 9.27335), control2: p(9.72426, 8.55606))
        path.addLine(to: p(12.7515, 2.43621))
        path.addCurve(to: p(18.0039, 2.43621), control1: p(14.2046, -0.478736), control2: p(16.5659, -0.478736))
        path.closeSubpath()
        return path
    }
}

// A small crown: a band with three points, the middle one tallest.
struct CrownShape: Shape {
    func path(in rect: CGRect) -> Path {
        let w = rect.width, h = rect.height
        func p(_ x: CGFloat, _ y: CGFloat) -> CGPoint { CGPoint(x: rect.minX + x * w, y: rect.minY + y * h) }
        var path = Path()
        path.move(to: p(0.08, 0.86))
        path.addLine(to: p(0.04, 0.3))
        path.addLine(to: p(0.3, 0.55))
        path.addLine(to: p(0.5, 0.06))
        path.addLine(to: p(0.7, 0.55))
        path.addLine(to: p(0.96, 0.3))
        path.addLine(to: p(0.92, 0.86))
        path.closeSubpath()
        return path
    }
}

// Tiles and cards shrink a touch while pressed.
struct PressStyle: ButtonStyle {
    var scale: CGFloat = 0.96
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .scaleEffect(configuration.isPressed ? scale : 1)
            .animation(.spring(duration: configuration.isPressed ? 0.08 : 0.18), value: configuration.isPressed)
    }
}

// A toolbar button holding a native menu (the account and ••• menus). The toolbar gives it its glass.
struct MenuPill<Content: View>: View {
    var label: String
    var icon: Icon.Name = .more
    @ViewBuilder var content: Content

    var body: some View {
        Menu { content } label: {
            Label { Text(label) } icon: { Icon(name: icon) }
                .labelStyle(.iconOnly)
        }
        .accessibilityLabel(label)
    }
}

// The row of buttons floating at the bottom of a screen.
struct Dock<Content: View>: View {
    @ViewBuilder var content: Content
    var body: some View {
        GlassEffectContainer(spacing: 12) {
            HStack(spacing: 12) { content }
        }
        .padding(.horizontal, 24)
        .padding(.bottom, 30)
        .frame(maxWidth: .infinity)
    }
}

// The kit's page dots: 8pt, the current one in the label colour, the rest at 30%.
struct PageDots: View {
    var count: Int
    var current: Int
    var body: some View {
        HStack(spacing: 8) {
            ForEach(0..<count, id: \.self) { i in
                Circle().fill(Palette.ink).opacity(i == current ? 1 : 0.3).frame(width: 8, height: 8)
            }
        }
        .padding(.horizontal, 12)
        .frame(height: 48)
        .animation(.easeOut(duration: 0.2), value: current)
        .accessibilityElement()
        .accessibilityLabel("Page \(current + 1) of \(count)")
    }
}

// "No decks yet" and friends.
struct EmptyNote: View {
    var title: String
    var text: String
    var body: some View {
        VStack(spacing: 6) {
            Text(title).font(.heading).foregroundStyle(Palette.ink)
            Text(text).font(.small).foregroundStyle(Palette.ink70)
        }
        .multilineTextAlignment(.center)
        .padding(.top, 48)
        .padding(.horizontal, 16)
        .frame(maxWidth: .infinity)
    }
}
