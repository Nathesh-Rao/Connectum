import SwiftUI

@main
struct Connectum_ClipApp: App {
  @StateObject private var model = ClipInviteModel()

  var body: some Scene {
    WindowGroup {
      ContentView(model: model)
        .preferredColorScheme(.light)
        .onAppear { model.waitForInvocation() }
        .onContinueUserActivity(NSUserActivityTypeBrowsingWeb) { activity in
          model.receive(activity)
        }
    }
  }
}
