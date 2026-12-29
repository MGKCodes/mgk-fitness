import Flutter
import Foundation

/// What Flutter's generated registrant calls, and nothing more.
///
/// It cannot know which app it is in, so it opens no channel. Each app's
/// `AppDelegate` does that, with `WorkoutChannel.register(with:configuration:)`.
public class MgkHealthPlugin: NSObject, FlutterPlugin {
  public static func register(with registrar: FlutterPluginRegistrar) {}
}
