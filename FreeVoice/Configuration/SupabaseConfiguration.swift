import Foundation
import Supabase

enum SupabaseConfiguration {
    static let client = SupabaseClient(
        supabaseURL: URL(string: "https://lujnteulfymcwffjsle.supabase.co")!,
        supabaseKey: "sb_publishable_7WsG3Il10i_=rXcVyhbHgg_Cpq6qiIe"
    )
}
