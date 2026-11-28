# Flashcards for iPhone and iPad

The native version of the flashcards app, in SwiftUI. Same decks, cards and practice as the web app, with an account and your cards saved in Supabase.

## First run

1. **Set up the database.** The schema lives in `supabase/migrations/`. With the [Supabase CLI](https://supabase.com/docs/guides/local-development/cli/getting-started), run `supabase login`, `supabase link --project-ref <your-project-ref>` and `supabase db push`. This creates the profiles (users), decks and cards tables and the privacy rules (each account only sees its own cards). To change the database later, add a new file with `supabase migration new <name>` and push it, rather than editing tables in the dashboard.
2. **Turn sign-in codes on.** In Supabase:
   - go to **Authentication → Sign In / Providers** and check that **Email** is on;
   - go to **Authentication → Emails → Magic Link** and put `{{ .Token }}` in the message, e.g. `Your Flashcards code is {{ .Token }}`. The app signs you in with that 6-digit code.
3. **Connect the app.** Open `Flashcards/App/Config.swift` and paste your project URL and publishable key. Both are under **Project Settings → API** in Supabase.
4. **Open it in Xcode.** Double-click `Flashcards.xcodeproj`. Xcode downloads the Supabase package the first time, which takes a minute.
5. **Sign the app.** Click the blue Flashcards project in the left sidebar → **Signing & Capabilities** → **Team**: choose your Apple ID ("Personal Team"). If Xcode says the bundle identifier is taken, change `com.mmmarieee.flashcards` to something else that's yours.
6. **Run it.** Choose an iPhone simulator at the top and press ▶. To put it on your own phone, plug the phone in, choose it at the top and press ▶. The first time, on the phone, go to **Settings → General → VPN & Device Management** and trust your developer profile. You may also need to turn on **Settings → Privacy & Security → Developer Mode**.

With a free Apple account, the app stops opening after 7 days. Press ▶ again to renew it. Your cards are safe in Supabase either way.

## Bringing your cards over from the web app

1. In the web app, tap the ••• menu on the home screen, then **Back up**. Save the file to iCloud Drive or AirDrop it to your phone.
2. In the native app, tap the ••• menu on the home screen, then **Import a backup from the web app**. Decks and cards are added to your account (emoji and photo covers are left out).

## Where things are

- `App/`: starting the app, `Config.swift` (your Supabase keys)
- `Data/`: models, the store that saves to Supabase, sign-in, reading backups, lists and tables
- `Design/`: colours and type, the pill buttons, card stacks and piles, fields, toasts, the background
- `Screens/`: sign in, home, a deck, the add/edit sheets, the deck editor and practice
- `Resources/`: Besley (cut into Regular, Medium and SemiBold), the paintings, icons and the app icon

## What's different from the web app

- **An account and Supabase replace "saved on this phone only".** The backup reminder and Add to Home Screen note are gone.
- **No emoji or photo covers, and no paper texture.** A deck has its card stack and, if you like, a painting behind it.
- **Opening screens:** a deck's card stack zooms open into its screen, using iOS's zoom transition. Practice zooms out of the deck's cards. The web app's "cards gather into a pile" animation isn't rebuilt yet.
- **Menus and "Delete?" questions** use the native iOS menu and confirmation sheet.
- **Thrown cards** land on top of their pile rather than sliding underneath.
- **Added:** haptics when you turn and throw a card, and keyboard shortcuts on iPad: space turns the card, ← forgot, → knew.
- **On a Mac with Apple silicon,** the iPad version runs as is ("Designed for iPad").
