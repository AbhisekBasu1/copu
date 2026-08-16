import XCTest
@testable import Copu

final class SnippetStoreTests: XCTestCase {
    private var directory: URL!
    private var storageURL: URL { directory.appendingPathComponent("snippets.json") }

    override func setUpWithError() throws {
        directory = FileManager.default.temporaryDirectory
            .appendingPathComponent("CopuTests-\(UUID().uuidString)", isDirectory: true)
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
    }

    override func tearDownWithError() throws {
        if let directory {
            try? FileManager.default.removeItem(at: directory)
        }
    }

    func testFirstRunCreatesNeutralStarterSnippets() throws {
        let store = SnippetStore(storageURL: storageURL)

        XCTAssertTrue(store.wasFirstRun)
        XCTAssertFalse(store.snippets.isEmpty)
        XCTAssertNil(store.recoveryBackupURL)
        XCTAssertEqual(store.snippets.first?.text, "Best,\nYour Name")

        let data = try Data(contentsOf: storageURL)
        let saved = try JSONDecoder().decode([Snippet].self, from: data)
        XCTAssertEqual(saved, store.snippets)
    }

    func testCorruptStoreIsPreservedBeforeStarterSnippetsAreRestored() throws {
        let original = Data("{ definitely not valid JSON".utf8)
        try original.write(to: storageURL)

        let store = SnippetStore(storageURL: storageURL)
        let backupURL = try XCTUnwrap(store.recoveryBackupURL)

        XCTAssertEqual(try Data(contentsOf: backupURL), original)
        XCTAssertFalse(store.snippets.isEmpty)
        let restored = try JSONDecoder().decode([Snippet].self, from: Data(contentsOf: storageURL))
        XCTAssertEqual(restored, store.snippets)
    }

    func testSnippetFileUsesOwnerOnlyPermissions() throws {
        let store = SnippetStore(storageURL: storageURL)
        store.snippets = [Snippet(title: "Private", text: "local only")]
        store.saveNow()

        let attributes = try FileManager.default.attributesOfItem(atPath: storageURL.path)
        let permissions = try XCTUnwrap(attributes[.posixPermissions] as? NSNumber)
        XCTAssertEqual(permissions.intValue & 0o777, 0o600)
    }

    func testSearchRanksTitlePrefixThenTitleContainsThenBodyContains() {
        let store = SnippetStore(storageURL: storageURL)
        store.snippets = [
            Snippet(title: "Other", text: "alpha in the body"),
            Snippet(title: "My Alpha", text: "body"),
            Snippet(title: "Alphabet", text: "body"),
        ]
        let state = PanelState(store: store)

        XCTAssertEqual(state.results(for: " alpha ").map(\.title), ["Alphabet", "My Alpha", "Other"])
    }
}

final class ThreeFingerTapDetectorTests: XCTestCase {
    func testRecognizesStationaryThreeFingerTap() {
        let detector = ThreeFingerTapDetector()

        XCTAssertFalse(detector.process(fingerCount: 1, cx: 0.4, cy: 0.4, timestamp: 10.00))
        XCTAssertFalse(detector.process(fingerCount: 3, cx: 0.4, cy: 0.4, timestamp: 10.05))
        XCTAssertFalse(detector.process(fingerCount: 3, cx: 0.42, cy: 0.4, timestamp: 10.10))
        XCTAssertTrue(detector.process(fingerCount: 0, cx: 0, cy: 0, timestamp: 10.20))
    }

    func testRejectsSwipeSlowTapAndFourFingerGesture() {
        let swipe = ThreeFingerTapDetector()
        XCTAssertFalse(swipe.process(fingerCount: 3, cx: 0.2, cy: 0.2, timestamp: 1.0))
        XCTAssertFalse(swipe.process(fingerCount: 3, cx: 0.3, cy: 0.2, timestamp: 1.1))
        XCTAssertFalse(swipe.process(fingerCount: 0, cx: 0, cy: 0, timestamp: 1.2))

        let slow = ThreeFingerTapDetector()
        XCTAssertFalse(slow.process(fingerCount: 3, cx: 0.2, cy: 0.2, timestamp: 2.0))
        XCTAssertFalse(slow.process(fingerCount: 0, cx: 0, cy: 0, timestamp: 2.5))

        let fourFinger = ThreeFingerTapDetector()
        XCTAssertFalse(fourFinger.process(fingerCount: 4, cx: 0.2, cy: 0.2, timestamp: 3.0))
        XCTAssertFalse(fourFinger.process(fingerCount: 0, cx: 0, cy: 0, timestamp: 3.1))
    }
}
