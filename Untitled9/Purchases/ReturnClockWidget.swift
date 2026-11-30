//
//  ReturnClockWidget.swift
//  ReturnClock
//

import Foundation
import WidgetKit

/// The link between the app and its Home Screen widget: the kind the widget declares and the reload
/// the app asks for whenever a deadline, a status or a purchase changes.
enum ReturnClockWidget {
    /// Must stay identical to the kind the widget extension declares.
    static let kind = "com.organizationName.ReturnClock.untitled9widgetextension.widget"

    /// Called after the store is saved, so the widget shows the new nearest deadline.
    static func reload() {
        WidgetCenter.shared.reloadTimelines(ofKind: kind)
    }
}
