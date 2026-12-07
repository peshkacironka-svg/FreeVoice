import Foundation
import Supabase

enum SupabaseConfiguration {
    static let client = SupabaseClient(
        supabaseURL: URL(string: "https://ltujnteulfymcwffjsle.supabase.co")!,
        supabaseKey: "sb_publishable_7WsG3Il1Oi_-rXcVyhbHgg_Cpq6qiIe"
    )
}
