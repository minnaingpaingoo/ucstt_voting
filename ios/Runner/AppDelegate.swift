import Flutter
import UIKit
import GoogleSignIn   // Required for Google Sign-In URL handling on iOS

@main
@objc class AppDelegate: FlutterAppDelegate {
  override func application(
    _ application: UIApplication,
    didFinishLaunchingWithOptions launchOptions: [UIApplication.LaunchOptionsKey: Any]?
  ) -> Bool {
    // flutter_plugins registers all native Flutter plugins
    GeneratedPluginRegistrant.register(with: self)
    // firebase_core automatically calls FirebaseApp.configure() — do NOT add it manually here
    return super.application(application, didFinishLaunchingWithOptions: launchOptions)
  }

  // Required for Google Sign-In redirect back to the app after browser login
  override func application(
    _ app: UIApplication,
    open url: URL,
    options: [UIApplication.OpenURLOptionsKey: Any] = [:]
  ) -> Bool {
    return GIDSignIn.sharedInstance.handle(url)
  }
}
