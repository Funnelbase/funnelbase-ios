import Foundation
import Funnelbase
import UserNotifications
#if canImport(UIKit)
import UIKit
#endif

/// `PushButton`: one action button under a notification.
@objc(FunnelbasePushButton)
public final class FunnelbasePushButton: NSObject {

    /// What the open reports as `action_id`.
    @objc public let id: String
    @objc public let title: String
    /// Where this button leads, overriding the message's own deep link.
    @objc public let deepLink: String?

    internal init(_ button: PushButton) {
        id = button.id
        title = button.title
        deepLink = button.deepLink
        super.init()
    }
}

/// `PushPayload`: a push the platform sent, as it arrived.
@objc(FunnelbasePushPayload)
public final class FunnelbasePushPayload: NSObject {

    @objc public let deliveryId: String
    @objc public let runId: String
    @objc public let title: String
    @objc public let body: String
    @objc public let imageUrl: String?
    @objc public let deepLink: String?
    @objc public let collapseKey: String?
    @objc public let category: String?
    @objc public let buttons: [FunnelbasePushButton]
    /// Whatever the campaign added, without the keys the delivery layer uses.
    @objc public let data: [String: String]

    internal let payload: PushPayload

    internal init(_ payload: PushPayload) {
        self.payload = payload
        deliveryId = payload.deliveryId
        runId = payload.runId
        title = payload.title
        body = payload.body
        imageUrl = payload.imageUrl
        deepLink = payload.deepLink
        collapseKey = payload.collapseKey
        category = payload.category
        buttons = payload.buttons.map(FunnelbasePushButton.init)
        data = payload.data
        super.init()
    }
}

/// `Analytics.push`, for callers that cannot use Swift.
@objc(FunnelbasePush)
public final class FunnelbasePush: NSObject {

    /// The token kinds, as `TokenKinds` names them.
    @objc public static let kindFcm = TokenKinds.fcm
    @objc public static let kindApns = TokenKinds.apns
    @objc public static let kindOpaque = TokenKinds.opaque

    @available(*, unavailable)
    public override init() {
        super.init()
    }

    // MARK: - The token

    /// `Analytics.push.setToken(_:kind:)`.
    @objc(setToken:kind:)
    public static func setToken(_ token: String, kind: String) {
        Analytics.push.setToken(token, kind: kind)
    }

    /// `Analytics.push.setAPNSToken`, with the bytes
    /// `didRegisterForRemoteNotificationsWithDeviceToken` hands over.
    @objc(setAPNSToken:)
    public static func setAPNSToken(_ token: Data) {
        Analytics.push.setAPNSToken(token)
    }

    /// `Analytics.push.refreshToken`.
    @objc public static func refreshToken() {
        Analytics.push.refreshToken()
    }

    /// `Analytics.push.registeredToken`.
    @objc public static func registeredToken() -> String? {
        Analytics.push.registeredToken()
    }

    // MARK: - Asking, and being asked

    /// `Analytics.push.requestAuthorization` with its default options (alert, sound, badge). The
    /// completion runs on the main queue.
    @objc(requestAuthorizationWithCompletion:)
    public static func requestAuthorization(completion: ((Bool) -> Void)?) {
        Analytics.push.requestAuthorization { granted in
            guard let completion else { return }
            DispatchQueue.main.async { completion(granted) }
        }
    }

    /// `Analytics.push.notificationsEnabled`. The completion runs on the main queue.
    @objc(notificationsEnabledWithCompletion:)
    public static func notificationsEnabled(completion: @escaping (Bool) -> Void) {
        Analytics.push.notificationsEnabled { enabled in
            DispatchQueue.main.async { completion(enabled) }
        }
    }

    // MARK: - Receipt and tap

    /// `Analytics.push.setTapHandler`: the app's router for taps, or nil to clear it. The handler
    /// is given the push and the button's id, nil for a tap on the notification itself, and
    /// returns true to say it has routed the tap.
    @objc(setTapHandler:)
    public static func setTapHandler(_ handler: ((FunnelbasePushPayload, String?) -> Bool)?) {
        guard let handler else {
            Analytics.push.setTapHandler(nil)
            return
        }
        Analytics.push.setTapHandler { payload, actionId in
            handler(FunnelbasePushPayload(payload), actionId)
        }
    }

    /// `Analytics.push.handleNotification(userInfo:)`. False when the notification is not ours.
    @objc(handleNotificationWithUserInfo:)
    @discardableResult
    public static func handleNotification(userInfo: [AnyHashable: Any]) -> Bool {
        Analytics.push.handleNotification(userInfo: userInfo)
    }

    /// `Analytics.push.handle(response:)`, for an app that is the notification center's delegate
    /// itself. Nil when the notification is not ours.
    @objc(handleResponse:)
    @discardableResult
    public static func handle(response: UNNotificationResponse) -> FunnelbasePushPayload? {
        Analytics.push.handle(response: response).map(FunnelbasePushPayload.init)
    }

    /// `Analytics.push.reportOpen`, for an app that reads the response itself.
    @objc(reportOpenWithPayload:actionId:)
    public static func reportOpen(payload: FunnelbasePushPayload, actionId: String?) {
        Analytics.push.reportOpen(payload: payload.payload, actionId: actionId)
    }

    /// Parses a notification's `userInfo`. Nil when the notification is not ours.
    @objc(payloadFromUserInfo:)
    public static func payload(userInfo: [AnyHashable: Any]) -> FunnelbasePushPayload? {
        PushParser.parse(userInfo).map(FunnelbasePushPayload.init)
    }

    // MARK: - The notification center's delegate

    /// Makes a delegate of the SDK's own the notification center's delegate, for an app whose
    /// shared code cannot be one. It answers our pushes: a tap goes through
    /// `Analytics.push.handle(response:)`, so the open is reported and the tap handler called, and
    /// a push arriving in the foreground is shown as it would be in the background. Everything
    /// that is not ours goes to the delegate it replaced, or to the app delegate when that is a
    /// notification center delegate, so another sender's notifications behave as if this were not
    /// here.
    ///
    /// Call it on the main thread while the app launches, before
    /// `application(_:didFinishLaunchingWithOptions:)` returns: Apple delivers the tap that
    /// launched the app to whatever is the delegate at that point. Only the first call does
    /// anything. An app that sets a delegate of its own afterwards replaces this one, and must
    /// then call `handle(response:)` itself.
    @objc public static func installNotificationDelegate() {
        NotificationDelegate.install()
    }
}

/// The delegate `installNotificationDelegate` installs. It keeps nothing but the delegate it
/// replaced.
final class NotificationDelegate: NSObject, UNUserNotificationCenterDelegate {

    /// Held here because the center holds its delegate weakly.
    private static var shared: NotificationDelegate?

    /// The delegate before this one: usually nil this early, the app delegate if the app set it.
    private weak var next: UNUserNotificationCenterDelegate?

    private init(next: UNUserNotificationCenterDelegate?) {
        self.next = next
    }

    static func install() {
        guard shared == nil else { return }
        let center = UNUserNotificationCenter.current()
        let delegate = NotificationDelegate(next: center.delegate)
        shared = delegate
        center.delegate = delegate
    }

    private var forwardee: UNUserNotificationCenterDelegate? {
        if let next, next !== self { return next }
        #if canImport(UIKit) && !os(macOS)
        if let app = UIApplication.shared.delegate as? UNUserNotificationCenterDelegate, app !== self { return app }
        #endif
        return nil
    }

    func userNotificationCenter(
        _ center: UNUserNotificationCenter,
        didReceive response: UNNotificationResponse,
        withCompletionHandler completionHandler: @escaping () -> Void
    ) {
        // Ours: reported, and handed to the tap handler. A dismissal is ours too, and is reported
        // as nothing.
        if Analytics.push.handle(response: response) != nil {
            completionHandler()
            return
        }
        if let forwardee, forwardee.responds(to: #selector(UNUserNotificationCenterDelegate.userNotificationCenter(_:didReceive:withCompletionHandler:))) {
            forwardee.userNotificationCenter?(center, didReceive: response, withCompletionHandler: completionHandler)
        } else {
            completionHandler()
        }
    }

    func userNotificationCenter(
        _ center: UNUserNotificationCenter,
        willPresent notification: UNNotification,
        withCompletionHandler completionHandler: @escaping (UNNotificationPresentationOptions) -> Void
    ) {
        if PushParser.parse(notification.request.content.userInfo) != nil {
            // No receipt from here: the notification service extension reports it for every
            // campaign push, whatever the app is doing, and a second one would count twice.
            completionHandler([.banner, .sound, .list])
            return
        }
        if let forwardee, forwardee.responds(to: #selector(UNUserNotificationCenterDelegate.userNotificationCenter(_:willPresent:withCompletionHandler:))) {
            forwardee.userNotificationCenter?(center, willPresent: notification, withCompletionHandler: completionHandler)
        } else {
            // What the system does with no delegate at all: nothing shown in the foreground.
            completionHandler([])
        }
    }

    func userNotificationCenter(_ center: UNUserNotificationCenter, openSettingsFor notification: UNNotification?) {
        guard let forwardee, forwardee.responds(to: #selector(UNUserNotificationCenterDelegate.userNotificationCenter(_:openSettingsFor:))) else { return }
        forwardee.userNotificationCenter?(center, openSettingsFor: notification)
    }
}
