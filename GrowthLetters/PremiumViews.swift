import Charts
import SwiftUI

struct PremiumHero: View {
    var compact = false
    var purchased = false

    var body: some View {
        HStack(spacing: 12) {
            VStack(alignment: .leading, spacing: 7) {
                Text(L.t(purchased ? "status.purchased" : "paywall.title"))
                    .font(.system(compact ? .title3 : .largeTitle, design: .serif).weight(.bold))
                    .accessibilityAddTraits(.isHeader)
                Text(L.t("paywall.subtitle")).font(compact ? .footnote : .subheadline)
                    .foregroundStyle(Theme.accentInk)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .fixedSize(horizontal: false, vertical: true)
            ZStack {
                Circle().fill(.white.opacity(0.55)).frame(width: compact ? 48 : 78)
                Image(systemName: "envelope.fill")
                    .font(compact ? .title2 : .largeTitle)
                    .rotationEffect(.degrees(-12))
                    .foregroundStyle(Theme.accentInk)
                Image(systemName: "heart.circle.fill")
                    .font(compact ? .footnote : .title3)
                    .foregroundStyle(Color(red: 0.66, green: 0.33, blue: 0.30), .white)
                    .offset(x: compact ? 14 : 22, y: compact ? 10 : 17)
            }
            .accessibilityHidden(true)
        }
        .padding(compact ? 17 : 20)
        .background(
            LinearGradient(colors: [Color(red: 0.76, green: 0.82, blue: 0.98),
                                    Color(red: 0.95, green: 0.97, blue: 1)],
                           startPoint: .topLeading, endPoint: .bottomTrailing),
            in: RoundedRectangle(cornerRadius: 20)
        )
        .shadow(color: Theme.ink.opacity(0.08), radius: 12, y: 4)
    }
}

struct PaywallView: View {
    let model: AppModel
    var welcome = false

    private var price: String? {
        if Launch.uiTesting { return "$3.99" }
        return model.products[Launch.proID]?.displayPrice
    }

    var body: some View {
        VStack(spacing: 0) {
            HStack {
                Spacer()
                Button {
                    close()
                } label: {
                    Label(L.t(welcome ? (model.entitlement.purchasedPro ? "paywall.continuePurchased" : "paywall.continueFree")
                        : "action.back"), systemImage: "xmark")
                        .font(.subheadline.weight(.semibold)).padding(.horizontal, 10)
                        .frame(minHeight: 44).contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .foregroundStyle(Theme.accentInk)
                .accessibilityIdentifier(welcome ? "paywall.close" : "nav.back")
            }.padding(.horizontal, 20).frame(maxWidth: 680)

            ScrollView {
                VStack(alignment: .leading, spacing: 20) {
                    PremiumHero()
                    if model.hasPro && !Launch.isFree && !model.entitlement.purchasedPro {
                        Text(L.f("paywall.remaining", model.entitlement.remainingDays(at: model.morning)))
                            .font(.footnote.weight(.semibold)).foregroundStyle(Theme.accentInk)
                    }
                    VStack(spacing: 12) {
                        benefit(L.t("paywall.books"), L.t("paywall.booksBenefit"), "book.closed.fill", Theme.accentInk)
                        benefit(L.t("paywall.kids"), L.t("paywall.kidsBenefit"), "folder.fill", .teal)
                        benefit(L.t("premium.history"), L.t("paywall.historyBenefit"), "clock.arrow.circlepath", .indigo)
                        benefit(L.t("premium.statistics"), L.t("paywall.statsBenefit"), "chart.bar.fill", .teal)
                        benefit(L.t("paywall.incoming"), L.t("paywall.incomingBenefit"), "envelope.fill", .brown)
                        benefit(L.t("premium.advancedReminder"), L.t("paywall.remindersBenefit"), "bell.badge.fill", Theme.accentInk)
                        benefit(L.t("premium.widgets"), L.t("paywall.widgetsBenefit"), "rectangle.grid.2x2.fill", .teal)
                        benefit(L.t("premium.theme"), L.t("paywall.themeBenefit"), "paintpalette.fill", .brown)
                    }
                    .modifier(LetterPaper())
                    comparison
                }
                .padding(.horizontal, 20).padding(.bottom, 18)
                .frame(maxWidth: 680).frame(maxWidth: .infinity)
            }
        }
        .safeAreaInset(edge: .bottom, spacing: 0) { checkout }
        .background(Theme.paper.ignoresSafeArea())
        .task {
            if !model.entitlement.purchasedPro { await model.loadProducts() }
        }
        .alert(L.t("error.title"), isPresented: Binding(get: { welcome && model.error != nil },
            set: { if welcome && !$0 { model.error = nil } })) {
            Button(L.t("action.ok"), role: .cancel) { model.error = nil }
        } message: { Text(model.error ?? "") }
    }

    private var checkout: some View {
        VStack(spacing: 4) {
            if model.entitlement.purchasedPro {
                Action(title: L.t("paywall.continuePurchased"), id: "paywall.unlocked", primary: true, run: close)
                Text(L.t("status.purchased")).font(.footnote).foregroundStyle(Theme.accentInk)
            } else {
                Button { Task { await model.purchase() } } label: {
                    HStack(spacing: 10) {
                        Image(systemName: "lock.open.fill").accessibilityHidden(true)
                        VStack(spacing: 1) {
                            Text(price.map { L.f("paywall.buyPrice", $0) } ?? L.t("paywall.buy"))
                                .font(.headline)
                            Text(L.t("paywall.lifetime")).font(.caption.weight(.semibold))
                        }
                    }
                    .frame(maxWidth: .infinity, minHeight: 52)
                    .padding(.vertical, 3)
                    .foregroundStyle(.white)
                    .background(Theme.accentInk, in: RoundedRectangle(cornerRadius: 14))
                    .opacity(price == nil || model.purchasing ? 0.65 : 1)
                }
                .buttonStyle(.plain)
                .accessibilityIdentifier("paywall.buy")
                .disabled(price == nil || model.purchasing)
                if price == nil && model.productUnavailable {
                    Text(L.t("paywall.priceUnavailable")).font(.caption).foregroundStyle(Theme.muted)
                    TextAction(title: L.t("action.retry"), id: "paywall.retry") { Task { await model.loadProducts() } }
                }
            }
            Text(L.t("paywall.noAds")).font(.caption).foregroundStyle(Theme.muted)
            TextAction(title: L.t("paywall.restore"), id: "paywall.restore") { Task { await model.restorePurchase() } }
                .disabled(model.purchasing)
            if !model.entitlement.purchasedPro, let status = model.status {
                Text(status).font(.footnote).foregroundStyle(Theme.accentInk).accessibilityIdentifier("notice.status")
            }
        }
        .padding(.horizontal, 20).padding(.top, 9)
        .frame(maxWidth: 680).frame(maxWidth: .infinity)
        .background(Theme.paper)
        .overlay(alignment: .top) { Divider() }
    }

    private var comparison: some View {
        VStack(alignment: .leading, spacing: 10) {
            Grid(alignment: .leading, horizontalSpacing: 8, verticalSpacing: 9) {
                GridRow {
                    Color.clear.frame(width: 1, height: 1).accessibilityHidden(true)
                    Text(L.t("paywall.compareFree")).fontWeight(.semibold)
                    Text(L.t("paywall.comparePremium")).fontWeight(.bold).foregroundStyle(Theme.accentInk)
                }
                Divider()
                comparisonRow(L.t("paywall.compareLetters"), L.t("paywall.compareFive"), L.t("paywall.compareUnlimited"))
                comparisonRow(L.t("premium.history"), L.t("paywall.compareRecent"), L.t("paywall.compareAll"))
                comparisonRow(L.t("paywall.compareChildren"), L.t("paywall.compareOne"), L.t("paywall.compareMultiple"))
                comparisonRow(L.t("premium.widgets"), L.t("paywall.compareDefault"), L.t("paywall.compareAll"))
                comparisonRow(L.t("paywall.compareReminders"), L.t("paywall.compareBasic"), L.t("paywall.compareAdvance"))
            }
            .font(.footnote)
        }
        .modifier(LetterPaper(tint: Theme.tint))
    }

    private func comparisonRow(_ title: String, _ free: String, _ premium: String) -> some View {
        GridRow {
            Text(title).fontWeight(.semibold)
            Text(free).foregroundStyle(Theme.muted)
            Text(premium).foregroundStyle(Theme.accentInk)
        }
    }

    private func benefit(_ title: String, _ detail: String, _ icon: String, _ color: Color) -> some View {
        HStack(alignment: .top, spacing: 11) {
            Image(systemName: icon).font(.body.weight(.semibold))
                .foregroundStyle(color)
                .frame(width: 40, height: 40)
                .background(color.opacity(0.13), in: RoundedRectangle(cornerRadius: 11))
                .accessibilityHidden(true)
            VStack(alignment: .leading, spacing: 2) {
                Text(title).font(.subheadline.weight(.semibold))
                Text(detail).font(.footnote).foregroundStyle(Theme.muted)
            }.frame(maxWidth: .infinity, alignment: .leading)
        }
        .accessibilityElement(children: .combine)
    }

    private func close() {
        if welcome { model.welcomePaywall = false }
        else { model.back() }
    }
}

struct LetterHistoryView: View {
    let model: AppModel
    let childID: UUID

    var body: some View {
        if let child = model.state.children.first(where: { $0.id == childID }) {
            DetailPage(model: model, title: L.t("premium.history"), subtitle: child.name) {
                LazyVStack(alignment: .leading, spacing: 10) {
                    ForEach(model.state.letters(for: childID)) { LetterRow(model: model, child: child, letter: $0) }
                }
            }
        }
    }
}

struct LetterStatisticsView: View {
    let model: AppModel
    let childID: UUID

    var body: some View {
        let letters = model.state.letters(for: childID)
        let years = Dictionary(grouping: letters) { $0.day.year }
            .map { (year: $0.key, count: $0.value.count) }.sorted { $0.year < $1.year }
        DetailPage(model: model, title: L.t("premium.statistics"),
                   subtitle: L.f("letters.count", letters.count)) {
            VStack(alignment: .leading, spacing: 12) {
                Text(L.t("statistics.byYear")).font(.headline)
                Chart(years, id: \.year) { point in
                    BarMark(x: .value(L.t("statistics.year"), String(point.year)),
                            y: .value(L.t("statistics.letters"), point.count))
                        .foregroundStyle(Theme.accentInk)
                        .accessibilityLabel(Text(String(point.year)))
                        .accessibilityValue(Text(L.f("letters.count", point.count)))
                }.frame(height: 190)
            }.modifier(LetterPaper())
        }
    }
}
