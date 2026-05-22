import SwiftUI
import Combine

/// Top-level navigation state. Raycast-style: a single search field with
/// a push/pop stack of views below it.
enum Route: Equatable {
    case root              // mixed: apps + commands
    case clipboard
}

@MainActor
final class AppRouter: ObservableObject {
    @Published var path: [Route] = []
    @Published var query: String = ""

    /// Each screen sets this so ⌘K knows what to show.
    @Published var currentActions: [Action] = []
    @Published var showActionPanel: Bool = false

    var current: Route { path.last ?? .root }

    func push(_ r: Route) {
        path.append(r)
        query = ""
        showActionPanel = false
    }

    func pop() {
        if !path.isEmpty { path.removeLast() }
        query = ""
        showActionPanel = false
    }

    func reset() {
        path.removeAll()
        query = ""
        showActionPanel = false
    }

    func toggleActionPanel() {
        if currentActions.isEmpty { return }
        showActionPanel.toggle()
    }
}
