import XCTest
@testable import TransferCore

/// Droplane used to report "Another app is using your phone" forever when macOS's camera
/// service held it, and libmtp leaked a USB handle on each retry.
final class PhoneClaimTests: XCTestCase {
    private let service = PhoneOwner(pid: 47259, name: "ptpcamerad")

    private func decide(_ owner: PhoneOwner?, path: String? = PhoneClaim.cameraServicePath, importer: String? = nil) -> PhoneClaim {
        PhoneClaim.decide(owner: owner, ownerPath: path, ownPID: 100, importer: importer)
    }

    func testParsesRegistryOwner() {
        XCTAssertEqual(PhoneOwner(registryValue: "pid 47259, ptpcamerad"), service)
        XCTAssertEqual(PhoneOwner(registryValue: "pid 12, Android File Tra"), PhoneOwner(pid: 12, name: "Android File Tra"))
    }

    func testRejectsMalformedOwner() {
        // kill() treats 0 and negative pids as process groups, so they must never get through.
        for bad in ["", "pid", "pid ,", "pid 5", "pid 5,", "pid x, a", "pid 0, a", "pid -1, a", "ptpcamerad"] {
            XCTAssertNil(PhoneOwner(registryValue: bad), bad)
        }
    }

    func testFreePhoneOpens() {
        XCTAssertEqual(decide(nil, path: nil), .open)
        XCTAssertEqual(decide(nil, path: nil, importer: "Photos"), .open)
    }

    func testCameraServiceIsStopped() {
        XCTAssertEqual(decide(service), .stopCameraService(pid: 47259))
    }

    func testAsksBeforeInterruptingAnImport() {
        XCTAssertEqual(decide(service, importer: "Photos"), .askAboutImporter("Photos"))
    }

    func testOnlyTheRealCameraServiceIsStopped() {
        XCTAssertEqual(decide(service, path: "/tmp/ptpcamerad"), .heldBy("ptpcamerad"))
        XCTAssertEqual(decide(service, path: nil), .heldBy("ptpcamerad"))
        XCTAssertEqual(decide(PhoneOwner(pid: 7, name: "OpenMTP"), path: "/Applications/OpenMTP.app/Contents/MacOS/OpenMTP"), .heldBy("OpenMTP"))
    }

    func testNamesTheAppRatherThanItsHelper() {
        let helper = "/Applications/Android File Transfer.app/Contents/Helpers/Android File Transfer Agent.app/Contents/MacOS/Android File Transfer Agent"
        XCTAssertEqual(decide(PhoneOwner(pid: 7, name: "Android File Tra"), path: helper), .heldBy("Android File Transfer"))
    }

    func testOwnLeftoverClaimIsNotBlamedOnAnotherApp() {
        XCTAssertEqual(decide(PhoneOwner(pid: 100, name: "Droplane"), path: "/Applications/Droplane.app/Contents/MacOS/Droplane"), .stale)
    }
}
