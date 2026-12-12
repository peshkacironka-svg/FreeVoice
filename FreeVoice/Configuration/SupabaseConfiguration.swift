import Foundation
import Supabase

enum SupabaseConfiguration {
    // FreeVoice production Supabase project. This is the project's public
    // publishable key; never replace it with a service-role/secret key.
    static let client = SupabaseClient(
        supabaseURL: URL(string: "https://sbkzsnehlrvioirgjojr.supabase.co")!,
        supabaseKey: "sb_publishable_l92ohIEzPLYtHuRG-q28gw_nl6a1UkE"
    )
}
