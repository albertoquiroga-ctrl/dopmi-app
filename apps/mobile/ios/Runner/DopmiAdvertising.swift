import Flutter
import UIKit
#if DOPMI_IOS_META
import StoreKit
import AdSupport
import AppTrackingTransparency
#endif

/// Flutter platform channels run on the main queue. There is no registration
/// with Meta on launch, and the two paths do not share a permission or payload.
@MainActor
final class DopmiAdvertising {
  private let conversion = DopmiAdConversion()
  private var channels: [FlutterMethodChannel] = []

  init(messenger: FlutterBinaryMessenger) {
    let info = Bundle.main.infoDictionary ?? [:]
    guard Bundle.main.bundleIdentifier == "com.mycompany.dopmi" else { return }
    if info["DopmiSKANEnabled"] as? Bool == true {
      let channel = FlutterMethodChannel(name: "io.dopmi.app/skan", binaryMessenger: messenger)
      channels.append(channel)
      channel.setMethodCallHandler { [weak self] call, result in
        switch call.method {
        case "record":
          if let event = call.arguments as? String { self?.conversion.record(event: event) }
        case "cancel":
          self?.conversion.cancel()
        default:
          result(FlutterMethodNotImplemented)
          return
        }
        result(nil)
      }
    }
    #if DOPMI_IOS_META
    if info["DopmiMetaAdsEnabled"] as? Bool == true,
       let purpose = info["NSUserTrackingUsageDescription"] as? String, !purpose.isEmpty {
      let channel = FlutterMethodChannel(name: "io.dopmi.app/ios_meta_ads", binaryMessenger: messenger)
      channels.append(channel)
      channel.setMethodCallHandler { [weak self] call, result in
        guard let self = self else { result(nil); return }
        self.handle(call.method, result: result)
      }
    }
    #endif
  }

  #if DOPMI_IOS_META
  private var requesting = false
  private var authorized: Bool {
    ATTrackingManager.trackingAuthorizationStatus == .authorized
  }

  private func handle(_ method: String, result: @escaping FlutterResult) {
    switch method {
    case "isAuthorized":
      result(authorized)
    case "requestAuthorization":
      guard UIApplication.shared.applicationState == .active, !requesting else {
        result(false)
        return
      }
      guard ATTrackingManager.trackingAuthorizationStatus == .notDetermined else {
        result(authorized)
        return
      }
      requesting = true
      ATTrackingManager.requestTrackingAuthorization { [weak self] status in
        DispatchQueue.main.async {
          self?.requesting = false
          result(status == .authorized && self?.authorized == true)
        }
      }
    case "getAdvertisingContext":
      // TestFlight, simulators and unsigned builds cannot submit real events.
      #if DEBUG || targetEnvironment(simulator) || targetEnvironment(macCatalyst)
      result(nil)
      #else
      guard #available(iOS 16.0, *), authorized else { result(nil); return }
      Task {
        guard let proof = try? await AppTransaction.shared,
              case .verified(let app) = proof,
              app.environment == .production,
              app.bundleID == "com.mycompany.dopmi" else { result(nil); return }
        self.advertisingContext(result)
      }
      #endif
    default:
      result(FlutterMethodNotImplemented)
    }
  }
  private func advertisingContext(_ result: FlutterResult) {
    guard authorized, UIApplication.shared.applicationState == .active,
          let info = Bundle.main.infoDictionary,
          let version = info["CFBundleShortVersionString"] as? String,
          let number = info["CFBundleVersion"] as? String,
          let build = Int(number), build > 0 else {
      result(nil)
      return
    }
    let id = ASIdentifierManager.shared().advertisingIdentifier.uuidString.lowercased()
    guard id != "00000000-0000-0000-0000-000000000000", authorized else {
      result(nil)
      return
    }
    result(["platform": "ios", "att_authorized": true, "advertising_id": id,
            "os_version": UIDevice.current.systemVersion, "app_version": version,
            "app_build": build] as [String: Any])
  }
  #endif
}
