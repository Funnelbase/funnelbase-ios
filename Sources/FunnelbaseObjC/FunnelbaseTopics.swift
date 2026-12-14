import Foundation
import Funnelbase

/// `TopicChoice`: one notification topic and this person's choice on it.
@objc(FunnelbaseTopicChoice)
public final class FunnelbaseTopicChoice: NSObject {

    @objc public let key: String
    @objc public let name: String
    @objc public let topicDescription: String?
    /// Always an answer: the stored choice when there is one, else the topic's default.
    @objc public let subscribed: Bool
    /// False when the person never touched it.
    @objc public let chosen: Bool

    internal init(_ choice: TopicChoice) {
        key = choice.key
        name = choice.name
        topicDescription = choice.description
        subscribed = choice.subscribed
        chosen = choice.chosen
        super.init()
    }
}

/// `Analytics.topics`, for callers that cannot use Swift.
@objc(FunnelbaseTopics)
public final class FunnelbaseTopics: NSObject {

    /// The domain of the error `fetch` answers with.
    @objc public static let errorDomain = "FunnelbaseTopicsError"
    /// `Analytics.initialize` has not run.
    @objc public static let errorNotInitialized = 1
    /// The server answered, but not with a list. The status is in `userInfo` under `errorStatusKey`.
    @objc public static let errorHttp = 2
    /// No answer at all: offline, a timeout, a refused connection.
    @objc public static let errorNetwork = 3
    /// An answer that was not the documented shape.
    @objc public static let errorMalformed = 4
    @objc public static let errorStatusKey = "status"

    @available(*, unavailable)
    public override init() {
        super.init()
    }

    /// `Analytics.topics.set`.
    @objc(setTopic:subscribed:)
    public static func set(_ key: String, subscribed: Bool) {
        Analytics.topics.set(key, subscribed: subscribed)
    }

    /// `Analytics.topics.fetch`. The completion runs on the main queue with the topics or an
    /// error, never both.
    @objc(fetchWithCompletion:)
    public static func fetch(completion: @escaping ([FunnelbaseTopicChoice]?, NSError?) -> Void) {
        Analytics.topics.fetch { result in
            switch result {
            case .success(let choices): completion(choices.map(FunnelbaseTopicChoice.init), nil)
            case .failure(let error): completion(nil, nsError(error))
            }
        }
    }

    internal static func nsError(_ error: Error) -> NSError {
        var info: [String: Any] = [:]
        let code: Int
        switch error as? TopicsError {
        case .notInitialized:
            code = errorNotInitialized
            info[NSLocalizedDescriptionKey] = "Analytics.initialize has not run"
        case .http(let status):
            code = errorHttp
            info[errorStatusKey] = status
            info[NSLocalizedDescriptionKey] = "The server answered \(status)"
        case .network(let reason):
            code = errorNetwork
            info[NSLocalizedDescriptionKey] = reason
        case .malformed, .none:
            code = errorMalformed
            info[NSLocalizedDescriptionKey] = "The answer was not a list of topics"
        }
        return NSError(domain: errorDomain, code: code, userInfo: info)
    }
}
