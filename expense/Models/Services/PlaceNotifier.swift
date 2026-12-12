//  PlaceNotifier.swift
//  expense

import Foundation
import Observation
import UserNotifications

nonisolated enum SetupKeys {
    static let shortcutConnected = "shortcutConnected"
}

@Observable
final class PlacePrompt {
    static let shared = PlacePrompt()
    var merchantKey: String?
}

nonisolated enum PlaceNotifier {
    static let keyField = "merchantKey"

    @discardableResult
    static func requestPermission() async -> Bool {
        (try? await UNUserNotificationCenter.current().requestAuthorization(options: [.alert, .sound])) ?? false
    }

    static func notifyNewPlace(name: String, key: String, amountText: String?) async {
        let content = UNMutableNotificationContent()
        content.title = "New place: \(name)"
        content.body = amountText.map { "You spent \($0) here. Tap to choose a category." }
            ?? "Tap to choose a category."
        content.sound = .default
        content.userInfo = [keyField: key]
        let request = UNNotificationRequest(identifier: "place-\(key)", content: content, trigger: nil)
        try? await UNUserNotificationCenter.current().add(request)
    }
}

nonisolated struct PaymentReminder: Sendable, Hashable {
    let id: String
    let cardName: String
    let minimumText: String
    let dueDate: Date
}

nonisolated enum PaymentNotifier {
    static let reminderHour = 9

    static func schedule(_ reminders: [PaymentReminder]) async {
        let center = UNUserNotificationCenter.current()
        let calendar = Calendar.current
        for reminder in reminders {
            guard
                let day = calendar.date(byAdding: .day, value: -1, to: reminder.dueDate),
                let dayBefore = calendar.date(bySettingHour: reminderHour, minute: 0, second: 0, of: day),
                let dueMorning = calendar.date(bySettingHour: reminderHour, minute: 0, second: 0, of: reminder.dueDate)
            else { continue }
            // Late statements still get a due-day reminder.
            let fireDate = dayBefore > .now ? dayBefore : dueMorning
            guard fireDate > .now else { continue }

            let content = UNMutableNotificationContent()
            content.title = "Pay your credit card tomorrow"
            content.body = "\(reminder.cardName): minimum \(reminder.minimumText) is due \(reminder.dueDate.formatted(.dateTime.day().month(.abbreviated)))."
            content.sound = .default
            let parts = calendar.dateComponents([.year, .month, .day, .hour, .minute], from: fireDate)
            let trigger = UNCalendarNotificationTrigger(dateMatching: parts, repeats: false)
            try? await center.add(UNNotificationRequest(identifier: reminder.id, content: content, trigger: trigger))
        }
    }

    static func cancel(_ ids: [String]) {
        guard !ids.isEmpty else { return }
        UNUserNotificationCenter.current().removePendingNotificationRequests(withIdentifiers: ids)
    }
}

nonisolated final class NotificationDelegate: NSObject, UNUserNotificationCenterDelegate, Sendable {
    static let shared = NotificationDelegate()

    func userNotificationCenter(
        _ center: UNUserNotificationCenter,
        willPresent notification: UNNotification
    ) async -> UNNotificationPresentationOptions {
        [.banner, .list, .sound]
    }

    func userNotificationCenter(
        _ center: UNUserNotificationCenter,
        didReceive response: UNNotificationResponse
    ) async {
        guard let key = response.notification.request.content.userInfo[PlaceNotifier.keyField] as? String else { return }
        await MainActor.run { PlacePrompt.shared.merchantKey = key }
    }
}
