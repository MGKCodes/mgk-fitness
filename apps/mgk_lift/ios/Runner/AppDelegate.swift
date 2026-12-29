import Flutter
import UIKit
import UserNotifications

@main
@objc class AppDelegate: FlutterAppDelegate, FlutterImplicitEngineDelegate {
  override func application(
    _ application: UIApplication,
    didFinishLaunchingWithOptions launchOptions: [UIApplication.LaunchOptionsKey: Any]?
  ) -> Bool {
    // flutter_local_notifications (the rest-over alert) routes notification
    // callbacks through the app delegate; this is its documented setup line.
    UNUserNotificationCenter.current().delegate = self as? UNUserNotificationCenterDelegate
    return super.application(application, didFinishLaunchingWithOptions: launchOptions)
  }

  func didInitializeImplicitFlutterEngine(_ engineBridge: FlutterImplicitEngineBridge) {
    GeneratedPluginRegistrant.register(with: engineBridge.pluginRegistry)
    // Heart rate and calories beside a session. See WorkoutChannel.swift.
    if let registrar = engineBridge.pluginRegistry.registrar(forPlugin: "WorkoutChannel") {
      WorkoutChannel.register(with: registrar.messenger(), configuration: .lift)
    }
  }
}
