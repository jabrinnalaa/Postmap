import UIKit
import Flutter
import GoogleMaps // 👈 ADD THIS IMPORT

@main
@objc class AppDelegate: FlutterAppDelegate {
  override func application(
    _ application: UIApplication,
    didFinishLaunchingWithOptions launchOptions: [UIApplication.LaunchOptionsKey: Any]?
  ) -> Bool {
    // 👇 ADD THIS LINE (use your iOS API key)
    GMSServices.provideAPIKey("AIzaSyCDxqaPthQTobJGatrAPPv0Ha-FrQeMMNs")

    GeneratedPluginRegistrant.register(with: self)
    return super.application(application, didFinishLaunchingWithOptions: launchOptions)
  }
}