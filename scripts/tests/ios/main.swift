// macOS command-line checks. No StoreKit, networking, app account or test installation.
import Foundation

func expect(_ condition: @autoclosure () -> Bool, _ message: String) {
  if !condition() { fatalError(message) }
}

func eligible(
  _ production: Bool = true, bundle: String = "com.mycompany.dopmi", original: String = "501",
  current: String = "501"
) -> Bool {
  DopmiAdPolicy.eligible(
    production: production, bundle: bundle, original: original, current: current
  )
}

expect(eligible(), "verified App Store installation")
expect(!eligible(false), "sandbox/TestFlight excluded")
expect(!eligible(bundle: "com.example.other"), "wrong bundle")
expect(!eligible(original: "500"), "updated installation")
expect(!eligible(original: "", current: ""), "missing build evidence")

let domain = "org.dopmi.skan.tests.\(UUID().uuidString)"
let store = UserDefaults(suiteName: domain)!
defer { store.removePersistentDomain(forName: domain) }
let queue = DopmiAdPolicy(defaults: store)
for event in ["", "adoption_contact_created", "rescuer_first_reply", "adopter_first_reply",
              "adoption_submit_attempted", "adopter_first_manual_message "] {
  expect(!queue.offer(event), "unexpected event")
}
expect(queue.offer("first_open"), "initial installation")
expect(queue.hasPending, "pending while installation proof is checked")
expect(queue.take()?.rawValue == 1, "low")
expect(DopmiAdPolicy.eligible(production: true, bundle: "com.mycompany.dopmi",
                              original: "501", current: "502", established: queue.established),
       "a previously verified install may upgrade before its first message")
expect(!queue.hasPending, "drain terminates after writing")
expect(!queue.offer("first_open"), "no duplicate first open")
expect(queue.offer("publication_submitted"), "submission")
expect(queue.offer("adopter_first_manual_message"), "manual message takes precedence")
expect(!queue.offer("publication_submitted"), "queued priority cannot decrease")
expect(queue.take()?.rawValue == 3, "high")
expect(queue.take() == nil, "no stale publication")
let relaunched = DopmiAdPolicy(defaults: store)
expect(!relaunched.offer("adopter_first_manual_message"), "dedup across launches")
expect(!relaunched.offer("first_open"), "no lower value after restart")

store.removePersistentDomain(forName: domain)
let fresh = DopmiAdPolicy(defaults: store)
expect(fresh.offer("adopter_first_manual_message"), "first real event may be a message")
fresh.cancel()
expect(!fresh.hasPending, "no re-entry after cancellation")
expect(fresh.take() == nil, "revocation cancels unsubmitted signals")
expect(fresh.offer("publication_submitted"), "fresh confirmed action")
expect(fresh.take()?.rawValue == 2, "medium")
expect(!fresh.offer("first_open"), "a late open cannot overwrite a publication")
expect(fresh.offer("adopter_first_manual_message"), "message after publication")
expect(fresh.take()?.rawValue == 3, "message wins")
print("Dopmi SKAdNetwork policy passed")
