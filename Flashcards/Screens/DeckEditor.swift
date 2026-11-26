import SwiftUI

// Adding or editing a deck, in a native sheet: its name, a preview of its cards, and its card theme.
struct DeckEditor: View {
    let deck: Deck?
    var onCreate: ((UUID) -> Void)? = nil

    @Environment(Store.self) private var store
    @Environment(\.dismiss) private var dismiss
    @State private var name = ""
    @State private var theme = CardTheme.leaves.id
    @FocusState private var nameFocus: Bool

    private var trimmed: String { name.trimmingCharacters(in: .whitespacesAndNewlines) }

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    TextField("Name", text: $name)
                        .focused($nameFocus)
                        .submitLabel(.done)
                        .onSubmit(save)
                        .onChange(of: name) { _, new in if new.count > 60 { name = String(new.prefix(60)) } }
                }

                Section {
                    preview
                        .listRowBackground(Color.clear)
                        .listRowInsets(EdgeInsets())
                }

                Section {
                    Picker("Card theme", selection: $theme) {
                        ForEach(CardTheme.all) { t in
                            Label {
                                Text(t.name)
                            } icon: {
                                ThemeSwatch(theme: t)
                            }
                            .tag(t.id)
                        }
                    }
                    .pickerStyle(.navigationLink)
                }
            }
            .navigationTitle(deck == nil ? "New Deck" : "Edit Deck")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Cancel", role: .cancel) { dismiss() }
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button(deck == nil ? "Create" : "Save", role: .confirm, action: save)
                        .disabled(trimmed.isEmpty)
                }
            }
        }
        .onAppear(perform: fill)
    }

    // the deck's front and back, as they look in practice
    private var preview: some View {
        let sample = deck.flatMap { store.cards(of: $0.id).first }
        let look = CardLook(CardTheme.of(theme))
        return CardPairPreview(front: sample?.front ?? "What is this?",
                               back: sample?.back ?? "This is the back of the flashcard", look: look)
            .animation(.easeInOut(duration: 0.25), value: theme)
    }

    private func fill() {
        if let deck {
            name = deck.name
            theme = CardTheme.of(deck.cardStyle).id
        } else {
            nameFocus = true
        }
    }

    private func save() {
        guard !trimmed.isEmpty else { nameFocus = true; return }
        let draft = Store.DeckDraft(name: trimmed, cardStyle: theme)
        if let deck {
            store.updateDeck(deck.id, with: draft)
            dismiss()
        } else {
            let id = store.createDeck(draft)
            dismiss()
            onCreate?(id)
        }
    }
}

// A theme's pattern in a little rounded square, for the theme picker.
struct ThemeSwatch: View {
    var theme: CardTheme
    var body: some View {
        Image(theme.image)
            .resizable()
            .scaledToFill()
            .frame(width: 28, height: 28)
            .clipShape(RoundedRectangle(cornerRadius: 7, style: .continuous))
            .overlay(RoundedRectangle(cornerRadius: 7, style: .continuous).strokeBorder(Color.black.opacity(0.1), lineWidth: 0.5))
    }
}
