import SwiftUI

// The design tokens, from the iOS 27 kit in Figma: the light grey screen, system colours and SF Pro.
enum Palette {
    static let bg = Color(hex: 0xE9E9E9)
    static let ink = Color.black
    static let ink70 = Color(.secondaryLabel)        // Labels/Secondary
    static let ink50 = Color(.secondaryLabel)
    static let ink35 = Color(.tertiaryLabel)         // Labels/Tertiary
    static let tile = Color(red: 116 / 255, green: 116 / 255, blue: 128 / 255).opacity(0.08)   // Fills/Quaternary
    /// `tile` laid over `bg`, as one solid colour: the grey box a deck's cards sit in, grown to fill
    /// the screen as practice opens, and practice's background
    static let table = Color(red: 223.64 / 255, green: 223.64 / 255, blue: 224.6 / 255)
    static let pill = Color(red: 118 / 255, green: 118 / 255, blue: 128 / 255).opacity(0.12)   // Fills/Tertiary
    static let surface = Color(hex: 0xF2F2F7)        // sheets and menus (Backgrounds/Secondary)
    static let field = Color.black.opacity(0.05)     // text fields, swatches, the preview
    static let fieldBorder = Color.black.opacity(0.1)
    static let divider = Color.black.opacity(0.08)
    static let icon = Color(hex: 0x141B34)           // the icons' stroke colour in Figma ("Dark")
    static let onDark = Color.white                  // words and icons on the dark buttons
    static let danger = Color(hex: 0xB3261E)
}

// A card theme, from the "Section 3" frame in Figma: a pattern around the edge of the card, and a
// panel in the middle with the words. A deck keeps its theme's id in `cardStyle`.
struct CardTheme: Identifiable, Hashable {
    let id: String
    let name: String
    let image: String          // the pattern, in the asset catalog
    let panel: UInt32          // the panel's colour
    let ink: UInt32            // the words' colour
    var inkLarge: UInt32? = nil   // the words on the big practice card, when different
    var capsule = false        // a rounded-end panel instead of a rounded rectangle
    var ring: UInt32? = nil    // a line around the panel
    var ringWidth: CGFloat = 0

    static let leaves = CardTheme(id: "leaves", name: "Leaves", image: "fig-leaves", panel: 0x1D2107, ink: 0x7EA2DB, inkLarge: 0x9FB8ED)
    static let all: [CardTheme] = [
        leaves,
        CardTheme(id: "animal", name: "Safari", image: "theme-animal", panel: 0xD2C09C, ink: 0x3F1D0C),
        CardTheme(id: "snake", name: "Snakeskin", image: "theme-snake", panel: 0x16130E, ink: 0xD2C09C),
        CardTheme(id: "swirl", name: "Swirls", image: "theme-swirl", panel: 0x5C0804, ink: 0xEFD8BF, capsule: true),
        CardTheme(id: "deco", name: "Deco", image: "theme-deco", panel: 0x371D19, ink: 0xC9AA7D),
        CardTheme(id: "diamond", name: "Harlequin", image: "theme-diamond", panel: 0x1D1D1D, ink: 0xEFECDB),
        CardTheme(id: "stars", name: "Tiles", image: "theme-stars", panel: 0xDDD9D0, ink: 0x222222, capsule: true),
        CardTheme(id: "pink", name: "Rose", image: "theme-pink", panel: 0xB98D87, ink: 0x5E0202),
        CardTheme(id: "lines", name: "Contours", image: "theme-lines", panel: 0x100E0F, ink: 0xE2DFCE, ring: 0x3A3839, ringWidth: 2),
        CardTheme(id: "scribble", name: "Scribble", image: "theme-scribble", panel: 0x191919, ink: 0xE2DFCE, ring: 0xE2DFCE, ringWidth: 5),
        CardTheme(id: "plaid", name: "Tartan", image: "theme-plaid", panel: 0xE5D9CD, ink: 0x43080E),
        CardTheme(id: "green", name: "Moss", image: "theme-green", panel: 0x3A5430, ink: 0xA4AA66),
    ]
    static func of(_ id: String?) -> CardTheme { all.first { $0.id == id } ?? leaves }
}

// How a deck's cards are drawn, from its theme.
struct CardLook {
    let art: String
    let panel: Color, panelInk: Color, panelInkLarge: Color
    let capsule: Bool
    let ring: Color?, ringWidth: CGFloat

    init(_ t: CardTheme) {
        art = t.image
        panel = Color(hex: t.panel)
        panelInk = Color(hex: t.ink)
        panelInkLarge = Color(hex: t.inkLarge ?? t.ink)
        capsule = t.capsule
        ring = t.ring.map { Color(hex: $0) }
        ringWidth = t.ringWidth
    }

    static let leaves = CardLook(.leaves)
    static func of(_ deck: Deck?) -> CardLook { CardLook(CardTheme.of(deck?.cardStyle)) }
}

enum Radius {
    static let sm: CGFloat = 10, md: CGFloat = 14, lg: CGFloat = 20, xl: CGFloat = 32
}

extension Font {
    /// SF Pro at a size and weight (the kit's type styles are all SF Pro).
    static func ui(_ size: CGFloat, _ weight: Font.Weight = .regular) -> Font { .system(size: size, weight: weight) }

    // one type scale for the whole app, named after the iOS text styles in Figma
    static let display = ui(34, .bold)         // Large Title / Emphasized
    static let title1 = ui(28, .bold)          // Title 1 / Emphasized
    static let cardTitle = ui(20, .semibold)   // Title 3 / Emphasized: a card's question
    static let heading = ui(17, .semibold)     // Headline
    static let lead = ui(17)                   // Body
    static let bodyText = ui(17)
    static let button = ui(17)
    static let label = ui(15, .semibold)       // Subheadline / Emphasized
    static let small = ui(15)                  // Subheadline
    static let footnote = ui(13, .semibold)    // Footnote / Emphasized
    static let caption = ui(11)                // Caption 2
}

extension Color {
    init(hex: UInt32) {
        self.init(.sRGB, red: Double((hex >> 16) & 0xFF) / 255, green: Double((hex >> 8) & 0xFF) / 255, blue: Double(hex & 0xFF) / 255)
    }
}

extension View {
    /// The soft glow around the cards (0 0 12 black 25%).
    func cardShadow(_ scale: CGFloat = 1) -> some View {
        self.shadow(color: .black.opacity(0.25), radius: 6 * scale)
    }
}
