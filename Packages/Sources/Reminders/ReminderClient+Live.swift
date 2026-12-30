import Foundation
import UserNotifications

extension ReminderClient {
    /// The system's notifications.
    public static let live = Self(
        access: {
            switch await UNUserNotificationCenter.current().notificationSettings()
                .authorizationStatus
            {
            case .notDetermined: .notAsked
            case .denied: .refused
            default: .allowed
            }
        },
        ask: {
            _ = try await UNUserNotificationCenter.current()
                .requestAuthorization(options: [.alert, .sound])
        },
        replace: { reminders in
            let center = UNUserNotificationCenter.current()
            let requests = reminders.map(request)
            let kept = Set(requests.map(\.identifier))
            let stale = await center.pendingNotificationRequests().map(\.identifier)
                .filter { $0.hasPrefix(prefix) && !kept.contains($0) }
            center.removePendingNotificationRequests(withIdentifiers: stale)
            for request in requests {
                // One already waiting under its identifier is replaced.
                try await center.add(request)
            }
        },
        taps: delegate.taps,
    )

    /// Takes the system's calls about reminders. Called from the app's launch: iOS hands over the
    /// tap that launched the app only to a delegate set before the launch ends.
    public static func listen() {
        UNUserNotificationCenter.current().delegate = delegate
    }

    /// Kept here, since the center holds it weakly.
    private static let delegate = ReminderDelegate()

    fileprivate static let prefix = "workout-reminder."

    private static func request(_ reminder: Reminder) -> UNNotificationRequest {
        let content = UNMutableNotificationContent()
        content.title = reminder.title
        content.body = reminder.body
        content.sound = .default
        return UNNotificationRequest(
            identifier: prefix + reminder.day,
            content: content,
            trigger: UNCalendarNotificationTrigger(dateMatching: reminder.at, repeats: false),
        )
    }
}

private final class ReminderDelegate: NSObject, UNUserNotificationCenterDelegate, Sendable {
    let taps: AsyncStream<Void>
    private let tapped: AsyncStream<Void>.Continuation

    override init() {
        (taps, tapped) = AsyncStream.makeStream()
    }

    // The completion handlers rather than the async forms, whose completion comes off the main
    // thread, where UIKit takes it as a fault.

    /// With the app in front, a reminder shows as it does over any other app: with a delegate
    /// set, iOS otherwise shows none.
    func userNotificationCenter(
        _: UNUserNotificationCenter,
        willPresent _: UNNotification,
        withCompletionHandler present: @escaping (UNNotificationPresentationOptions) -> Void,
    ) {
        present([.banner, .list, .sound])
    }

    func userNotificationCenter(
        _: UNUserNotificationCenter,
        didReceive response: UNNotificationResponse,
        withCompletionHandler done: @escaping () -> Void,
    ) {
        if response.actionIdentifier == UNNotificationDefaultActionIdentifier,
           response.notification.request.identifier.hasPrefix(ReminderClient.prefix)
        {
            tapped.yield()
        }
        done()
    }
}
