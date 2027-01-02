import SwiftUI

@main
struct NCRBillionaireApp: App {
    @StateObject private var model = MembershipModel()
    @StateObject private var checkout = RazorpayCoordinator()

    var body: some Scene {
        WindowGroup {
            RootView()
                .environmentObject(model)
                .environmentObject(checkout)
                .preferredColorScheme(.dark)
                .task { await model.refreshSession() }
        }
    }
}
