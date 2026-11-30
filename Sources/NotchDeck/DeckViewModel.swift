import Combine
import Foundation
import NotchDeckCore

/// Thin observable wrapper so SwiftUI re-renders when the model changes.
final class DeckViewModel: ObservableObject {
    @Published private(set) var tick: UInt64 = 0
    let model: AppModel

    init(model: AppModel) {
        self.model = model
        model.observe { [weak self] in
            DispatchQueue.main.async {
                self?.tick &+= 1
            }
        }
    }
}
