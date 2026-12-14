import Foundation
import Funnelbase

/// `AnalyticsConfig`, for a caller that cannot build a Swift struct. The same fields with the same
/// defaults; set the ones that differ before handing it to `FunnelbaseAnalytics.initialize`.
@objc(FunnelbaseConfig)
public final class FunnelbaseConfig: NSObject {

    @objc public let apiKey: String
    @objc public let endpoint: String
    @objc public var flushIntervalSeconds: TimeInterval = 30
    @objc public var flushBatchSize: Int = 20
    @objc public var maxQueuedEvents: Int = 1_000
    @objc public var sessionTimeoutMinutes: Double = 30
    @objc public var trackApplicationLifecycle: Bool = true
    @objc public var debugLogging: Bool = false
    /// The app group the app shares with its notification service extension. Needed for push.
    @objc public var appGroup: String?

    @objc(initWithApiKey:endpoint:)
    public init(apiKey: String, endpoint: String) {
        self.apiKey = apiKey
        self.endpoint = endpoint
        super.init()
    }

    /// The Swift configuration this describes. `AnalyticsConfig` checks it, and stops the app on
    /// an empty key, an endpoint that is not http(s) or a batch size out of range, as it does for
    /// a Swift caller.
    internal var swiftConfig: AnalyticsConfig {
        AnalyticsConfig(
            apiKey: apiKey,
            endpoint: endpoint,
            flushIntervalSeconds: flushIntervalSeconds,
            flushBatchSize: flushBatchSize,
            maxQueuedEvents: maxQueuedEvents,
            sessionTimeoutMinutes: sessionTimeoutMinutes,
            trackApplicationLifecycle: trackApplicationLifecycle,
            debugLogging: debugLogging,
            appGroup: appGroup
        )
    }
}

/// The SDK for callers that cannot use Swift: Kotlin/Native first, Objective-C too.
///
/// Every method forwards to `Analytics` and nothing more. There is one SDK in the process: an app
/// whose Swift code calls `Analytics` and whose shared code calls this acts on the same identity,
/// session and queue. A Swift app has no use for it and should call `Analytics`.
@objc(FunnelbaseAnalytics)
public final class FunnelbaseAnalytics: NSObject {

    @available(*, unavailable)
    public override init() {
        super.init()
    }

    /// `Analytics.initialize`. Call once, as early as the app starts.
    @objc(initializeWithConfig:)
    public static func initialize(_ config: FunnelbaseConfig) {
        Analytics.initialize(config.swiftConfig)
    }

    /// `Analytics.track`.
    @objc(track:properties:)
    public static func track(_ eventName: String, properties: FunnelbaseValues?) {
        Analytics.track(eventName, properties: properties?.values ?? [:])
    }

    /// `Analytics.screen`.
    @objc(screen:properties:)
    public static func screen(_ screenName: String, properties: FunnelbaseValues?) {
        Analytics.screen(screenName, properties: properties?.values ?? [:])
    }

    /// `Analytics.identify`.
    @objc(identify:traits:)
    public static func identify(_ userId: String, traits: FunnelbaseValues?) {
        Analytics.identify(userId, traits: traits?.values ?? [:])
    }

    /// `Analytics.flush`.
    @objc public static func flush() {
        Analytics.flush()
    }

    /// `Analytics.reset`.
    @objc public static func reset() {
        Analytics.reset()
    }
}
