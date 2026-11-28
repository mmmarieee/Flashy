import Foundation

// Your Supabase project's address and publishable key.
// Find them in Supabase → Project Settings → API (or Connect → App Frameworks).
//
// The publishable (anon) key is meant to live inside apps: Row Level Security in
// supabase/migrations/ is what keeps each account's cards private. It's fine to commit it.
// Never put the service_role / secret key here.
enum Config {
    static let supabaseURL = URL(string: "https://iiueepgtcjvczeerzglu.supabase.co")!
    static let supabaseKey = "sb_publishable_LtTlN6KfMEAQZ8n7N_Gdwg_ffLvaN9L"

    static var isConfigured: Bool { !supabaseURL.absoluteString.contains("YOUR-") && !supabaseKey.hasPrefix("YOUR-") }
}
