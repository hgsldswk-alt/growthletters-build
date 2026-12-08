import SwiftUI
import UniformTypeIdentifiers

struct SettingsView: View {
    static var feedbackURL: URL {
        let version = Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String ?? ""
        return URL(string: "mailto:2522855586@qq.com?subject=Letters%20to%20My%20Child%20\(version)%20Feedback")!
    }

    let model: AppModel
    @State private var restorePicker = false

    var body: some View {
        DetailPage(model: model, title: L.t("settings.title")) {
            if !Launch.isFree {
                Button { model.showPaywall() } label: {
                    PremiumHero(compact: true, purchased: model.entitlement.purchasedPro)
                }
                .buttonStyle(.plain)
                .accessibilityIdentifier("settings.paywall")
                Action(title: L.t("paywall.restore"), id: "settings.purchaseRestore") { Task { await model.restorePurchase() } }
                    .disabled(model.purchasing)
            }

            VStack(alignment: .leading, spacing: 8) {
                Text(L.t("settings.freeChild")).font(.headline)
                Text(L.t("settings.freeChildHelp")).font(.subheadline).foregroundStyle(Theme.muted)
                Picker(L.t("settings.freeChild"), selection: Binding(get: { model.state.primaryID }, set: { child in
                    Task { await model.setPrimary(child) }
                })) {
                    ForEach(model.state.children) { Text($0.name).tag($0.id) }
                }.accessibilityIdentifier("settings.primary").frame(minHeight: 44)
            }.modifier(LetterPaper())

            VStack(alignment: .leading, spacing: 8) {
                Toggle(L.t("settings.milestones"), isOn: Binding(get: { model.state.milestonePrompts }, set: { value in
                    Task { await model.setMilestones(value) }
                })).accessibilityIdentifier("settings.milestones").frame(minHeight: 44)
                Divider()
                Toggle(L.t("settings.widget"), isOn: Binding(get: { model.state.widgetEnabled }, set: { value in
                    Task { await model.setWidget(value) }
                })).accessibilityIdentifier("settings.widget").frame(minHeight: 44)
                Text(L.t("settings.widgetHelp")).font(.caption).foregroundStyle(Theme.muted)
            }.modifier(LetterPaper())

            VStack(alignment: .leading, spacing: 5) {
                Text(L.t("premium.theme")).font(.headline)
                theme("classic", label: L.t("settings.themeClassic"))
                theme("rose", label: L.t("settings.themeRose"))
                theme("sage", label: L.t("settings.themeSage"))
            }.modifier(LetterPaper())

            VStack(alignment: .leading, spacing: 5) {
                Text(L.t("premium.widgets")).font(.headline)
                Action(title: L.t("settings.widgetClassic"), id: "widget.classic") { model.requestWidget("classic") }
                Action(title: L.t("settings.widgetWide"), id: "widget.wide") { model.requestWidget("wide") }
                Action(title: L.t("settings.widgetAlbum"), id: "widget.album") { model.requestWidget("album") }
                Action(title: L.t("settings.widgetLock"), id: "widget.lock") { model.requestWidget("lock") }
                if model.state.widgetEnabled {
                    Text(L.t("settings.widgetAdd")).font(.caption).foregroundStyle(Theme.muted)
                }
            }.modifier(LetterPaper())

            VStack(spacing: 9) {
                Action(title: L.t("settings.backup"), id: "settings.backup") { model.requestBackup() }
                    .disabled(model.exporting)
                Action(title: L.t("settings.restore"), id: "settings.restore") {
                    if Launch.uiTesting && Launch.args.contains("-fixture-restore") { Task { await model.openFixtureBackup() } }
                    else { restorePicker = true }
                }
                    .disabled(model.exporting || model.writing)
                if model.exporting {
                    ProgressView().accessibilityLabel(L.t("status.loading"))
                    TextAction(title: L.t("action.cancel"), id: "backup.cancel") { model.cancelExport() }
                }
                if let restore = model.restorePreview {
                    Text(L.f("settings.restoreCount", restore.manifest.children.count, restore.manifest.letters.count))
                        .font(.subheadline)
                    Text(L.t("settings.restoreHelp")).font(.caption).foregroundStyle(Theme.muted)
                    Action(title: L.t("settings.merge"), id: "settings.merge", primary: true) { Task { await model.restoreBackup() } }
                        .disabled(model.writing)
                    TextAction(title: L.t("action.cancel"), id: "restore.cancel") { model.restorePreview = nil }
                }
            }.modifier(LetterPaper())

            Text(L.t("settings.privacy")).font(.footnote).foregroundStyle(Theme.muted)
            VStack(alignment: .leading, spacing: 2) {
                Link(L.t("settings.feedback"), destination: Self.feedbackURL)
                    .font(.subheadline.weight(.semibold)).foregroundStyle(Theme.accentInk)
                    .frame(minHeight: 44).accessibilityIdentifier("settings.feedback")
                Text("2522855586@qq.com").font(.caption).foregroundStyle(Theme.muted)
            }
        }
        .fileImporter(isPresented: $restorePicker, allowedContentTypes: [.zip]) { result in
            switch result {
            case .success(let url): Task { await model.prepareRestore(url) }
            case .failure(let error):
                if (error as NSError).code != NSUserCancelledError { model.error = GrowthError.invalid.message }
            }
        }
    }

    private func theme(_ name: String, label: String) -> some View {
        Button { model.requestTheme(name) } label: {
            HStack {
                Circle().fill(LetterPalette(name).accent).frame(width: 22, height: 22).accessibilityHidden(true)
                Text(label)
                Spacer()
                if model.themeChoice == name { Image(systemName: "checkmark").accessibilityHidden(true) }
                else if name != "classic" && !model.hasPro { Image(systemName: "lock").accessibilityHidden(true) }
            }
            .frame(minHeight: 44).contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityIdentifier("theme.\(name)")
        .accessibilityAddTraits(model.themeChoice == name ? .isSelected : [])
    }
}

struct ReminderView: View {
    enum Preset: String, CaseIterable, Identifiable {
        case birthday, eighteen, graduation
        var id: String { rawValue }
    }

    let model: AppModel
    @State private var selected = Preset.birthday
    @State private var day = CivilDay.today
    @State private var enabled = true
    @State private var editingCustom = false
    @State private var hasDefault = false
    @State private var earlyDays: Set<Int> = []

    private var birthday: CivilDay? { model.active.birthday }
    private var existing: OpeningReminder? { model.state.reminders[model.active.id] }

    var body: some View {
        DetailPage(model: model, title: L.t("reminder.title"), subtitle: L.f("child.for", model.active.name)) {
            if !model.hasPro && model.active.id != model.state.primaryID {
                if let existing { Text(L.f("reminder.scheduled", existing.day.display)).modifier(LetterPaper()) }
                Text(L.t("reminder.locked")).foregroundStyle(Theme.muted)
                Action(title: L.t("paywall.title"), id: "reminder.unlock", primary: true) { model.showPaywall() }
                if existing != nil { removeButton }
            } else {
                VStack(spacing: 8) {
                    ForEach(Preset.allCases) { preset in
                        let unavailable = preset != .graduation && (birthday == nil ||
                            (preset == .eighteen && eighteenPassed))
                        Button { choose(preset) } label: {
                            HStack {
                                Text(L.t("reminder.\(preset.rawValue)")).font(.subheadline.weight(.semibold))
                                Spacer()
                                if selected == preset { Image(systemName: "checkmark").accessibilityHidden(true) }
                            }.padding(.horizontal, 12).frame(minHeight: 46)
                                .background(selected == preset ? Theme.tint : Theme.sheet, in: RoundedRectangle(cornerRadius: 10))
                                .contentShape(Rectangle())
                        }
                        .buttonStyle(.plain)
                        .accessibilityIdentifier("reminder.\(preset.rawValue)")
                        .accessibilityAddTraits(selected == preset ? .isSelected : [])
                        .accessibilityHint(preset == .eighteen && eighteenPassed ? L.t("reminder.eighteenPassed") : "")
                        .disabled(unavailable)
                        .opacity(unavailable ? 0.45 : 1)
                    }
                }.modifier(LetterPaper())
                if birthday == nil { Text(L.t("reminder.noBirthday")).font(.caption).foregroundStyle(Theme.muted) }
                if eighteenPassed {
                    Text(L.t("reminder.eighteenPassed")).font(.caption).foregroundStyle(Theme.muted)
                        .accessibilityIdentifier("reminder.eighteen.reason")
                }
                VStack(alignment: .leading, spacing: 8) {
                    if editingCustom {
                        CivilDatePicker(title: L.t("reminder.date"), day: $day, id: "reminder.date",
                                        range: model.today.date()...CivilDay(2199, 12, 31).date())
                            .datePickerStyle(.graphical)
                    } else {
                        Text(day.display).font(.headline).accessibilityIdentifier("reminder.selectedDay")
                    }
                    Toggle(L.t("reminder.notify"), isOn: $enabled)
                        .frame(minHeight: 44)
                        .accessibilityIdentifier("reminder.notify")
                    if enabled {
                        Divider()
                        Text(L.t("premium.advancedReminder")).font(.subheadline.weight(.semibold))
                        advanceToggle(1, title: L.t("reminder.dayBefore"))
                        advanceToggle(7, title: L.t("reminder.weekBefore"))
                    }
                }.modifier(LetterPaper())
                Action(title: L.t("reminder.save"), id: "reminder.save", primary: true) {
                    model.requestReminder(day, enabled: enabled, earlyDays: enabled ? earlyDays : [])
                }.disabled(model.writing || !hasDefault || day < model.today)
                if existing != nil { removeButton }
            }
        }
        .onAppear {
            if let existing {
                day = existing.day
                enabled = existing.enabled
                earlyDays = existing.earlyDays ?? []
                selected = presetDate(.birthday) == day ? .birthday :
                    (!eighteenPassed && presetDate(.eighteen) == day ? .eighteen : .graduation)
                editingCustom = selected == .graduation
                hasDefault = true
            } else {
                choose(birthday == nil ? .graduation : .birthday)
            }
        }
    }

    private var removeButton: some View {
        TextAction(title: L.t("reminder.remove"), id: "reminder.remove") {
            let id = model.active.id
            Task { await model.saveReminder(nil, enabled: false, target: id) }
        }.disabled(model.writing)
    }

    private func advanceToggle(_ lead: Int, title: String) -> some View {
        let available = day.addingDays(-lead) >= model.today
        return Toggle(title, isOn: Binding(get: { earlyDays.contains(lead) && available }, set: { value in
            if value { earlyDays.insert(lead) } else { earlyDays.remove(lead) }
        }))
        .disabled(!available)
        .frame(minHeight: 44)
        .accessibilityIdentifier("reminder.early.\(lead)")
    }

    private var eighteenPassed: Bool {
        presetDate(.eighteen).map { $0 < model.today } ?? false
    }

    private func choose(_ preset: Preset) {
        selected = preset
        editingCustom = preset == .graduation
        if let date = presetDate(preset) {
            day = date
            hasDefault = true
        } else if preset == .graduation {
            day = max(model.today, day)
            hasDefault = true
        }
    }

    private func presetDate(_ preset: Preset) -> CivilDay? {
        guard let birthday else { return nil }
        switch preset {
        case .birthday:
            let current = birthday.anniversary(model.today.year)
            return current > model.today ? current : birthday.anniversary(model.today.year + 1)
        case .eighteen: return birthday.anniversary(birthday.year + 18)
        case .graduation: return nil
        }
    }
}
