// Studio in the sideloaded test build. Compiled ONLY in the StudioPhoneTest configuration
// (SPINDLE_STUDIO_PHONE_TEST, set in project.yml for that configuration alone): Debug,
// Release and the App Store flavour never contain a line of it. scripts/check_studio_isolation.py
// and the guards below fail the build if that ever changes.
//
// A sideloaded copy has no App Store to buy Studio from, so here it is simply unlocked. It
// is not a purchase or a receipt. Buying, restoring and refunds are tested with TestFlight,
// against the App Store's own test store.

#if SPINDLE_STUDIO_PHONE_TEST && APPSTORE
#error("The Studio test unlock must never be built into the App Store flavour.")
#endif

#if SPINDLE_STUDIO_PHONE_TEST
import Foundation

@MainActor
final class PhoneTestStudioProvider: StudioEntitlementProvider {
    // The App Store workflow looks for these words in its binary, and fails if they're there.
    let testBuildLabel: String? = "Unlocked in this test build"

    func start(onChange: @escaping @MainActor (StudioAccess) -> Void) {}
    func loadProduct() async -> StudioProductState { .unavailable }
    func currentAccess() async -> StudioAccess { .unlocked }
    func purchase() async -> StudioPurchaseOutcome { .unlocked }
    func restore() async -> StudioRestoreOutcome { .restored }
}
#endif
