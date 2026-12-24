import SwiftUI

/// Home's Get More: a bottom sheet with the monthly plan as a ticket, and the rewarded ad as the
/// other way to get rewrites. Attach it with `.premiumOffer(_:isPresented:rewritesLeft:onWatchAd:)`.
private struct PremiumOfferSheet: View {
    let offer: PremiumOffer
    let rewritesLeft: Int
    /// The home indicator's space, under the links.
    let bottomInset: CGFloat
    let onWatchAd: @MainActor () -> Void
    let onPurchased: @MainActor () -> Void
    let onClose: @MainActor () -> Void

    @State private var alert: PremiumAlert?
    @State private var webPage: WebPage?
    @State private var dragOffset: CGFloat = 0

    private let store = PremiumStore.shared

    private var isBusy: Bool { store.isPurchasing || store.isRestoring }

    var body: some View {
        VStack(spacing: 0) {
            header
                .padding(.trailing, Layout.closeSize)
            PremiumOfferTicket(offer: offer)
                .padding(.top, Layout.headerToTicket)
            features
                .padding(.top, Layout.ticketToFeatures)
            continueButton
                .padding(.top, Layout.featuresToButton)
            watchAdButton
                .padding(.top, Layout.buttonSpacing)
            terms
                .padding(.top, Layout.buttonToTerms)
            links
        }
        .padding(.horizontal, Layout.horizontal)
        .padding(.top, Layout.top)
        .padding(.bottom, max(bottomInset, Layout.minimumBottom))
        .background { background }
        .overlay(alignment: .top) {
            Capsule()
                .fill(AppColor.offerGrabber)
                .frame(width: Layout.grabberSize.width, height: Layout.grabberSize.height)
                .padding(.top, Layout.grabberTop)
                .accessibilityHidden(true)
        }
        .overlay(alignment: .topTrailing) { closeButton }
        .offset(y: dragOffset)
        .gesture(dragToClose)
        .accessibilityElement(children: .contain)
        .accessibilityAddTraits(.isModal)
        .accessibilityAction(.escape) { close() }
        .accessibilityIdentifier(AccessibilityID.offerSheet)
        .webPageSheet($webPage)
        .alert(item: $alert) { alert in
            Alert(title: Text(alert.title), message: Text(alert.message))
        }
    }

    private var header: some View {
        VStack(alignment: .leading, spacing: Layout.titleToSubtitle) {
            Text("Never run out of rewrites")
                .textStyle(.offerTitle)
                .foregroundStyle(AppColor.textPrimary)
                .singleLineLabel(minimumScale: 0.7)
                .accessibilityAddTraits(.isHeader)
            Text("You have \(rewritesLeft) left. Premium has no limit.")
                .textStyle(.offerSubtitle)
                .foregroundStyle(AppColor.homeTextSecondary)
                .singleLineLabel(minimumScale: 0.7)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    private var features: some View {
        HStack(spacing: Layout.featureSpacing) {
            feature("Unlimited rewrites")
            Spacer(minLength: 0)
            feature("Translation")
            Spacer(minLength: 0)
            feature("No ads")
        }
    }

    private func feature(_ title: LocalizedStringKey) -> some View {
        HStack(spacing: Layout.bulletToText) {
            Image(AppImage.premiumFeatureBullet)
                .resizable()
                .frame(width: Layout.bulletSize, height: Layout.bulletSize)
                .accessibilityHidden(true)
            Text(title)
                .textStyle(.offerFeature)
                .foregroundStyle(AppColor.textPrimary)
                .singleLineLabel(minimumScale: 0.7)
        }
    }

    private var continueButton: some View {
        PrimaryButton(title: "Continue", style: .offer, action: purchase)
            .overlay {
                if isBusy {
                    ProgressView()
                        .tint(AppColor.textPrimary)
                        .frame(maxWidth: .infinity, maxHeight: .infinity)
                        .background(RoundedRectangle(cornerRadius: AppRadius.xl).fill(AppGradient.brand))
                }
            }
            .disabled(isBusy)
            .accessibilityIdentifier(AccessibilityID.offerContinue)
    }

    private var watchAdButton: some View {
        Button(action: onWatchAd) {
            HStack(spacing: Layout.adTextToMark) {
                Text("Watch an ad for \(RemoteSettings.current.rewardedAdWords) rewrites")
                    .textStyle(.offerSecondaryButton)
                    .singleLineLabel(minimumScale: 0.7)
                Text("AD")
                    .textStyle(.offerAdMark)
                    .padding(.horizontal, Layout.adMarkPadding.width)
                    .padding(.vertical, Layout.adMarkPadding.height)
                    .overlay(
                        RoundedRectangle(cornerRadius: Layout.adMarkCornerRadius)
                            .strokeBorder(AppColor.textPrimary, lineWidth: 1)
                    )
                    .accessibilityHidden(true)
            }
            .foregroundStyle(AppColor.textPrimary)
            .padding(.horizontal, AppSpacing.s16)
            .frame(maxWidth: .infinity)
            .frame(height: Layout.adButtonHeight)
            .overlay(
                RoundedRectangle(cornerRadius: AppRadius.xl)
                    .strokeBorder(AppColor.offerOutline, lineWidth: 1)
            )
            .contentShape(Rectangle())
        }
        .buttonStyle(.pressable)
        .disabled(isBusy)
        .accessibilityIdentifier(AccessibilityID.offerWatchAd)
    }

    private var terms: some View {
        VStack(spacing: 0) {
            if let trial = offer.trial {
                Text("Free for \(trial), then \(offer.pricePerMonth) until you cancel.")
            } else {
                Text("\(offer.pricePerMonth) until you cancel.")
            }
            if offer.saving != nil {
                Text("Crossed-out price: a month on the weekly plan.")
            }
        }
        .textStyle(.offerFinePrint)
        .foregroundStyle(AppColor.homeTextSecondary)
        .multilineTextAlignment(.center)
        .fixedSize(horizontal: false, vertical: true)
        .accessibilityElement(children: .combine)
        .accessibilityIdentifier(AccessibilityID.offerTerms)
    }

    private var links: some View {
        HStack(spacing: Layout.linkSpacing) {
            link("Restore", action: restore)
                .disabled(isBusy)
            link("Terms of Use") { webPage = AppLinks.termsOfUse }
            link("Privacy Policy") { webPage = AppLinks.privacyPolicy }
        }
    }

    private func link(_ title: LocalizedStringKey, action: @escaping @MainActor () -> Void) -> some View {
        Button(action: action) {
            Text(title)
                .underline()
                .textStyle(.offerFinePrint)
                .singleLineLabel()
                .foregroundStyle(AppColor.homeTextSecondary)
                .padding(.vertical, Layout.linkVertical)
                .contentShape(Rectangle())
        }
        .buttonStyle(.pressable)
    }

    private var closeButton: some View {
        Button(action: close) {
            Image(.close)
                .resizable()
                .frame(width: Layout.closeIconSize, height: Layout.closeIconSize)
                .foregroundStyle(AppColor.textPrimary)
                .frame(width: Layout.closeCircle, height: Layout.closeCircle)
                .background(Circle().fill(AppColor.offerClose))
                .frame(width: Layout.closeSize, height: Layout.closeSize)
                .contentShape(Rectangle())
        }
        .buttonStyle(.pressable)
        .padding(Layout.closeMargin)
        .accessibilityLabel(Text("Close"))
        .accessibilityIdentifier(AccessibilityID.offerClose)
    }

    private var background: some View {
        let shape = UnevenRoundedRectangle(
            topLeadingRadius: Layout.cornerRadius,
            topTrailingRadius: Layout.cornerRadius,
            style: .continuous
        )
        return shape
            .fill(AppColor.offerSurface)
            .overlay {
                RadialGradient(
                    colors: [AppColor.royal.opacity(0.2), AppColor.royal.opacity(0)],
                    center: .top,
                    startRadius: 0,
                    endRadius: Layout.glowRadius
                )
                .clipShape(shape)
            }
            .overlay {
                shape.strokeBorder(
                    LinearGradient(colors: [.white.opacity(0.12), .clear], startPoint: .top, endPoint: .center),
                    lineWidth: 1
                )
            }
    }

    private var dragToClose: some Gesture {
        DragGesture()
            .onChanged { dragOffset = max(0, $0.translation.height) }
            .onEnded { drag in
                if drag.predictedEndTranslation.height > Layout.dragToClose, !isBusy {
                    close()
                } else {
                    withAnimation(AppAnimation.drawer) { dragOffset = 0 }
                }
            }
    }

    private func close() {
        guard !isBusy else { return }
        AppAnalytics.paywallClose(plan: PremiumOffer.plan)
        onClose()
    }

    private func purchase() {
        Task {
            let result = await store.purchase(PremiumOffer.plan)
            if result == .purchased {
                onPurchased()
            } else {
                alert = PremiumAlert(result)
            }
        }
    }

    private func restore() {
        Task {
            if await store.restore() {
                onPurchased()
            } else {
                alert = .nothingToRestore
            }
        }
    }

    private enum Layout {
        static let horizontal: CGFloat = 20.scaled
        static let top: CGFloat = 34.scaled
        static let minimumBottom: CGFloat = 12.scaled
        static let cornerRadius: CGFloat = 28.scaled
        static let glowRadius: CGFloat = 230.scaled
        static let dragToClose: CGFloat = 180

        static let grabberSize = CGSize(width: 36, height: 5)
        static let grabberTop: CGFloat = 8
        static let closeSize: CGFloat = 44
        static let closeCircle: CGFloat = 30
        static let closeIconSize: CGFloat = 18
        static let closeMargin: CGFloat = 8

        static let titleToSubtitle: CGFloat = 6.scaled
        static let headerToTicket: CGFloat = 20.scaled
        static let ticketToFeatures: CGFloat = 16.scaled
        static let featureSpacing: CGFloat = 4.scaled
        static let bulletSize: CGFloat = 11.scaled
        static let bulletToText: CGFloat = 6.scaled
        static let featuresToButton: CGFloat = 18.scaled
        static let buttonSpacing: CGFloat = 10.scaled
        static let adButtonHeight: CGFloat = 48.scaled
        static let adTextToMark: CGFloat = 8.scaled
        static let adMarkPadding = CGSize(width: 3, height: 1)
        static let adMarkCornerRadius: CGFloat = 3
        static let buttonToTerms: CGFloat = 12.scaled
        static let linkSpacing: CGFloat = 24.scaled
        static let linkVertical: CGFloat = 10.scaled
    }
}

/// The offer as a ticket: the plan and its price, and on the stub what is paid today.
private struct PremiumOfferTicket: View {
    let offer: PremiumOffer

    var body: some View {
        VStack(spacing: 0) {
            plan
            stub
        }
        .clipShape(TicketShape(
            cornerRadius: Layout.cornerRadius,
            notchRadius: Layout.notchRadius,
            stubHeight: Layout.stubHeight
        ))
    }

    private var plan: some View {
        VStack(alignment: .leading, spacing: Layout.planToPrice) {
            HStack(spacing: AppSpacing.s8) {
                Text("Premium Monthly")
                    .textStyle(.offerPlan)
                    .singleLineLabel(minimumScale: 0.7)
                Spacer(minLength: 0)
                if let saving = offer.saving {
                    Text("\(saving.percent)% OFF")
                        .textStyle(.offerBadge)
                        .singleLineLabel()
                        .padding(.horizontal, Layout.badgePadding.width)
                        .padding(.vertical, Layout.badgePadding.height)
                        .background(Capsule().fill(AppColor.offerBadge))
                }
            }
            VStack(alignment: .leading, spacing: 0) {
                if let saving = offer.saving {
                    Text(verbatim: saving.weeklyPlanPrice)
                        .strikethrough()
                        .textStyle(.offerOldPrice)
                        .foregroundStyle(AppColor.offerOldPrice)
                        .accessibilityLabel(Text("Instead of \(saving.weeklyPlanPrice)"))
                        .accessibilityIdentifier(AccessibilityID.offerOldPrice)
                }
                HStack(alignment: .firstTextBaseline, spacing: Layout.priceToUnit) {
                    Text(verbatim: offer.price)
                        .textStyle(.offerPrice)
                        .accessibilityIdentifier(AccessibilityID.offerPrice)
                    Text(verbatim: "/ \(String(localized: "month"))")
                        .textStyle(.offerUnit)
                }
                .singleLineLabel(minimumScale: 0.5)
            }
        }
        .foregroundStyle(AppColor.textPrimary)
        .padding(.horizontal, Layout.horizontal)
        .padding(.vertical, Layout.planVertical)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(AppGradient.offerTicket)
    }

    private var stub: some View {
        HStack(spacing: AppSpacing.s12) {
            VStack(alignment: .leading, spacing: 1) {
                Text("Pay today")
                    .textStyle(.offerStubTitle)
                    .foregroundStyle(AppColor.offerStubText)
                Group {
                    if let trial = offer.trial {
                        Text("\(trial) free, then \(offer.price)")
                    } else {
                        Text("Then \(offer.price) every month")
                    }
                }
                .textStyle(.offerStubNote)
                .foregroundStyle(AppColor.offerStubNote)
            }
            .singleLineLabel(minimumScale: 0.7)
            Spacer(minLength: 0)
            Text(verbatim: offer.today)
                .textStyle(.offerToday)
                .singleLineLabel(minimumScale: 0.6)
                .foregroundStyle(AppColor.offerStubText)
                .accessibilityIdentifier(AccessibilityID.offerToday)
        }
        .padding(.horizontal, Layout.horizontal)
        .frame(height: Layout.stubHeight)
        .background(Color.white)
        .overlay(alignment: .top) {
            HorizontalLine()
                .stroke(AppColor.offerPerforation, style: StrokeStyle(lineWidth: 2, dash: [6, 5]))
                .frame(height: 2)
                .padding(.horizontal, Layout.notchRadius)
                .accessibilityHidden(true)
        }
    }

    private enum Layout {
        static let cornerRadius: CGFloat = 22.scaled
        static let notchRadius: CGFloat = 10.scaled
        static let stubHeight: CGFloat = 70.scaled
        static let horizontal: CGFloat = 18.scaled
        static let planVertical: CGFloat = 16.scaled
        static let planToPrice: CGFloat = 8.scaled
        static let priceToUnit: CGFloat = 8.scaled
        static let badgePadding = CGSize(width: 10.scaled, height: 4.scaled)
    }
}

/// A rounded card with a round notch on each side, where the stub tears off.
private struct TicketShape: Shape {
    let cornerRadius: CGFloat
    let notchRadius: CGFloat
    let stubHeight: CGFloat

    func path(in rect: CGRect) -> Path {
        let card = Path(roundedRect: rect, cornerRadius: cornerRadius, style: .continuous)
        var notches = Path()
        for x in [rect.minX, rect.maxX] {
            notches.addEllipse(in: CGRect(
                x: x - notchRadius,
                y: rect.maxY - stubHeight - notchRadius,
                width: notchRadius * 2,
                height: notchRadius * 2
            ))
        }
        return card.subtracting(notches)
    }
}

private struct HorizontalLine: Shape {
    func path(in rect: CGRect) -> Path {
        Path { path in
            path.move(to: CGPoint(x: rect.minX, y: rect.midY))
            path.addLine(to: CGPoint(x: rect.maxX, y: rect.midY))
        }
    }
}

private struct PremiumOfferPresenter: ViewModifier {
    let offer: PremiumOffer?
    @Binding var isPresented: Bool
    let rewritesLeft: Int
    let onWatchAd: @MainActor () -> Void

    private let store = PremiumStore.shared

    func body(content: Content) -> some View {
        content
            .overlay {
                GeometryReader { proxy in
                    ZStack(alignment: .bottom) {
                        if isPresented, let offer {
                            Color.black.opacity(0.62)
                                .contentShape(Rectangle())
                                .onTapGesture { if !store.isPurchasing { isPresented = false } }
                                .accessibilityHidden(true)
                                .transition(.opacity)
                            PremiumOfferSheet(
                                offer: offer,
                                rewritesLeft: rewritesLeft,
                                bottomInset: proxy.safeAreaInsets.bottom,
                                onWatchAd: {
                                    isPresented = false
                                    onWatchAd()
                                },
                                onPurchased: { isPresented = false },
                                onClose: { isPresented = false }
                            )
                            .transition(.move(edge: .bottom))
                        }
                    }
                    .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .bottom)
                    .ignoresSafeArea()
                }
            }
            .animation(AppAnimation.drawer, value: isPresented)
            // Bought elsewhere, or approved after Ask to Buy.
            .onChange(of: store.isPremium) { _, isPremium in
                if isPremium { isPresented = false }
            }
    }
}

extension View {
    /// Slides the Premium offer up over the view while `isPresented` is true (never without an
    /// `offer`). Watching the ad instead closes the sheet first.
    func premiumOffer(
        _ offer: PremiumOffer?,
        isPresented: Binding<Bool>,
        rewritesLeft: Int,
        onWatchAd: @escaping @MainActor () -> Void
    ) -> some View {
        modifier(PremiumOfferPresenter(
            offer: offer,
            isPresented: isPresented,
            rewritesLeft: rewritesLeft,
            onWatchAd: onWatchAd
        ))
    }
}
