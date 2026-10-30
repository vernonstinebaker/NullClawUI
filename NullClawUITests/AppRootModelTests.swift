#if os(macOS)
    @testable import NullClawUIMac
#else
    @testable import NullClawUI
#endif
import XCTest

/// Tests for the shared app bootstrap that both the iOS and macOS entry
/// points run: launch-argument detection, the migration chain, and default
/// profile seeding. The bootstrap previously lived inline in the iOS App
/// struct where none of it was testable.
@MainActor
final class AppRootModelTests: XCTestCase {
    override func tearDown() {
        UserDefaults.standard.removeObject(forKey: "gatewayProfiles")
        UserDefaults.standard.removeObject(forKey: "gatewayURL")
        UserDefaults.standard.removeObject(forKey: "activeGatewayProfileID")
        super.tearDown()
    }

    // MARK: - Launch argument detection

    func testIsUITestingDetectsAllLaunchArguments() {
        XCTAssertTrue(AppRootModel.isUITesting(["--uitesting"]))
        XCTAssertTrue(AppRootModel.isUITesting(["--uitesting-paired"]))
        XCTAssertTrue(AppRootModel.isUITesting(["--uitesting-paired-multi"]))
    }

    func testIsUITestingFalseForNormalLaunch() {
        XCTAssertFalse(AppRootModel.isUITesting([]))
        XCTAssertFalse(AppRootModel.isUITesting(["-NSConstraintsRepeatCount", "1"]))
    }

    // MARK: - Migration chain + default seeding

    func testMigrateAndSeedSeedsDefaultProfileWhenStoreEmpty() {
        let store = GatewayStore(inMemory: true)
        AppRootModel.migrateAndSeed(store)
        XCTAssertEqual(store.profiles.count, 1)
        XCTAssertEqual(store.profiles.first?.name, "Local")
        XCTAssertEqual(store.profiles.first?.url, "http://localhost:5111")
        XCTAssertEqual(store.activeProfileID, store.profiles.first?.id)
    }

    func testMigrateAndSeedDoesNotSeedWhenProfilesExist() {
        let store = GatewayStore(inMemory: true)
        _ = store.addProfile(name: "Existing", url: "http://192.168.1.50:5111")
        AppRootModel.migrateAndSeed(store)
        XCTAssertEqual(store.profiles.count, 1)
        XCTAssertEqual(store.profiles.first?.name, "Existing")
    }

    func testMigrateAndSeedMigratesLegacyUserDefaultsBlobFirst() {
        let legacyID = UUID()
        let legacy = """
        [{"id":"\(legacyID.uuidString)","name":"Legacy GW",\
        "url":"http://10.0.0.7:5111","isPaired":false}]
        """
        UserDefaults.standard.set(Data(legacy.utf8), forKey: "gatewayProfiles")

        let store = GatewayStore(inMemory: true)
        AppRootModel.migrateAndSeed(store)

        XCTAssertEqual(store.profiles.count, 1, "migrated profile satisfies the store; no default seed may be added")
        XCTAssertEqual(store.profiles.first?.name, "Legacy GW")
        XCTAssertEqual(store.profiles.first?.url, "http://10.0.0.7:5111")
        XCTAssertEqual(store.profiles.first?.id, legacyID)
        XCTAssertNil(UserDefaults.standard.string(forKey: "gatewayProfiles"), "legacy key must be removed")
    }
}
