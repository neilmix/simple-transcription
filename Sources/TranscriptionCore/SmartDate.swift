import Foundation

/// Human-friendly relative dates for the transcript browser:
/// "10:09 AM", "Yesterday at 10:09 AM", "Saturday at 10:09 AM",
/// "2 weeks ago Wednesday at 10:09 AM", "3 months ago …", "1 year ago …".
public enum SmartDate {
    public static func relative(_ date: Date, now: Date = Date(),
                                calendar: Calendar = .current, locale: Locale = .current) -> String {
        let time = formatter(calendar, locale) { $0.timeStyle = .short }.string(from: date)
        let day = calendar.startOfDay(for: date), today = calendar.startOfDay(for: now)
        let days = calendar.dateComponents([.day], from: day, to: today).day ?? 0
        let parts = calendar.dateComponents([.month, .year], from: day, to: today)

        if days <= 0 { return time }
        if days == 1 { return "Yesterday at \(time)" }
        let weekday = formatter(calendar, locale) { $0.dateFormat = "EEEE" }.string(from: date)
        if days < 7 { return "\(weekday) at \(time)" }

        let ago: String
        if let years = parts.year, years > 0 {
            ago = plural(years, "year")
        } else if let months = parts.month, months > 0 {
            ago = plural(months, "month")
        } else {
            // Calendar weeks, so "2 weeks ago Wednesday" means the Wednesday of the week two weeks back.
            let weekStart = { calendar.dateInterval(of: .weekOfYear, for: $0)!.start }
            let weeks = calendar.dateComponents([.day], from: weekStart(day), to: weekStart(today)).day! / 7
            ago = plural(max(1, weeks), "week")
        }
        return "\(ago) ago \(weekday) at \(time)"
    }

    /// e.g. "Wednesday, November 18, 2026 at 10:09 AM".
    public static func full(_ date: Date, calendar: Calendar = .current, locale: Locale = .current) -> String {
        formatter(calendar, locale) {
            $0.dateStyle = .full
            $0.timeStyle = .short
        }.string(from: date)
    }

    private static func plural(_ n: Int, _ unit: String) -> String { "\(n) \(unit)\(n == 1 ? "" : "s")" }

    private static func formatter(_ calendar: Calendar, _ locale: Locale,
                                  _ configure: (DateFormatter) -> Void) -> DateFormatter {
        let f = DateFormatter()
        f.calendar = calendar
        f.timeZone = calendar.timeZone
        f.locale = locale
        configure(f)
        return f
    }
}
