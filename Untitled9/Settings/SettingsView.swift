//
//  SettingsView.swift
//  ReturnClock
//

import SwiftUI
import SwiftData
import UniformTypeIdentifiers

struct SettingsView: View {
    @Environment(\.modelContext) private var modelContext
    @Query private var purchases: [Purchase]
    @Query private var returnWindows: [ReturnWindow]

    @State private var shareItem: ShareItem?
    @State private var isImporting = false
    @State private var pendingImport: PurchaseBackupFile?
    @State private var showingImportOptions = false
    @State private var activeAction: ActiveAction?
    @AppStorage(ReminderLeadTime.defaultsKey) private var defaultLeadDays: Int = ReminderLeadTime.defaultValue
    @AppStorage(RefundChaseSetting.defaultsKey) private var refundChaseDays: Int = RefundChaseSetting.defaultValue
    @AppStorage(WeeklyDigestSetting.defaultsKey) private var digestEnabled = false
    @AppStorage(WeeklyDigestSetting.weekdayKey) private var digestWeekday: Int = WeeklyDigestSetting.defaultWeekday

    private enum ActiveAction {
        case export
        case restore
        case reminders
    }

    @State private var alertTitle = ""
    @State private var alertMessage = ""
    @State private var showingAlert = false

    private let accent = Color(red: 0.88, green: 0.32, blue: 0.25)
    private let reminderTint = Color(red: 0.85, green: 0.55, blue: 0.15)
    private let privacyTint = Color(red: 0.25, green: 0.6, blue: 0.35)
    private let scheduleTint = Color(red: 0.3, green: 0.45, blue: 0.75)

    private var isWorking: Bool { activeAction != nil }

    private var pendingReminderCount: Int {
        NotificationManager.pendingReminderCount(for: purchases)
    }

    private var pendingRefundChaseCount: Int {
        NotificationManager.pendingRefundChaseCount(for: purchases)
    }

    /// The warranty alerts the rebuild brings back, alongside the deadline reminders and chases.
    private var pendingWarrantyReminderCount: Int {
        NotificationManager.pendingWarrantyReminderCount(for: purchases)
    }

    /// What the Schedule row says: how many alerts are still to come, digest and chases included.
    private var scheduleSubtitle: String {
        let total = pendingReminderCount + pendingRefundChaseCount + (digestEnabled ? 1 : 0)
        guard total > 0 else { return "Nothing scheduled yet" }
        return total == 1 ? "1 alert still to come" : "\(total) alerts still to come"
    }

    private var rebuildSubtitle: String {
        guard !purchases.isEmpty else { return "Nothing to schedule yet" }

        var parts: [String] = []
        if pendingReminderCount > 0 {
            parts.append(pendingReminderCount == 1 ? "1 deadline reminder" : "\(pendingReminderCount) deadline reminders")
        }
        if pendingRefundChaseCount > 0 {
            parts.append(pendingRefundChaseCount == 1 ? "1 refund chase" : "\(pendingRefundChaseCount) refund chases")
        }
        if pendingWarrantyReminderCount > 0 {
            parts.append(pendingWarrantyReminderCount == 1 ? "1 warranty reminder" : "\(pendingWarrantyReminderCount) warranty reminders")
        }
        guard !parts.isEmpty else { return "No reminders left to schedule" }
        return parts.joined(separator: ", ") + " scheduled"
    }

    private var purchaseCountText: String {
        let count = purchases.count
        return "\(count) purchase\(count == 1 ? "" : "s") as one JSON file"
    }

    private var returnWindowsSubtitle: String {
        let count = returnWindows.count
        guard count > 0 else { return "None saved yet" }
        return "\(count) store\(count == 1 ? "" : "s") saved"
    }

    private var archiveSubtitle: String {
        let archived = purchases.filter { $0.isArchived }
        guard !archived.isEmpty else { return "Nothing put away yet" }
        let total = archived.reduce(0) { $0 + $1.price }.formatted(.currency(code: "USD"))
        return archived.count == 1 ? "1 record · \(total)" : "\(archived.count) records · \(total)"
    }

    private var digestFooter: String {
        guard digestEnabled else {
            return "One alert a week with how many deadlines are coming up and the nearest item and store. Turn it on and pick the morning it should arrive."
        }
        let day = WeeklyDigestSetting.label(for: digestWeekday)
        return "An alert on \(day) mornings at 9:00 with how many deadlines fall in the coming week and the nearest item and store. Rebuild Reminders schedules it along with the rest."
    }

    var body: some View {
        NavigationStack {
            List {
                Section {
                    Picker("Default reminder", selection: $defaultLeadDays) {
                        ForEach(ReminderLeadTime.options, id: \.self) { days in
                            Text(ReminderLeadTime.label(for: days)).tag(days)
                        }
                    }

                    Picker("Chase refund after", selection: $refundChaseDays) {
                        ForEach(RefundChaseSetting.options, id: \.self) { days in
                            Text(RefundChaseSetting.label(for: days)).tag(days)
                        }
                    }

                    NavigationLink {
                        AlertsScheduleView()
                    } label: {
                        actionRow(
                            title: "Schedule",
                            subtitle: scheduleSubtitle,
                            systemImage: "bell.and.waves.left.and.right",
                            tint: scheduleTint,
                            showsProgress: false
                        )
                    }

                    Button {
                        rebuildReminders()
                    } label: {
                        actionRow(
                            title: "Rebuild Reminders",
                            subtitle: rebuildSubtitle,
                            systemImage: "bell.badge",
                            tint: reminderTint,
                            showsProgress: activeAction == .reminders
                        )
                    }
                    .disabled(isWorking)
                } header: {
                    Text("Reminders")
                } footer: {
                    Text("New purchases are reminded this many days before their deadline, and a return you mark sent back is chased for its refund this many days afterwards. Each purchase keeps its own lead time, and editing a deadline reschedules that purchase's reminder. Rebuild Reminders clears every alert this app scheduled and schedules them again from your purchases.")
                }

                Section {
                    Toggle("Send a weekly digest", isOn: $digestEnabled)

                    if digestEnabled {
                        Picker("Day", selection: $digestWeekday) {
                            ForEach(WeeklyDigestSetting.weekdayOptions, id: \.self) { weekday in
                                Text(WeeklyDigestSetting.label(for: weekday)).tag(weekday)
                            }
                        }
                    }
                } header: {
                    Text("Weekly digest")
                } footer: {
                    Text(digestFooter)
                }

                Section {
                    NavigationLink {
                        ReturnWindowsView()
                    } label: {
                        actionRow(
                            title: "Return Windows",
                            subtitle: returnWindowsSubtitle,
                            systemImage: "calendar.badge.clock",
                            tint: accent,
                            showsProgress: false
                        )
                    }
                } header: {
                    Text("Deadlines")
                } footer: {
                    Text("Save how many days each store allows for returns. When you pick that store on a purchase, its deadline is filled in from the purchase date, and you can still change it.")
                }

                Section {
                    NavigationLink {
                        ArchiveView()
                    } label: {
                        actionRow(
                            title: "Archive",
                            subtitle: archiveSubtitle,
                            systemImage: "archivebox",
                            tint: privacyTint,
                            showsProgress: false
                        )
                    }
                } header: {
                    Text("History")
                } footer: {
                    Text("Purchases you kept, and returns whose refund already arrived, can be put away from their detail or their menu on Home. They leave Home and stop their reminders, but stay here, stay searchable and travel in your backup.")
                }

                Section {
                    HStack(alignment: .top, spacing: 12) {
                        Image(systemName: "lock.shield.fill")
                            .font(.system(size: 15, weight: .semibold))
                            .foregroundStyle(.white)
                            .frame(width: 30, height: 30)
                            .background(privacyTint, in: RoundedRectangle(cornerRadius: 8))

                        VStack(alignment: .leading, spacing: 4) {
                            Text("Nothing leaves your iPhone")
                                .font(.subheadline.weight(.semibold))
                            Text("Purchases, notes and receipt photos live in this app on this device. There is no account, no sync and no server. Reminders are local notifications iOS delivers for you, so they still arrive without a connection. Deleting the app deletes everything, so export a backup first if you need to keep it.")
                                .font(.caption)
                                .foregroundStyle(.secondary)
                                .fixedSize(horizontal: false, vertical: true)
                        }
                    }
                    .padding(.vertical, 2)
                } header: {
                    Text("On This Device")
                }

                Section {
                    Button {
                        exportBackup()
                    } label: {
                        actionRow(
                            title: "Export Backup",
                            subtitle: purchases.isEmpty ? "Nothing to export yet" : purchaseCountText,
                            systemImage: "square.and.arrow.up",
                            tint: accent,
                            showsProgress: activeAction == .export
                        )
                    }
                    .disabled(purchases.isEmpty || isWorking)

                    Button {
                        isImporting = true
                    } label: {
                        actionRow(
                            title: "Import Backup",
                            subtitle: "Restore purchases from a backup file",
                            systemImage: "square.and.arrow.down",
                            tint: Color(red: 0.3, green: 0.45, blue: 0.75),
                            showsProgress: activeAction == .restore
                        )
                    }
                    .disabled(isWorking)
                } header: {
                    Text("Backup & Restore")
                } footer: {
                    Text("One file with every purchase, its note and its receipt photos, so you can move your records to another device. The file is not encrypted, so keep it somewhere safe.")
                }
            }
            .navigationTitle("Settings")
            .onAppear {
                if !ReminderLeadTime.options.contains(defaultLeadDays) {
                    defaultLeadDays = ReminderLeadTime.defaultValue
                }
                if !RefundChaseSetting.options.contains(refundChaseDays) {
                    refundChaseDays = RefundChaseSetting.defaultValue
                }
                if !WeeklyDigestSetting.weekdayOptions.contains(digestWeekday) {
                    digestWeekday = WeeklyDigestSetting.defaultWeekday
                }
            }
            .onChange(of: digestEnabled) { _, _ in
                scheduleDigest()
            }
            .onChange(of: digestWeekday) { _, _ in
                scheduleDigest()
            }
            .sheet(item: $shareItem) { item in
                ShareSheet(items: [item.url])
            }
            .fileImporter(
                isPresented: $isImporting,
                allowedContentTypes: [.json],
                allowsMultipleSelection: false
            ) { result in
                handleSelection(result)
            }
            .confirmationDialog(importTitle, isPresented: $showingImportOptions, titleVisibility: .visible) {
                Button("Merge with Existing Purchases") { runImport(mode: .merge) }
                Button("Replace All Purchases", role: .destructive) { runImport(mode: .replace) }
                Button("Cancel", role: .cancel) { pendingImport = nil }
            } message: {
                Text("Merging keeps what is already on this device and skips matching purchases. Replacing removes every current purchase first.")
            }
            .alert(alertTitle, isPresented: $showingAlert) {
                Button("OK", role: .cancel) {}
            } message: {
                Text(alertMessage)
            }
        }
    }

    private var importTitle: String {
        let count = pendingImport?.purchases.count ?? 0
        return "Import \(count) purchase\(count == 1 ? "" : "s")?"
    }

    private func actionRow(title: String, subtitle: String, systemImage: String, tint: Color, showsProgress: Bool) -> some View {
        HStack(spacing: 12) {
            Image(systemName: systemImage)
                .font(.system(size: 15, weight: .semibold))
                .foregroundStyle(.white)
                .frame(width: 30, height: 30)
                .background(tint, in: RoundedRectangle(cornerRadius: 8))

            VStack(alignment: .leading, spacing: 2) {
                Text(title)
                    .font(.body.weight(.medium))
                    .foregroundStyle(.primary)
                Text(subtitle)
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }

            Spacer(minLength: 8)

            if showsProgress {
                ProgressView()
            }
        }
        .contentShape(Rectangle())
        .padding(.vertical, 2)
    }

    // MARK: Actions

    private func exportBackup() {
        activeAction = .export
        let snapshot = purchases

        Task { @MainActor in
            defer { activeAction = nil }
            do {
                let url = try BackupService.makeBackupFile(from: snapshot)
                shareItem = ShareItem(url: url)
            } catch {
                presentAlert("Export Failed", error.localizedDescription)
            }
        }
    }

    private func handleSelection(_ result: Result<[URL], Error>) {
        switch result {
        case .success(let urls):
            guard let url = urls.first else { return }
            do {
                let backup = try BackupService.readBackup(from: url)
                guard !backup.purchases.isEmpty else {
                    presentAlert("Nothing to Import", "That backup file does not contain any purchases.")
                    return
                }
                pendingImport = backup
                Task { @MainActor in
                    // Let the document picker finish dismissing before the dialog comes up.
                    try? await Task.sleep(nanoseconds: 350_000_000)
                    showingImportOptions = true
                }
            } catch {
                presentAlert("Import Failed", error.localizedDescription)
            }
        case .failure(let error):
            presentAlert("Import Failed", error.localizedDescription)
        }
    }

    private func runImport(mode: BackupImportMode) {
        guard let backup = pendingImport else { return }
        pendingImport = nil
        activeAction = .restore

        Task { @MainActor in
            defer { activeAction = nil }
            await NotificationManager.requestPermissionIfNeeded()
            do {
                let result = try BackupService.apply(backup, mode: mode, in: modelContext)
                var message = "\(result.imported) purchase\(result.imported == 1 ? "" : "s") imported."
                if result.skipped > 0 {
                    message += " \(result.skipped) that \(result.skipped == 1 ? "was" : "were") already on this device \(result.skipped == 1 ? "was" : "were") skipped."
                }
                presentAlert("Import Complete", message)
            } catch {
                presentAlert("Import Failed", error.localizedDescription)
            }
        }
    }

    private func presentAlert(_ title: String, _ message: String) {
        alertTitle = title
        alertMessage = message
        showingAlert = true
    }

    /// Schedules the weekly digest from the switch and the weekday picker, and clears every digest
    /// still waiting when the switch is off.
    private func scheduleDigest() {
        let snapshot = purchases
        let enabled = digestEnabled
        let weekday = digestWeekday

        Task { @MainActor in
            // Write the choice out before the scheduler reads it back from the settings.
            UserDefaults.standard.set(enabled, forKey: WeeklyDigestSetting.defaultsKey)
            UserDefaults.standard.set(weekday, forKey: WeeklyDigestSetting.weekdayKey)

            guard enabled else {
                await NotificationManager.cancelWeeklyDigest()
                return
            }

            await NotificationManager.requestPermissionIfNeeded()

            // A digest nobody can be told about would leave the switch looking on for nothing.
            guard await NotificationManager.canDeliverNotifications() else {
                digestEnabled = false
                UserDefaults.standard.set(false, forKey: WeeklyDigestSetting.defaultsKey)
                await NotificationManager.cancelWeeklyDigest()
                presentAlert(
                    "Notifications Are Off",
                    "ReturnClock can only send the weekly digest when notifications are allowed. Turn them on in Settings > Notifications > ReturnClock, then turn the digest on again."
                )
                return
            }

            await NotificationManager.scheduleWeeklyDigest(for: snapshot)
        }
    }

    private func rebuildReminders() {
        guard activeAction == nil else { return }
        activeAction = .reminders

        Task { @MainActor in
            defer { activeAction = nil }

            await NotificationManager.requestPermissionIfNeeded()

            guard await NotificationManager.canDeliverNotifications() else {
                presentAlert(
                    "Notifications Are Off",
                    "ReturnClock can only remind you when notifications are allowed. Turn them on in Settings > Notifications > ReturnClock, then try again."
                )
                return
            }

            let scheduled = await NotificationManager.rebuildReminders(for: purchases)
            try? modelContext.save()

            if scheduled == 0 {
                presentAlert(
                    "Reminders Rebuilt",
                    "There is nothing to schedule right now. Kept purchases and returns whose refund already arrived don't get reminders, and a deadline already inside its reminder window has no morning left to alert on."
                )
            } else {
                presentAlert(
                    "Reminders Rebuilt",
                    "\(scheduled) reminder\(scheduled == 1 ? "" : "s") scheduled, refund chases and warranty alerts included."
                )
            }
        }
    }
}

// MARK: - Share sheet

struct ShareItem: Identifiable {
    let id = UUID()
    let url: URL
}

struct ShareSheet: UIViewControllerRepresentable {
    let items: [Any]

    func makeUIViewController(context: Context) -> UIActivityViewController {
        UIActivityViewController(activityItems: items, applicationActivities: nil)
    }

    func updateUIViewController(_ uiViewController: UIActivityViewController, context: Context) {}
}

#Preview {
    SettingsView()
        .modelContainer(for: [Purchase.self, ReturnWindow.self], inMemory: true)
}
