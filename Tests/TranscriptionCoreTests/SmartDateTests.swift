import Foundation
import Testing
@testable import TranscriptionCore

@Suite struct SmartDateTests {
    let tz = TimeZone(identifier: "America/Chicago")!
    let locale = Locale(identifier: "en_US")

    var calendar: Calendar {
        var c = Calendar(identifier: .gregorian)
        c.timeZone = tz
        return c
    }

    func date(_ s: String) -> Date {
        let f = DateFormatter()
        f.locale = Locale(identifier: "en_US_POSIX")
        f.timeZone = tz
        f.dateFormat = "yyyy-MM-dd HH:mm"
        return f.date(from: s)!
    }

    // "Now" is Monday 2026-11-30 15:00.
    func smart(_ s: String) -> String {
        SmartDate.relative(date(s), now: date("2026-11-30 15:00"), calendar: calendar, locale: locale)
            .replacingOccurrences(of: "\u{202F}", with: " ")
    }

    @Test func today() { #expect(smart("2026-11-30 10:09") == "10:09 AM") }
    @Test func earlyToday() { #expect(smart("2026-11-30 00:05") == "12:05 AM") }
    @Test func yesterday() { #expect(smart("2026-11-29 22:09") == "Yesterday at 10:09 PM") }
    @Test func thisPastWeek() {
        #expect(smart("2026-11-28 10:09") == "Saturday at 10:09 AM")
        #expect(smart("2026-11-24 10:09") == "Tuesday at 10:09 AM")
    }
    @Test func oneWeekAgo() { #expect(smart("2026-11-23 10:09") == "1 week ago Monday at 10:09 AM") }
    @Test func twoWeeksAgo() { #expect(smart("2026-11-18 10:09") == "2 weeks ago Wednesday at 10:09 AM") }
    @Test func monthsAgo() { #expect(smart("2026-08-12 10:09") == "3 months ago Wednesday at 10:09 AM") }
    @Test func yearsAgo() {
        #expect(smart("2025-10-01 10:09") == "1 year ago Wednesday at 10:09 AM")
        #expect(smart("2023-11-29 10:09") == "3 years ago Wednesday at 10:09 AM")
    }
    @Test func futureTreatedAsToday() { #expect(smart("2026-11-30 16:00") == "4:00 PM") }

    @Test func fullDate() {
        let s = SmartDate.full(date("2026-11-18 10:09"), calendar: calendar, locale: locale)
            .replacingOccurrences(of: "\u{202F}", with: " ")
        #expect(s == "Wednesday, November 18, 2026 at 10:09 AM")
    }
}
