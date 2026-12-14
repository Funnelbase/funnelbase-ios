import XCTest
@testable import FunnelbaseCore
@testable import FunnelbaseObjC

/// The facade's one piece of logic is `FunnelbaseValues`: everything else is a call passed on. So
/// the same calls are made twice, once with a Swift dictionary and once with the values a
/// non-Swift caller builds, and what each leaves in the queue is compared.
final class FacadeParityTests: XCTestCase {

    private var files: [URL] = []

    override func tearDown() {
        files.forEach { try? FileManager.default.removeItem(at: $0) }
        files = []
    }

    /// An uploader that never touches the network: the test is about what was queued.
    private final class SilentUploader: EventUploader {
        init() { super.init(url: URL(string: "https://example.invalid/v1/events")!, apiKey: "k") }
        override func upload(_ body: String) -> UploadResult { .retryable(reason: "not sending in a test") }
    }

    private func client() -> (AnalyticsClient, EventQueue) {
        let file = FileManager.default.temporaryDirectory.appendingPathComponent("\(UUID().uuidString).jsonl")
        files.append(file)
        let queue = EventQueue(url: file, maxEvents: 100)
        let client = AnalyticsClient(
            config: AnalyticsConfig(apiKey: "k", endpoint: "https://ingest.example.com", flushIntervalSeconds: 0, flushBatchSize: 500),
            defaults: UserDefaults(suiteName: "test-\(UUID().uuidString)")!,
            sharedDefaults: UserDefaults(suiteName: "test-\(UUID().uuidString)")!,
            queue: queue,
            uploader: SilentUploader(),
            device: DeviceContext(platform: "ios"),
            installedAtMillis: 1_790_000_000_000,
            now: { Date(timeIntervalSince1970: 1_793_700_000) }
        )
        return (client, queue)
    }

    /// What was queued, without what differs between any two installs: the ids.
    private struct Sent: Equatable {
        let name: String
        let occurredAt: String
        let properties: [String: WireValue]
        let traits: [String: WireValue]
        let signedIn: Bool
    }

    private func sent(_ client: AnalyticsClient, _ queue: EventQueue) throws -> [Sent] {
        client.waitForWorker()
        return try queue.peek(100).map { line in
            let event = try WireJson.decoder.decode(RawEvent.self, from: Data(line.utf8))
            return Sent(
                name: event.eventName, occurredAt: event.occurredAt,
                properties: event.properties, traits: event.traits, signedIn: event.userId != nil
            )
        }
    }

    private let moment = Date(timeIntervalSince1970: 1_793_696_400.123) // 2026-11-03T09:00:00.123Z

    func testTheSameCallsQueueTheSameEvents() throws {
        // The Swift API's way.
        let (swift, swiftQueue) = client()
        swift.track("instrument_viewed", properties: [
            "symbol": "AAPL", "price": 412.8, "quantity": 3, "whole": 1.0, "one": 1, "pro": true, "off": false,
            "viewed_at": moment, "listed_on": AnalyticsDay(year: 1980, month: 12, day: 12),
        ])
        swift.track(ReservedEvents.screenView, properties: [ReservedEvents.screenViewScreenName: "Markets"])
        swift.identify("u-1", traits: [
            "username": "ada", "plan": "pro", "plan_renews_on": AnalyticsDay(year: 2026, month: 11, day: 3),
            "signed_up_at": moment, "orders": 12,
        ])

        // The facade's way.
        let properties = FunnelbaseValues()
        properties.setString("AAPL", forKey: "symbol")
        properties.setDouble(412.8, forKey: "price")
        properties.setInteger(3, forKey: "quantity")
        properties.setDouble(1.0, forKey: "whole")
        properties.setInteger(1, forKey: "one")
        properties.setBool(true, forKey: "pro")
        properties.setBool(false, forKey: "off")
        properties.setMoment(moment, forKey: "viewed_at")
        properties.setDay(year: 1980, month: 12, day: 12, forKey: "listed_on")
        let screen = FunnelbaseValues()
        screen.setString("Markets", forKey: ReservedEvents.screenViewScreenName)
        let traits = FunnelbaseValues()
        traits.setString("ada", forKey: "username")
        traits.setString("pro", forKey: "plan")
        traits.setDay(year: 2026, month: 11, day: 3, forKey: "plan_renews_on")
        traits.setMoment(millisecondsSince1970: 1_793_696_400_123, forKey: "signed_up_at")
        traits.setInteger(12, forKey: "orders")

        let (facade, facadeQueue) = client()
        facade.track("instrument_viewed", properties: properties.values)
        facade.track(ReservedEvents.screenView, properties: screen.values)
        facade.identify("u-1", traits: traits.values)

        let fromSwift = try sent(swift, swiftQueue)
        let fromFacade = try sent(facade, facadeQueue)
        XCTAssertEqual(fromFacade, fromSwift)
        // And that the comparison was of something: the session's opening events, then the three.
        XCTAssertEqual(fromSwift.map(\.name).suffix(3), ["instrument_viewed", "$screen_view", "$identify"])
        XCTAssertEqual(fromSwift.last?.traits["plan_renews_on"], .string("2026-11-03"))
        XCTAssertEqual(fromSwift.last?.traits["signed_up_at"], .string("2026-11-03T09:00:00.123Z"))
    }

    func testEachSetterKeepsItsTypeOnTheWire() {
        let values = FunnelbaseValues()
        values.setInteger(1, forKey: "integer")
        values.setDouble(1.0, forKey: "double")
        values.setBool(true, forKey: "bool")
        values.setString("true", forKey: "string")
        values.setDay(year: 2026, month: 2, day: 9, forKey: "day")

        // A number that happens to be 1 is not a yes, which is what a plain dictionary from
        // Kotlin/Native would make of it.
        XCTAssertEqual(WireValue.of(values.values["integer"]!), .integer(1))
        XCTAssertEqual(WireValue.of(values.values["double"]!), .number(1.0))
        XCTAssertEqual(WireValue.of(values.values["bool"]!), .bool(true))
        XCTAssertEqual(WireValue.of(values.values["string"]!), .string("true"))
        XCTAssertEqual(WireValue.of(values.values["day"]!), .string("2026-02-09"))
    }

    func testAMomentInMillisecondsIsSentToThatMillisecond() {
        let start: Int64 = 1_793_696_400_000 // 2026-11-03T09:00:00Z
        let values = FunnelbaseValues()

        values.setMoment(millisecondsSince1970: start, forKey: "whole")
        XCTAssertEqual(WireValue.of(values.values["whole"]!), .string("2026-11-03T09:00:00Z"))

        // Every millisecond of a second, since seconds as a Double hold only some of them exactly.
        for millis in 1..<1000 {
            values.setMoment(millisecondsSince1970: start + Int64(millis), forKey: "moment")
            let expected = String(format: "2026-11-03T09:00:00.%03dZ", millis)
            XCTAssertEqual(WireValue.of(values.values["moment"]!), .string(expected))
        }
    }

    func testSettingAKeyAgainReplacesItAndRemovingTakesItOut() {
        let values = FunnelbaseValues()
        values.setInteger(1, forKey: "a")
        values.setString("x", forKey: "a")
        values.setBool(true, forKey: "b")
        values.removeValue(forKey: "b")

        XCTAssertEqual(values.count, 1)
        XCTAssertEqual(WireValue.of(values.values["a"]!), .string("x"))
    }

    func testTheConfigurationCarriesTheSwiftDefaultsAndWhatWasSet() {
        let plain = FunnelbaseConfig(apiKey: "k", endpoint: "https://ingest.example.com")
        XCTAssertEqual(plain.swiftConfig, AnalyticsConfig(apiKey: "k", endpoint: "https://ingest.example.com"))

        let tuned = FunnelbaseConfig(apiKey: "k", endpoint: "https://ingest.example.com")
        tuned.flushIntervalSeconds = 5
        tuned.flushBatchSize = 50
        tuned.maxQueuedEvents = 200
        tuned.sessionTimeoutMinutes = 10
        tuned.trackApplicationLifecycle = false
        tuned.debugLogging = true
        tuned.appGroup = "group.com.example.app"
        XCTAssertEqual(tuned.swiftConfig, AnalyticsConfig(
            apiKey: "k", endpoint: "https://ingest.example.com", flushIntervalSeconds: 5, flushBatchSize: 50,
            maxQueuedEvents: 200, sessionTimeoutMinutes: 10, trackApplicationLifecycle: false, debugLogging: true,
            appGroup: "group.com.example.app"
        ))
    }

    func testAPushPayloadIsCopiedFieldForField() throws {
        let payload = try XCTUnwrap(FunnelbasePush.payload(userInfo: [
            "delivery_id": "d-1", "run_id": "r-1", "deep_link": "trade://instrument/AAPL", "campaign": "spring",
            "aps": ["alert": ["title": "AAPL moved", "body": "Up 3% today"]],
        ]))
        let swift = try XCTUnwrap(PushParser.parse([
            "delivery_id": "d-1", "run_id": "r-1", "deep_link": "trade://instrument/AAPL", "campaign": "spring",
            "aps": ["alert": ["title": "AAPL moved", "body": "Up 3% today"]],
        ]))

        XCTAssertEqual(payload.deliveryId, swift.deliveryId)
        XCTAssertEqual(payload.runId, swift.runId)
        XCTAssertEqual(payload.title, swift.title)
        XCTAssertEqual(payload.body, swift.body)
        XCTAssertEqual(payload.deepLink, swift.deepLink)
        XCTAssertEqual(payload.data, swift.data)
        XCTAssertEqual(payload.buttons.count, swift.buttons.count)
        XCTAssertNil(FunnelbasePush.payload(userInfo: ["aps": ["alert": "someone else's"]]), "not ours")
    }

    func testATopicsFailureBecomesAnErrorWithACode() {
        XCTAssertEqual(FunnelbaseTopics.nsError(TopicsError.notInitialized).code, FunnelbaseTopics.errorNotInitialized)
        XCTAssertEqual(FunnelbaseTopics.nsError(TopicsError.network("offline")).code, FunnelbaseTopics.errorNetwork)
        XCTAssertEqual(FunnelbaseTopics.nsError(TopicsError.malformed).code, FunnelbaseTopics.errorMalformed)
        let refused = FunnelbaseTopics.nsError(TopicsError.http(status: 503))
        XCTAssertEqual(refused.code, FunnelbaseTopics.errorHttp)
        XCTAssertEqual(refused.userInfo[FunnelbaseTopics.errorStatusKey] as? Int, 503)
        XCTAssertEqual(refused.domain, FunnelbaseTopics.errorDomain)
    }

    func testACallBeforeInitializeIsDroppedAsInSwift() {
        // Nothing to assert but that it returns: an uninitialised SDK logs and drops the call.
        FunnelbaseAnalytics.track("instrument_viewed", properties: nil)
        FunnelbaseAnalytics.flush()
        FunnelbaseTopics.set("promotions", subscribed: false)
        XCTAssertNil(FunnelbasePush.registeredToken())
    }
}
