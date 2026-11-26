import SwiftUI
import UniformTypeIdentifiers

// Adding or editing a card, in a native sheet. When adding, Next keeps the sheet open for the next card
// and the check adds the card and closes it.
struct CardSheet: View {
    let deckId: UUID
    let card: Card?

    @Environment(Store.self) private var store
    @Environment(Toaster.self) private var toaster
    @Environment(\.dismiss) private var dismiss
    @State private var front = ""
    @State private var back = ""
    @State private var confirmDelete = false
    @State private var saved = 0
    @FocusState private var focus: Side?
    private enum Side { case front, back }

    private var ready: Bool {
        !front.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty && !back.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
    }

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    // the card as it will look, in the deck's theme, updating as you type
                    CardPairPreview(front: front.isEmpty ? "Question" : front,
                                    back: back.isEmpty ? "Answer" : back,
                                    look: CardLook.of(store.deck(deckId)))
                        .listRowBackground(Color.clear)
                        .listRowInsets(EdgeInsets())
                }
                Section("Front") {
                    TextField("Question", text: $front, axis: .vertical)
                        .lineLimit(2...6)
                        .focused($focus, equals: .front)
                }
                Section("Back") {
                    TextField("Answer", text: $back, axis: .vertical)
                        .lineLimit(3...10)
                        .focused($focus, equals: .back)
                }
                if card != nil {
                    Section {
                        Button("Delete Card", role: .destructive) { confirmDelete = true }
                    }
                }
            }
            .navigationTitle(card == nil ? "Add Card" : "Edit Card")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Cancel", role: .cancel) { dismiss() }
                }
                if card == nil {
                    // add this card and stay for the next one
                    ToolbarItem(placement: .primaryAction) {
                        Button("Next") { save(close: false) }.disabled(!ready)
                    }
                    ToolbarSpacer(.fixed, placement: .primaryAction)
                }
                ToolbarItem(placement: .confirmationAction) {
                    // add (or save) and close; after a few Nexts with empty fields it just closes
                    Button(role: .confirm) { save(close: true) } label: {
                        Label(card == nil ? "Add and close" : "Save", systemImage: "checkmark")
                    }
                    .disabled(!ready && !(card == nil && saved > 0 && front.isEmpty && back.isEmpty))
                }
            }
            .confirmationDialog("Delete this card?", isPresented: $confirmDelete, titleVisibility: .visible) {
                Button("Delete", role: .destructive) {
                    if let card { store.deleteCard(card.id) }
                    dismiss()
                    toaster.show("Card deleted")
                }
            } message: { Text("It can’t be brought back.") }
        }
        .sensoryFeedback(.success, trigger: saved)
        .onAppear {
            front = card?.front ?? ""
            back = card?.back ?? ""
            if card == nil { focus = .front }
        }
    }

    private func save(close: Bool) {
        let f = front.trimmingCharacters(in: .whitespacesAndNewlines)
        let b = back.trimmingCharacters(in: .whitespacesAndNewlines)
        if close, card == nil, f.isEmpty, b.isEmpty, saved > 0 { dismiss(); return }
        if f.isEmpty { focus = .front; return }
        if b.isEmpty { focus = .back; return }
        if let card {
            store.updateCard(card.id, front: f, back: b)
            dismiss()
        } else {
            store.addCards(to: deckId, [(front: f, back: b)])
            saved += 1
            toaster.show("Card added")
            if close { dismiss(); return }
            front = ""; back = ""
            focus = .front
        }
    }
}

// Pasting a whole list of cards at once.
struct PasteSheet: View {
    let deckId: UUID
    @Environment(Store.self) private var store
    @Environment(Toaster.self) private var toaster
    @Environment(\.dismiss) private var dismiss
    @State private var text = ""
    @FocusState private var focus: Bool

    var body: some View {
        let found = ListParser.parse(text)
        NavigationStack {
            Form {
                Section {
                    TextField("hola | hello", text: $text, axis: .vertical)
                        .lineLimit(8...20)
                        .focused($focus)
                        .autocorrectionDisabled()
                } header: {
                    Text("One card per line")
                } footer: {
                    Text("Split the front and back with a tab, a | or a dash with spaces around it. Lists from Quizlet or Anki work as they are.\n\n"
                         + (found.cards.isEmpty ? "No cards found yet." : "\(found.cards.count.counted("card")) found.")
                         + (found.skipped > 0 ? " \(found.skipped.counted("line")) skipped, no separator." : ""))
                }
            }
            .navigationTitle("Paste a List")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Cancel", role: .cancel) { dismiss() }
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button(found.cards.isEmpty ? "Add" : "Add \(found.cards.count)", role: .confirm) {
                        store.addCards(to: deckId, found.cards)
                        dismiss()
                        toaster.show("Added \(found.cards.count.counted("card"))")
                    }
                    .disabled(found.cards.isEmpty)
                }
            }
        }
        .onAppear { focus = true }
    }
}

// Cards found in a table file, before they're added.
struct TableSheet: View {
    static let types: [UTType] = [.commaSeparatedText, .tabSeparatedText, .plainText, .spreadsheet,
                                  UTType(filenameExtension: "xlsx") ?? .data]
    let deckId: UUID
    let found: FoundTable
    @Environment(Store.self) private var store
    @Environment(Toaster.self) private var toaster
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    ForEach(Array(found.cards.prefix(8).enumerated()), id: \.offset) { _, c in
                        LabeledContent {
                            Text(c.back).lineLimit(2)
                        } label: {
                            Text(c.front).lineLimit(2)
                        }
                    }
                } header: {
                    Text("\(found.cards.count.counted("card")) in \(found.file)")
                } footer: {
                    Text((found.cards.count > 8 ? "And \(found.cards.count - 8) more. " : "")
                         + "The left column is the front, the right column the back."
                         + (found.skipped > 0 ? " \(found.skipped.counted("row")) skipped: one side was empty." : ""))
                }
            }
            .navigationTitle("Upload a Table")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Cancel", role: .cancel) { dismiss() }
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Add \(found.cards.count)", role: .confirm) {
                        store.addCards(to: deckId, found.cards.map { (front: $0.front, back: $0.back) })
                        dismiss()
                        toaster.show("Added \(found.cards.count.counted("card"))")
                    }
                }
            }
        }
    }
}
