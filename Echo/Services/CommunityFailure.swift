import Foundation

enum CommunityFailure: LocalizedError {
    case unavailable, response, notConnected
    var errorDescription: String? {
        switch self {
        case .unavailable: "Usługa jest chwilowo niedostępna. Spróbuj ponownie później."
        case .response: "Nie udało się odczytać danych. Spróbuj ponownie."
        case .notConnected: "Połącz się ponownie, aby korzystać z okolicy."
        }
    }
}
