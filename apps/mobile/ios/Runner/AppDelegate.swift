import Flutter
import UIKit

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
    registerShare(engineBridge)
  }

  /// Share sheet used to send a list as plain text.
  private func registerShare(_ engineBridge: FlutterImplicitEngineBridge) {
    guard let messenger = engineBridge.pluginRegistry.registrar(forPlugin: "LifeHubShare")?.messenger()
    else { return }
    let channel = FlutterMethodChannel(name: "lifehub/share", binaryMessenger: messenger)
    channel.setMethodCallHandler { call, result in
      guard call.method == "shareText" else {
        result(FlutterMethodNotImplemented)
        return
      }
      let args = call.arguments as? [String: Any]
      guard let text = args?["text"] as? String,
        !text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
      else {
        result(false)
        return
      }
      let scene = UIApplication.shared.connectedScenes.compactMap { $0 as? UIWindowScene }.first
      var top = scene?.windows.first(where: { $0.isKeyWindow })?.rootViewController
      while let next = top?.presentedViewController { top = next }
      guard let presenter = top else {
        result(false)
        return
      }
      let sheet = UIActivityViewController(activityItems: [text], applicationActivities: nil)
      if let subject = args?["subject"] as? String, !subject.isEmpty {
        sheet.setValue(subject, forKey: "subject")
      }
      sheet.popoverPresentationController?.sourceView = presenter.view
      presenter.present(sheet, animated: true)
      result(true)
    }
  }
}
