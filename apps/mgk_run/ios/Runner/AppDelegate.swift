import Flutter
import UIKit
import mgk_health

@main
@objc class AppDelegate: FlutterAppDelegate, FlutterImplicitEngineDelegate {
  override func application(
    _ application: UIApplication,
    didFinishLaunchingWithOptions launchOptions: [UIApplication.LaunchOptionsKey: Any]?
  ) -> Bool {
    return super.application(application, didFinishLaunchingWithOptions: launchOptions)
  }

  func didInitializeImplicitFlutterEngine(_ engineBridge: FlutterImplicitEngineBridge) {
    GeneratedPluginRegistrant.register(with: engineBridge.pluginRegistry)
    // The run's figures on the lock screen: the app's own channel, since no
    // plugin is involved. See LiveRunChannel.swift.
    if let registrar = engineBridge.pluginRegistry.registrar(forPlugin: "LiveRunChannel") {
      LiveRunChannel.register(with: registrar.messenger())
    }
    // Heart rate and calories beside a run. The Swift is in packages/mgk_health,
    // whose own plugin class opens no channel, so it is opened here.
    if let registrar = engineBridge.pluginRegistry.registrar(forPlugin: "WorkoutChannel") {
      WorkoutChannel.register(with: registrar.messenger(), configuration: .run)
    }
  }
}
