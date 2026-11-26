import SwiftUI
import Supabase
import CoreText

let supabase = SupabaseClient(supabaseURL: Config.supabaseURL, supabaseKey: Config.supabaseKey)

@main
struct FlashcardsApp: App {
    @State private var account = AccountModel()
    @State private var toaster = Toaster()

    init() { Fonts.register() }

    var body: some Scene {
        WindowGroup {
            RootView()
                .environment(account)
                .environment(toaster)
                .task { await account.start() }
        }
    }
}

// Signed in: the app. Signed out: the sign-in screen. Starting up: just the paper.
struct RootView: View {
    @Environment(AccountModel.self) private var account
    @Environment(Toaster.self) private var toaster
    @State private var store: Store?

    var body: some View {
        ZStack {
            switch account.phase {
            case .starting:
                AppBackground()
            case .signedOut:
                SignInView()
                    .transition(.opacity)
            case .signedIn(let userId):
                if let store, store.userId == userId {
                    MainView()
                        .environment(store)
                        .transition(.opacity)
                } else {
                    AppBackground()
                        .onAppear { store = Store(userId: userId, toaster: toaster) }
                }
            }
        }
        .animation(.smooth(duration: 0.3), value: account.phase)
        .overlay(alignment: .bottom) { ToastView() }
        .font(.small)
        .foregroundStyle(Palette.ink)
    }
}

enum Fonts {
    // Besley, cut into the three weights the app uses (the web app used the variable font)
    static func register() {
        for name in ["Besley-Regular", "Besley-Medium", "Besley-SemiBold"] {
            if let url = Bundle.main.url(forResource: name, withExtension: "ttf") {
                CTFontManagerRegisterFontsForURL(url as CFURL, .process, nil)
            }
        }
    }
}
