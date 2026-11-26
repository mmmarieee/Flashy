import SwiftUI

// Icons: Hugeicons (stroke, rounded), the library on the kit's Icons page, all on the same 24pt grid
// with a 1.5 stroke, drawn in the label colour and at one size in buttons and toolbars.
struct Icon: View {
    enum Name: String {
        case arrowBack = "hi-back", more = "hi-more", person = "hi-user", plus = "hi-plus",
             play = "hi-play", close = "hi-close", stopwatch = "hi-stopwatch", redo = "hi-redo"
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

// The kit's small grey capsule (Bordered, Medium): the practice timer.
struct TimerPill: View {
    var seconds: Int
    var body: some View {
        HStack(spacing: 4) {
            Icon(name: .stopwatch, size: 17)
            Text(String(format: "%d:%02d", seconds / 60, seconds % 60))
                .font(.bodyText)
                .monospacedDigit()
                .contentTransition(.numericText())
        }
        .foregroundStyle(Palette.ink)
        .padding(.horizontal, 16)
        .frame(height: 34)
        .background(Palette.pill, in: Capsule())
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("Time \(seconds / 60) minutes \(seconds % 60) seconds")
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
