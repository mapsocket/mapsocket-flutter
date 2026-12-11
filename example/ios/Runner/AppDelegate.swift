import Flutter
import UIKit
import mapsocket_flutter

@main
@objc class AppDelegate: FlutterAppDelegate, FlutterImplicitEngineDelegate {
  override func application(
    _ application: UIApplication,
    didFinishLaunchingWithOptions launchOptions: [UIApplication.LaunchOptionsKey: Any]?
  ) -> Bool {
    // When iOS relaunches the app in the background for a location event, Flutter may not start; this resumes
    // MapSocket tracking with the settings from the last MapSocket.initialize call in Dart.
    MapSocketFlutterPlugin.restoreTracking()
    return super.application(application, didFinishLaunchingWithOptions: launchOptions)
  }

  func didInitializeImplicitFlutterEngine(_ engineBridge: FlutterImplicitEngineBridge) {
    GeneratedPluginRegistrant.register(with: engineBridge.pluginRegistry)
  }
}
