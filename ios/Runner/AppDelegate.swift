import AppTrackingTransparency
import FBSDKCoreKit
import Flutter
import StoreKit
import UIKit

@main
@objc class AppDelegate: FlutterAppDelegate, FlutterImplicitEngineDelegate {
  private var metaMeasurementRequested = false
  private var requestingTrackingPermission = false
  private var metaSDKStarted = false

  private lazy var hasMetaConfiguration: Bool = {
    guard let appID = Bundle.main.object(forInfoDictionaryKey: "FacebookAppID") as? String,
          let clientToken = Bundle.main.object(forInfoDictionaryKey: "FacebookClientToken") as? String
    else { return false }
    return appID.range(of: "^[0-9]+$", options: .regularExpression) != nil
      && clientToken.range(of: "^[A-Za-z0-9]+$", options: .regularExpression) != nil
  }()

  override func application(
    _ application: UIApplication,
    didFinishLaunchingWithOptions launchOptions: [UIApplication.LaunchOptionsKey: Any]?
  ) -> Bool {
    // Register once through the OS for both ad networks, independently of ATT.
    if #available(iOS 16.1, *) {
      SKAdNetwork.updatePostbackConversionValue(0, coarseValue: .low, completionHandler: nil)
    } else if #available(iOS 15.4, *) {
      SKAdNetwork.updatePostbackConversionValue(0, completionHandler: nil)
    } else {
      SKAdNetwork.registerAppForAdNetworkAttribution()
    }
    return super.application(application, didFinishLaunchingWithOptions: launchOptions)
  }

  func didInitializeImplicitFlutterEngine(_ engineBridge: FlutterImplicitEngineBridge) {
    GeneratedPluginRegistrant.register(with: engineBridge.pluginRegistry)
    if let usage = engineBridge.pluginRegistry.registrar(forPlugin: "ClientUsage") {
      FlutterMethodChannel(
        name: "beluga/client_usage", binaryMessenger: usage.messenger()
      ).setMethodCallHandler { call, result in
        guard call.method == "read" else {
          result(FlutterMethodNotImplemented)
          return
        }
        var data = [
          "os": "iOS",
          "osVersion": UIDevice.current.systemVersion,
          "manufacturer": "Apple"
        ]
        data["appVersion"] = Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String
        switch UIDevice.current.userInterfaceIdiom {
        case .pad: data["deviceType"] = "Tablet"
        case .phone: data["deviceType"] = "Mobile"
        default: break
        }
        // Read only the hardware family code. Never request UIDevice.name or vendor IDs.
        var system = utsname()
        if uname(&system) == 0 {
          let model = withUnsafeBytes(of: &system.machine) { bytes in
            String(decoding: bytes.prefix { $0 != 0 }, as: UTF8.self)
          }
          if model.hasPrefix("iPhone") || model.hasPrefix("iPad") || model.hasPrefix("iPod") {
            data["deviceModel"] = model
          }
        }
        result(data)
      }
    }
    guard let registrar = engineBridge.pluginRegistry.registrar(forPlugin: "MetaAppEvents") else { return }
    FlutterMethodChannel(
      name: "com.belucar.beluga/meta_app_events",
      binaryMessenger: registrar.messenger()
    ).setMethodCallHandler { [weak self] call, result in
      guard call.method == "start" else {
        result(FlutterMethodNotImplemented)
        return
      }
      self?.startMetaMeasurement()
      result(nil)
    }
  }

  private func startMetaMeasurement() {
    guard hasMetaConfiguration, !metaMeasurementRequested else { return }
    metaMeasurementRequested = true
    NotificationCenter.default.addObserver(
      self, selector: #selector(updateMetaTracking(_:)),
      name: UIApplication.didBecomeActiveNotification, object: nil
    )
    NotificationCenter.default.addObserver(
      self, selector: #selector(updateMetaTracking(_:)),
      name: UIScene.didActivateNotification, object: nil
    )
    NotificationCenter.default.addObserver(
      self, selector: #selector(pauseMetaTracking(_:)),
      name: UIApplication.willResignActiveNotification, object: nil
    )

    updateMetaTracking()
  }

  @objc private func updateMetaTracking(_ notification: Notification? = nil) {
    guard UIApplication.shared.applicationState == .active else { return }
    switch ATTrackingManager.trackingAuthorizationStatus {
    case .authorized:
      if #unavailable(iOS 17) {
        Settings.shared.isAdvertiserTrackingEnabled = true
      }
      Settings.shared.isAdvertiserIDCollectionEnabled = true
      Settings.shared.isAutoLogAppEventsEnabled = true
      if !metaSDKStarted {
        metaSDKStarted = true
        ApplicationDelegate.shared.application(UIApplication.shared, didFinishLaunchingWithOptions: nil)
      }
    case .notDetermined:
      guard !requestingTrackingPermission else { return }
      requestingTrackingPermission = true
      ATTrackingManager.requestTrackingAuthorization { [weak self] status in
        DispatchQueue.main.async {
          self?.requestingTrackingPermission = false
          if status != .notDetermined {
            self?.updateMetaTracking()
          }
        }
      }
    default:
      pauseMetaTracking()
    }
  }

  @objc private func pauseMetaTracking(_ notification: Notification? = nil) {
    guard metaSDKStarted else { return }
    if #unavailable(iOS 17) {
      Settings.shared.isAdvertiserTrackingEnabled = false
    }
    Settings.shared.isAutoLogAppEventsEnabled = false
    Settings.shared.isAdvertiserIDCollectionEnabled = false
  }
}
