import Flutter
import UIKit

class SceneDelegate: FlutterSceneDelegate {
  /// Ridge starts, perhaps because a widget was tapped.
  override func scene(
    _ scene: UIScene, willConnectTo session: UISceneSession,
    options connectionOptions: UIScene.ConnectionOptions
  ) {
    RidgeLinks.shared.open(connectionOptions.urlContexts)
    super.scene(scene, willConnectTo: session, options: connectionOptions)
  }

  /// A widget was tapped while Ridge was already there.
  override func scene(_ scene: UIScene, openURLContexts URLContexts: Set<UIOpenURLContext>) {
    if !RidgeLinks.shared.open(URLContexts) {
      super.scene(scene, openURLContexts: URLContexts)
    }
  }
}
