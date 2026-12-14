import Foundation
import Funnelbase

/// An event's properties or a person's traits, for a caller that cannot hand over a Swift
/// dictionary: each value is set with the method for its type.
///
/// A plain dictionary would not do. Seen from Objective-C every number and every boolean is an
/// `NSNumber`, and the Swift API tells them apart by casting, so an integer `1` or a double `1.0`
/// set from Kotlin/Native would be read as `true`. Here the caller says what the value is, and it
/// is handed to the Swift API as the Swift type that goes out that way.
///
/// ```objc
/// FunnelbaseValues *values = [FunnelbaseValues new];
/// [values setString:@"AAPL" forKey:@"symbol"];
/// [values setDouble:412.8 forKey:@"price"];
/// [FunnelbaseAnalytics track:@"instrument_viewed" properties:values];
/// ```
///
/// Setting a key again replaces its value. Not for use from several threads at once.
@objc(FunnelbaseValues)
public final class FunnelbaseValues: NSObject {

    /// What the Swift API is called with.
    internal private(set) var values: [String: Any?] = [:]

    @objc public override init() {
        super.init()
    }

    @objc(setString:forKey:)
    public func setString(_ value: String, forKey key: String) {
        values[key] = value
    }

    /// A whole number, sent without a fraction.
    @objc(setInteger:forKey:)
    public func setInteger(_ value: Int64, forKey key: String) {
        values[key] = Int(value)
    }

    @objc(setDouble:forKey:)
    public func setDouble(_ value: Double, forKey key: String) {
        values[key] = value
    }

    @objc(setBool:forKey:)
    public func setBool(_ value: Bool, forKey key: String) {
        values[key] = value
    }

    /// A calendar day with no time and no zone, sent as `YYYY-MM-DD`: `AnalyticsDay` in Swift.
    @objc(setDayWithYear:month:day:forKey:)
    public func setDay(year: Int, month: Int, day: Int, forKey key: String) {
        values[key] = AnalyticsDay(year: year, month: month, day: day)
    }

    /// An exact moment, sent in UTC with `Z` to the millisecond: a `Date` in Swift.
    @objc(setMoment:forKey:)
    public func setMoment(_ value: Date, forKey key: String) {
        values[key] = value
    }

    /// The same, from milliseconds since 1970 in UTC, for a caller whose own clock type is not
    /// `NSDate`. The millisecond given is the millisecond sent.
    @objc(setMomentWithMillisecondsSince1970:forKey:)
    public func setMoment(millisecondsSince1970 millis: Int64, forKey key: String) {
        // Half a millisecond in: seconds as a `Double` cannot hold every millisecond exactly, and
        // the SDK rounds a moment down, so .123 could otherwise go out as .122.
        values[key] = Date(timeIntervalSince1970: (Double(millis) + 0.5) / 1000)
    }

    /// Takes a key back out.
    @objc(removeValueForKey:)
    public func removeValue(forKey key: String) {
        values.removeValue(forKey: key)
    }

    @objc public var count: Int { values.count }
}
