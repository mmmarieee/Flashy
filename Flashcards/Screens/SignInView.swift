import SwiftUI

// Sign in with your email and password, or create an account the first time.
struct SignInView: View {
    @Environment(AccountModel.self) private var account
    @State private var creating = false
    @State private var email = ""
    @State private var password = ""
    @State private var busy = false
    @State private var error: String?
    @State private var note: String?
    @FocusState private var emailFocus: Bool
    @FocusState private var passwordFocus: Bool

    private var canSubmit: Bool { email.contains("@") && password.count >= 6 && !busy }

    var body: some View {
        Form {
            Section {
                VStack(alignment: .leading, spacing: 12) {
                    Text("Flashcards").font(.display)
                    Text(!Config.isConfigured
                         ? "Almost there: add your Supabase address and publishable key in Config.swift, then run the app again."
                         : creating ? "Make an account to keep your cards on all your devices." : "Sign in to see your decks.")
                        .font(.lead).foregroundStyle(Palette.ink70)
                }
                .listRowBackground(Color.clear)
                .listRowInsets(EdgeInsets(top: 0, leading: 4, bottom: 8, trailing: 4))
            }

            if Config.isConfigured {
                Section {
                    TextField("Email", text: $email, prompt: Text("you@example.com"))
                        .keyboardType(.emailAddress)
                        .textContentType(.emailAddress)
                        .textInputAutocapitalization(.never)
                        .autocorrectionDisabled()
                        .submitLabel(.next)
                        .focused($emailFocus)
                        .onSubmit { passwordFocus = true }
                    SecureField("Password", text: $password, prompt: Text(creating ? "Password (6 or more characters)" : "Password"))
                        .textContentType(creating ? .newPassword : .password)
                        .submitLabel(.go)
                        .focused($passwordFocus)
                        .onSubmit { Task { await submit() } }
                } footer: {
                    if let error { Text(error).foregroundStyle(Palette.danger) }
                    else if let note { Text(note) }
                }

                Section {
                    VStack(spacing: 12) {
                        Button { Task { await submit() } } label: {
                            Text(busy ? "One moment…" : (creating ? "Create account" : "Sign in"))
                        }
                        .buttonStyle(.pill(.dark, grow: true))
                        .disabled(!canSubmit)
                        Button(creating ? "I already have an account" : "Create an account") {
                            withAnimation(.smooth) { creating.toggle(); error = nil; note = nil }
                        }
                        .buttonStyle(.pill(.light, grow: true))
                    }
                    .listRowBackground(Color.clear)
                    .listRowInsets(EdgeInsets())
                }
            }
        }
        .scrollContentBackground(.hidden)
        .background(AppBackground())
        .contentMargins(.top, 120, for: .scrollContent)
        .frame(maxWidth: 480)
        .frame(maxWidth: .infinity)
        .onAppear { emailFocus = Config.isConfigured }
    }

    private func submit() async {
        guard canSubmit else { return }
        let address = email.trimmingCharacters(in: .whitespaces).lowercased()
        busy = true; error = nil; note = nil
        defer { busy = false }
        do {
            if creating {
                let signedIn = try await account.signUp(email: address, password: password)
                if !signedIn {
                    note = "Check your email to confirm your account, then sign in. (To skip this, turn off Confirm email in Supabase.)"
                    creating = false
                }
            } else {
                try await account.signIn(email: address, password: password)
            }
        } catch {
            let text = String(describing: error).lowercased()
            if text.contains("already") {
                self.error = "There’s already an account with this email. Sign in instead."
            } else if text.contains("not confirmed") {
                self.error = "Confirm your email first (check your inbox), then sign in."
            } else if text.contains("invalid") || text.contains("credentials") {
                self.error = "That email and password don’t match."
            } else if text.contains("password") {
                self.error = "Try a longer password: at least 6 characters."
            } else {
                self.error = "Couldn’t \(creating ? "create the account" : "sign in"). Check your connection and try again."
            }
        }
    }
}
