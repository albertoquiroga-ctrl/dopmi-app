import Foundation

/// One high-water mark for the installation, shared across account changes.
/// Only this score persists. Pending actions never survive launch or revocation.
final class DopmiAdPolicy {
  enum Value: Int {
    case open = 1, publication = 2, message = 3

    init?(event: String) {
      switch event {
      case "first_open": self = .open
      case "publication_submitted": self = .publication
      case "adopter_first_manual_message": self = .message
      default: return nil
      }
    }
  }

  static func eligible(
    production: Bool, bundle: String, original: String, current: String, established: Bool = false
  ) -> Bool {
    production && bundle == "com.mycompany.dopmi" && !current.isEmpty && !original.isEmpty
      && (original == current || established)
  }

  private let defaults: UserDefaults
  private let key = "dopmi.skan.highestAttempt"
  private var pending: Value?
  var established: Bool { defaults.integer(forKey: key) > 0 }
  var hasPending: Bool { pending != nil }

  init(defaults: UserDefaults) {
    self.defaults = defaults
  }

  func offer(_ event: String) -> Bool {
    guard let value = Value(event: event),
          value.rawValue > defaults.integer(forKey: key),
          value.rawValue > (pending?.rawValue ?? 0) else { return false }
    pending = value
    return true
  }

  func cancel() { pending = nil }

  func take() -> Value? {
    guard let value = pending else { return nil }
    pending = nil
    // Persist before dispatch. An interruption or ambiguous result must not
    // cause a second install or allow a lower score to replace a message.
    defaults.set(value.rawValue, forKey: key)
    return value
  }
}

#if os(iOS)
import StoreKit

/// The Dart caller checks consent for each action and cancels on withdrawal.
/// ATT and the identifier-based Meta event path are independent of StoreKit.
@MainActor
final class DopmiAdConversion {
  private let policy = DopmiAdPolicy(defaults: .standard)
  private var writing = false
  private var generation = 0

  func cancel() {
    generation &+= 1
    policy.cancel()
  }

  func record(event: String) {
    #if !DEBUG && !targetEnvironment(simulator) && !targetEnvironment(macCatalyst)
    let bundle = Bundle.main
    guard #available(iOS 16.0, *),
          bundle.object(forInfoDictionaryKey: "DopmiSKANEnabled") as? Bool == true,
          bundle.object(forInfoDictionaryKey: "GOOGLE_ANALYTICS_REGISTRATION_WITH_AD_NETWORK_ENABLED") as? Bool == false,
          let build = bundle.object(forInfoDictionaryKey: "CFBundleVersion") as? String,
          policy.offer(event) else { return }

    // If a write is in progress, the loop picks up the new maximum.
    guard !writing else { return }
    writing = true
    Task {
      defer { writing = false }
      while policy.hasPending {
        let revision = generation
        let proof = try? await AppTransaction.shared
        guard revision == generation else { continue }
        guard let proof = proof,
              case .verified(let app) = proof,
              DopmiAdPolicy.eligible(
                production: app.environment == .production,
                bundle: app.bundleID,
                original: app.originalAppVersion,
                current: build,
                established: policy.established
              ), let value = policy.take() else {
          policy.cancel()
          break
        }
        // Serialize writes. A late open or publication must never overwrite
        // a manual message, even on SKAN 4 where values can decrease.
        if #available(iOS 16.1, *) {
          let coarse: SKAdNetwork.CoarseConversionValue
          switch value {
          case .open: coarse = .low
          case .publication: coarse = .medium
          case .message: coarse = .high
          }
          try? await SKAdNetwork.updatePostbackConversionValue(
            value.rawValue, coarseValue: coarse, lockWindow: false
          )
        } else {
          try? await SKAdNetwork.updatePostbackConversionValue(value.rawValue)
        }
      }
    }
    #endif
  }
}
#endif
