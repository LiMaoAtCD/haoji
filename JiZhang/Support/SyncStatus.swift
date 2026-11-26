import SwiftUI
import Combine

@MainActor
final class SyncStatus: ObservableObject {
    enum Mode {
        case cloud
        case local
    }

    static let shared = SyncStatus()

    @Published private(set) var mode: Mode = .local

    func configure(cloudEnabled: Bool) {
        mode = cloudEnabled ? .cloud : .local
    }
}
