import Foundation
import ProstoTokBackend

enum ProstoTokAppEnvironment {
    static let configuration: SupabaseConfiguration? = {
        guard let url = Bundle.main.object(forInfoDictionaryKey: "SUPABASE_URL") as? String,
              let key = Bundle.main.object(forInfoDictionaryKey: "SUPABASE_PUBLISHABLE_KEY") as? String else {
            return nil
        }
        return SupabaseConfiguration(projectURL: url, anonKey: key)
    }()

    static let backend: ProstoTokBackend? = configuration.map {
        ProstoTokBackend(configuration: $0)
    }
}
