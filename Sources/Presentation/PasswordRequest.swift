import Foundation

struct PasswordRequest: Identifiable {
    let id = UUID()
    let archive: URL
    let retry: Bool
    let submit: (String) -> Void
}
