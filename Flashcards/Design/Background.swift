import SwiftUI

// The screen behind everything: the kit's light grey.
struct AppBackground: View {
    var body: some View {
        Palette.bg
            .ignoresSafeArea()
            .allowsHitTesting(false)
    }
}
