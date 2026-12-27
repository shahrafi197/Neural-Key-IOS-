import SwiftUI

/// Home's Get More: a bottom sheet with what Premium gives, its price and free trial, and the
/// rewarded ad as the other way to get rewrites. Attach it with `.premiumOffer(_:isPresented:onWatchAd:)`.
private struct PremiumOfferSheet: View {
    /// Nil until the App Store's price has loaded: the sheet says so where the price goes.
    let offer: PremiumOffer?
    /// The home indicator's space, under the links.
    let bottomInset: CGFloat
    /// The room beside the sheet that only its surface fills: iPhone Duo's clock column.
    let sideInsets: EdgeInsets
    let onWatchAd: @MainActor () -> Void
    let onPurchased: @MainActor () -> Void
    let onClose: @MainActor () -> Void

    @Environment(\.locale) private var locale
    @State private var alert: PremiumAlert?
    @State private var webPage: WebPage?
    @State private var dragOffset: CGFloat = 0

    private let store = PremiumStore.shared

    private var isBusy: Bool { store.isPurchasing || store.isRestoring }

    var body: some View {
        VStack(spacing: 0) {
            header
            features
                .padding(.top, Layout.headerToFeatures)
            price
                .padding(.top, Layout.featuresToPrice)
            subscribeButton
                .padding(.top, Layout.priceToButton)
            watchAdButton
                .padding(.top, Layout.buttonSpacing)
            links
                .padding(.top, Layout.buttonToLinks)
        }
        .padding(.horizontal, Layout.horizontal)
        .padding(.top, Layout.top)
        .padding(.bottom, bottomInset + Layout.bottom)
        .background {
            background
                .padding(.leading, -sideInsets.leading)
                .padding(.trailing, -sideInsets.trailing)
        }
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
            Text(verbatim: "Neural Key Premium")
                .textStyle(.offerTitle)
                .foregroundStyle(AppColor.textPrimary)
                .lineLimit(1)
                .accessibilityAddTraits(.isHeader)
            Group {
                if let trial = offer?.trial {
                    Text("Start with \(trial.period.lengthText(locale: locale)) free.")
                        .tallScriptRoom(for: .offerSubtitle, locale: locale)
                } else {
                    Text("Write without limits.")
                        .tallScriptRoom(for: .offerSubtitle, locale: locale)
                }
            }
            .textStyle(.offerSubtitle)
            .foregroundStyle(AppColor.homeTextSecondary)
            .singleLineLabel(minimumScale: 0.7)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    private var features: some View {
        VStack(spacing: 0) {
            feature(.bolt, "Unlimited AI rewrites", "Fix grammar and change your tone.")
            feature(.translate, "Unlimited translations", "Translate without leaving your chat.")
                .overlay(alignment: .top) { separator }
            feature(.check, "No ads", "Write without interruptions.")
                .overlay(alignment: .top) { separator }
        }
        .padding(1)
        .background(RoundedRectangle(cornerRadius: Layout.cardCornerRadius).fill(AppColor.offerCard))
        .overlay(
            RoundedRectangle(cornerRadius: Layout.cardCornerRadius)
                .strokeBorder(AppColor.offerCardBorder, lineWidth: 1)
        )
    }

    private var separator: some View {
        Rectangle()
            .fill(AppColor.offerSeparator)
            .frame(height: 1)
    }

    private func feature(_ icon: AppIcon, _ title: LocalizedStringKey, _ detail: LocalizedStringKey) -> some View {
        HStack(spacing: Layout.tileToText) {
            Image(icon)
                .resizable()
                .frame(width: Layout.iconSize, height: Layout.iconSize)
                .foregroundStyle(AppGradient.brandIcon)
                .frame(width: Layout.tileSize, height: Layout.tileSize)
                .background(RoundedRectangle(cornerRadius: Layout.tileCornerRadius).fill(AppColor.offerTile))
                .accessibilityHidden(true)
            VStack(alignment: .leading, spacing: Layout.featureTitleToDetail) {
                Text(title)
                    .tallScriptRoom(for: .offerFeatureTitle, locale: locale)
                    .textStyle(.offerFeatureTitle)
                    .foregroundStyle(AppColor.textPrimary)
                    .singleLineLabel(minimumScale: 0.7)
                Text(detail)
                    .tallScriptRoom(for: .offerFeatureDetail, locale: locale)
                    .textStyle(.offerFeatureDetail)
                    .foregroundStyle(AppColor.homeTextSecondary)
                    .singleLineLabel(minimumScale: 0.7)
            }
            .padding(.bottom, Layout.featureTextRise)
            Spacer(minLength: 0)
        }
        .padding(.horizontal, Layout.featureHorizontal)
        .frame(height: Layout.featureHeight)
        .accessibilityElement(children: .combine)
    }

    /// What is paid today and later, or why there is no price yet.
    private var price: some View {
        VStack(spacing: Layout.priceToTerms) {
            if let offer {
                Group {
                    if let trial = offer.trial {
                        Text("\(trial.price) today")
                            .tallScriptRoom(for: .offerPrice, locale: locale)
                    } else {
                        Text(verbatim: offer.priceText(locale: locale))
                            .tallScriptRoom(for: .offerPrice, locale: locale)
                    }
                }
                .textStyle(.offerPrice)
                .foregroundStyle(AppColor.textPrimary)
                .singleLineLabel(minimumScale: 0.7)
                .accessibilityIdentifier(AccessibilityID.offerPrice)
                Group {
                    if offer.trial != nil {
                        Text("Then \(offer.priceText(locale: locale)). Cancel anytime.")
                            .tallScriptRoom(for: .offerTerms, locale: locale)
                    } else {
                        Text("Renews automatically. Cancel anytime.")
                            .tallScriptRoom(for: .offerTerms, locale: locale)
                    }
                }
                .singleLineLabel(minimumScale: 0.7)
                .accessibilityIdentifier(AccessibilityID.offerTerms)
            } else {
                Group {
                    switch store.productsProblem {
                    case nil: Text("Loading prices from the App Store…\nPlease wait a moment.")
                    case .noAnswer: Text("Prices couldn't be loaded from the App Store.\nTap Subscribe Now to try again.")
                    case .notOffered: Text("The App Store isn't offering this plan right now.\nTap Subscribe Now to try again.")
                    }
                }
                .multilineTextAlignment(.center)
                .minimumScaleFactor(0.7)
                .accessibilityIdentifier(AccessibilityID.offerTerms)
            }
        }
        .textStyle(.offerTerms)
        .foregroundStyle(AppColor.homeTextSecondary)
        .frame(height: locale.usesTallScript ? nil : Layout.priceHeight)
    }

    private var subscribeTitle: LocalizedStringKey {
        guard let trial = offer?.trial else { return "Subscribe Now" }
        guard let days = trial.period.days else { return "Start free trial" }
        return "Start \(days)-day free trial"
    }

    private var subscribeButton: some View {
        PrimaryButton(title: subscribeTitle, style: .offer, shines: shines, action: purchase)
            .overlay {
                if isBusy {
                    ProgressView()
                        .tint(AppColor.textPrimary)
                        .frame(maxWidth: .infinity, maxHeight: .infinity)
                        .background(RoundedRectangle(cornerRadius: AppRadius.offerButton).fill(AppGradient.brand))
                }
            }
            .background { buttonGlow }
            .disabled(isBusy)
            .accessibilityIdentifier(AccessibilityID.offerSubscribe)
    }

    private var shines: Bool {
        #if DEBUG
        !isBusy && (LaunchOverrides.showsShine || !LaunchOverrides.freezesHomeHeadline)
        #else
        !isBusy
        #endif
    }

    /// A soft light behind the button.
    private var buttonGlow: some View {
        RoundedRectangle(cornerRadius: AppRadius.offerButton)
            .fill(AppGradient.brand)
            .opacity(0.4)
            .padding(.horizontal, Layout.glowInset)
            .blur(radius: Layout.glowBlur)
    }

    private var watchAdButton: some View {
        Button(action: onWatchAd) {
            HStack(spacing: Layout.adIconToText) {
                Image(.adBadge)
                    .resizable()
                    .frame(width: Layout.adIconSize, height: Layout.adIconSize)
                    .accessibilityHidden(true)
                Text("Watch an ad for \(RemoteSettings.current.rewardedAdWords) rewrites")
                    .tallScriptRoom(for: .offerAdButton, locale: locale)
                    .textStyle(.offerAdButton)
                    .singleLineLabel(minimumScale: 0.7)
            }
            .foregroundStyle(AppColor.textPrimary)
            .padding(.horizontal, Layout.featureHorizontal)
            .frame(maxWidth: .infinity)
            .frame(height: Layout.adButtonHeight)
            .background(RoundedRectangle(cornerRadius: AppRadius.offerButton).fill(AppColor.offerAdButton))
        }
        .buttonStyle(.pressable)
        .disabled(isBusy)
        .accessibilityIdentifier(AccessibilityID.offerWatchAd)
    }

    /// Smaller in the languages where the three don't fit on one line.
    private var links: some View {
        ViewThatFits(in: .horizontal) {
            links(style: .offerLink)
            links(style: .offerLinkSmall)
        }
    }

    private func links(style: AppTextStyle) -> some View {
        HStack(spacing: Layout.linkSpacing) {
            link("Restore", style: style, action: restore)
                .disabled(isBusy)
            linkSeparator
            link("Terms of Use", style: style) { webPage = AppLinks.termsOfUse }
            linkSeparator
            link("Privacy Policy", style: style) { webPage = AppLinks.privacyPolicy }
        }
    }

    private func link(
        _ title: LocalizedStringKey,
        style: AppTextStyle,
        action: @escaping @MainActor () -> Void
    ) -> some View {
        Button(action: action) {
            Text(title)
                .underline()
                .tallScriptRoom(for: style, locale: locale)
                .textStyle(style)
                .singleLineLabel()
                .foregroundStyle(AppColor.offerLink)
                .padding(.vertical, Layout.linkVertical)
                .contentShape(Rectangle())
        }
        .buttonStyle(.pressable)
    }

    private var linkSeparator: some View {
        Rectangle()
            .fill(AppColor.offerLinkSeparator)
            .frame(width: 1, height: Layout.linkSeparatorHeight)
            .accessibilityHidden(true)
    }

    private var closeButton: some View {
        Button(action: close) {
            Image(.close)
                .resizable()
                .frame(width: Layout.closeIconSize, height: Layout.closeIconSize)
                .offset(x: Layout.closeIconNudge, y: Layout.closeIconNudge)
                .foregroundStyle(AppColor.textPrimary)
                .frame(width: Layout.closeSize, height: Layout.closeSize)
                .background(RoundedRectangle(cornerRadius: Layout.closeCornerRadius).fill(AppColor.offerClose))
                .padding(Layout.closeHitSlop)
                .contentShape(Rectangle())
        }
        .buttonStyle(.pressable)
        .padding(.top, Layout.closeTop - Layout.closeHitSlop)
        .padding(.trailing, Layout.horizontal - Layout.closeHitSlop)
        .accessibilityLabel(Text("Close"))
        .accessibilityIdentifier(AccessibilityID.offerClose)
    }

    /// The hairline is on the top edge only, and fades out down the round corners.
    private var background: some View {
        let shape = UnevenRoundedRectangle(
            topLeadingRadius: Layout.cornerRadius,
            topTrailingRadius: Layout.cornerRadius
        )
        return shape
            .fill(AppColor.offerSurface)
            .overlay(alignment: .top) {
                shape
                    .strokeBorder(AppColor.offerEdge, lineWidth: 1)
                    .mask(alignment: .top) {
                        LinearGradient(colors: [.white, .clear], startPoint: .top, endPoint: .bottom)
                            .frame(height: Layout.cornerRadius)
                    }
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

    /// The design's points (440 wide), scaled to the phone's width.
    private enum Layout {
        static let horizontal: CGFloat = 20.largeScaled
        static let top: CGFloat = 52.4.largeScaled
        static let bottom: CGFloat = 5.2.largeScaled
        static let cornerRadius: CGFloat = 30.largeScaled
        static let dragToClose: CGFloat = 180

        static let grabberSize = CGSize(width: 41.3.largeScaled, height: 5.largeScaled)
        static let grabberTop: CGFloat = 10.largeScaled
        static let closeTop: CGFloat = 21.3.largeScaled
        static let closeSize: CGFloat = 33.largeScaled
        static let closeIconSize: CGFloat = 26.3.largeScaled
        static let closeIconNudge: CGFloat = 0.6.largeScaled
        static let closeCornerRadius: CGFloat = 10.largeScaled
        static let closeHitSlop: CGFloat = 8.largeScaled

        static let titleToSubtitle: CGFloat = 5.largeScaled
        static let headerToFeatures: CGFloat = 25.8.largeScaled

        static let cardCornerRadius: CGFloat = 16.largeScaled
        static let featureHeight: CGFloat = 77.largeScaled
        static let featureHorizontal: CGFloat = 14.largeScaled
        static let tileSize: CGFloat = 35.largeScaled
        static let tileCornerRadius: CGFloat = 10.largeScaled
        static let iconSize: CGFloat = 21.largeScaled
        static let tileToText: CGFloat = 12.largeScaled
        static let featureTitleToDetail: CGFloat = 2.3.largeScaled
        static let featureTextRise: CGFloat = 2.3.largeScaled

        static let featuresToPrice: CGFloat = 27.2.largeScaled
        static let priceToTerms: CGFloat = 2.1.largeScaled
        static let priceHeight: CGFloat = 46.largeScaled
        static let priceToButton: CGFloat = 16.8.largeScaled

        static let buttonSpacing: CGFloat = 11.largeScaled
        static let glowInset: CGFloat = 8.largeScaled
        static let glowBlur: CGFloat = 12.largeScaled
        static let adButtonHeight: CGFloat = 59.largeScaled
        static let adIconSize: CGFloat = 21.4.largeScaled
        static let adIconToText: CGFloat = 9.4.largeScaled

        static let buttonToLinks: CGFloat = 12.4.largeScaled
        static let linkSpacing: CGFloat = 12.largeScaled
        static let linkVertical: CGFloat = 12.largeScaled
        static let linkSeparatorHeight: CGFloat = 9.largeScaled
    }
}

private struct PremiumOfferPresenter: ViewModifier {
    let offer: PremiumOffer?
    @Binding var isPresented: Bool
    let onWatchAd: @MainActor () -> Void

    private let store = PremiumStore.shared

    func body(content: Content) -> some View {
        content
            .overlay {
                GeometryReader { proxy in
                    ZStack(alignment: .bottom) {
                        if isPresented {
                            Color.black.opacity(0.6)
                                .ignoresSafeArea()
                                .contentShape(Rectangle())
                                .onTapGesture { if !store.isPurchasing { isPresented = false } }
                                .accessibilityHidden(true)
                                .transition(.opacity)
                            PremiumOfferSheet(
                                offer: offer,
                                bottomInset: proxy.safeAreaInsets.bottom,
                                sideInsets: proxy.size.width < AppScale.pageWidth ? proxy.safeAreaInsets : EdgeInsets(),
                                onWatchAd: {
                                    isPresented = false
                                    onWatchAd()
                                },
                                onPurchased: { isPresented = false },
                                onClose: { isPresented = false }
                            )
                            .pageColumn()
                            // Moves as one piece: without it the links stood in place over Home
                            // while the rest slid up.
                            .geometryGroup()
                            .transition(.move(edge: .bottom))
                        }
                    }
                    .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .bottom)
                    .ignoresSafeArea(edges: .vertical)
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
    /// Slides the Premium offer up over the view while `isPresented` is true. Watching the ad
    /// instead closes the sheet first.
    func premiumOffer(
        _ offer: PremiumOffer?,
        isPresented: Binding<Bool>,
        onWatchAd: @escaping @MainActor () -> Void
    ) -> some View {
        modifier(PremiumOfferPresenter(
            offer: offer,
            isPresented: isPresented,
            onWatchAd: onWatchAd
        ))
    }
}
