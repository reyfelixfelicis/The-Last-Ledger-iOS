import SwiftUI

@main
struct TheLastLedgerApp: App {
    @State private var model = LedgerAppModel()

    var body: some Scene {
        WindowGroup {
            ContentView(model: model)
        }
    }
}
