import SwiftUI

// The screen behind everything: the kit's light grey.
struct AppBackground: View {
    var body: some View {
        Palette.bg
            .ignoresSafeArea()
            .allowsHitTesting(false)
    }
}

// Practice's screen: the deck's grey card box, grown to fill it.
struct TableBackground: View {
    var body: some View {
        Palette.table
            .ignoresSafeArea()
            .allowsHitTesting(false)
    }
}
