import SwiftUI

/// What Home's sheet explains before iOS asks for it, in this order.
enum PermissionTopic: String, CaseIterable {
    /// `NotificationPermission`: what the notifications are about.
    case notifications
    /// `TrackingPermission`: why ads matter to a free app, and that typing stays private.
    case ads

    /// Its place when both questions are asked.
    fileprivate var step: Int {
        switch self {
        case .notifications: 1
        case .ads: 2
        }
    }

    /// Its name in the steps.
    fileprivate var name: LocalizedStringKey {
        switch self {
        case .notifications: "Notifications"
        case .ads: "Ads"
        }
    }

    fileprivate var symbol: String {
        switch self {
        case .notifications: "bell.fill"
        case .ads: "heart.fill"
        }
    }

    fileprivate var title: LocalizedStringKey {
        switch self {
        case .notifications: "Never miss what's new"
        case .ads: "Help keep Neural Key free"
        }
    }

    fileprivate var text: LocalizedStringKey {
        switch self {
        case .notifications: "We'll let you know about new features and tips for writing better replies."
        case .ads: "Ads pay for your free rewrites. When they are relevant to you, they support us more."
        }
    }

    fileprivate var promise: LocalizedStringKey {
        switch self {
        case .notifications: "You can turn them off anytime in Settings."
        case .ads: "What you type is never used for ads."
        }
    }

    /// "Allow" only for notifications. Never for tracking: Apple lists it among the
    /// designs App Review rejects.
    fileprivate var buttonTitle: LocalizedStringKey {
        switch self {
        case .notifications: "permission.button.allow"
        case .ads: "Continue"
        }
    }

    fileprivate var promiseIcon: AppIcon {
        switch self {
        case .notifications: .sliders
        case .ads: .shield
        }
    }
}

/// The sheet on Home: the topic, and how many there are to come.
struct PermissionSheetContent: Equatable {
    let topic: PermissionTopic
    /// Both questions are asked, one after the other: the sheet says which this is.
    let isOneOfTwo: Bool
}

/// Home's bottom sheet before one of iOS's questions.
///
/// Apple's rules for a screen before such a question (Human Interface Guidelines, Privacy): one button,
/// that opens the question and isn't called "Allow" (see `buttonTitle`); no way to close the sheet
/// without it (so no close button, no drag, no tap outside); no reward for allowing. Breaking them for
/// the tracking question gets the app rejected.
private struct PermissionSheet: View {
    let content: PermissionSheetContent
    /// The home indicator's space, under the note.
    let bottomInset: CGFloat
    let onContinue: @MainActor () -> Void

    @Environment(\.locale) private var locale

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            if content.isOneOfTwo {
                steps
                    .padding(.bottom, Layout.stepsToLogo)
            }
            logo
                .padding(.bottom, Layout.logoToTitle)
            if content.isOneOfTwo {
                Text("Permission \(content.topic.step) of \(PermissionTopic.allCases.count)")
                    .tallScriptRoom(for: .offerFeatureDetail, locale: locale)
                    .textStyle(.offerFeatureDetail)
                    .foregroundStyle(AppColor.homeTextSecondary)
                    .accessibilityIdentifier(AccessibilityID.permissionStep)
                    .padding(.bottom, Layout.countToTitle)
            }
            Text(content.topic.title)
                .tallScriptRoom(for: .offerTitle, locale: locale)
                .textStyle(.offerTitle)
                .foregroundStyle(AppColor.textPrimary)
                .minimumScaleFactor(0.8)
                .accessibilityAddTraits(.isHeader)
                .accessibilityIdentifier(AccessibilityID.permissionTitle)
            Text(content.topic.text)
                .tallScriptRoom(for: .offerSubtitle, locale: locale)
                .textStyle(.offerSubtitle)
                .foregroundStyle(AppColor.homeTextSecondary)
                .padding(.top, Layout.titleToText)
            promise
                .padding(.top, Layout.spacing)
            PrimaryButton(title: content.topic.buttonTitle, style: .offer, action: onContinue)
                .background { buttonGlow }
                .accessibilityIdentifier(AccessibilityID.permissionContinue)
                .padding(.top, Layout.spacing)
            Text("Next, iOS will ask for your choice.\nThe app works the same either way.")
                .tallScriptRoom(for: .offerFeatureDetail, locale: locale)
                .textStyle(.offerFeatureDetail)
                .foregroundStyle(AppColor.homeTextSecondary)
                .padding(.top, Layout.buttonToNote)
        }
        .multilineTextAlignment(.leading)
        .fixedSize(horizontal: false, vertical: true)
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(.horizontal, Layout.horizontal)
        .padding(.top, Layout.top)
        .padding(.bottom, bottomInset + Layout.bottom)
        .background { background }
        .accessibilityElement(children: .contain)
        .accessibilityAddTraits(.isModal)
        .accessibilityIdentifier(AccessibilityID.permissionSheet)
    }

    /// Both questions by name, joined by a line: the current one lit, the answered one ticked.
    private var steps: some View {
        HStack(spacing: Layout.stepToLine) {
            step(.notifications)
            Capsule()
                .fill(content.topic == .ads ? AnyShapeStyle(AppGradient.brand) : AnyShapeStyle(AppColor.offerSeparator))
                .frame(minWidth: Layout.stepToLine, maxWidth: .infinity)
                .frame(height: Layout.stepLine)
            step(.ads)
        }
        // "Permission 1 of 2" says it.
        .accessibilityHidden(true)
    }

    private func step(_ topic: PermissionTopic) -> some View {
        let isCurrent = topic == content.topic
        let isDone = topic.step < content.topic.step
        return HStack(spacing: Layout.stepToName) {
            ZStack {
                if isCurrent {
                    Circle().fill(AppGradient.brandIcon)
                } else if isDone {
                    Circle().fill(AppColor.offerSeparator)
                } else {
                    Circle().strokeBorder(AppColor.offerSeparator, lineWidth: Layout.stepBorder)
                }
                if isDone {
                    Image(systemName: "checkmark")
                        .font(.system(size: Layout.stepCheck, weight: .bold))
                        .foregroundStyle(AppColor.textPrimary)
                } else {
                    Text(verbatim: "\(topic.step)")
                        .textStyle(.permissionStepNumber)
                        .foregroundStyle(isCurrent ? AppColor.textPrimary : AppColor.homeTextSecondary)
                }
            }
            .frame(width: Layout.stepSize, height: Layout.stepSize)
            Text(topic.name)
                .tallScriptRoom(for: .permissionPromise, locale: locale)
                .textStyle(.permissionPromise)
                .foregroundStyle(isCurrent ? AppColor.textPrimary : AppColor.homeTextSecondary)
                .lineLimit(1)
                .minimumScaleFactor(0.7)
        }
    }

    /// The app's icon with the topic's symbol on its corner.
    private var logo: some View {
        Image(AppImage.logo)
            .resizable()
            .padding(Layout.logoInset)
            .frame(width: Layout.logoSize, height: Layout.logoSize)
            .background(RoundedRectangle(cornerRadius: Layout.logoCornerRadius).fill(AppColor.offerLogo))
            .overlay(
                RoundedRectangle(cornerRadius: Layout.logoCornerRadius)
                    .strokeBorder(AppColor.offerSeparator, lineWidth: 1)
            )
            .overlay(alignment: .bottomTrailing) {
                Image(systemName: content.topic.symbol)
                    .font(.system(size: Layout.heartSize, weight: .semibold))
                    .foregroundStyle(AppColor.textPrimary)
                    .frame(width: Layout.badgeSize, height: Layout.badgeSize)
                    .background(Circle().fill(AppGradient.brandIcon))
                    .padding(Layout.badgeRing)
                    .background(Circle().fill(AppColor.offerSurface))
                    .offset(x: Layout.badgeOffset, y: Layout.badgeOffset)
            }
            .accessibilityHidden(true)
    }

    private var promise: some View {
        HStack(spacing: Layout.shieldToText) {
            Image(content.topic.promiseIcon)
                .resizable()
                .frame(width: Layout.shieldSize, height: Layout.shieldSize)
                .foregroundStyle(AppGradient.brandIcon)
                .accessibilityHidden(true)
            Text(content.topic.promise)
                .tallScriptRoom(for: .permissionPromise, locale: locale)
                .textStyle(.permissionPromise)
                .foregroundStyle(AppColor.textPrimary)
        }
        .padding(.horizontal, Layout.cardHorizontal)
        .padding(.vertical, Layout.cardVertical)
        .frame(maxWidth: .infinity, minHeight: Layout.cardHeight, alignment: .leading)
        .background(RoundedRectangle(cornerRadius: Layout.cardCornerRadius).fill(AppColor.offerCard))
        .overlay(
            RoundedRectangle(cornerRadius: Layout.cardCornerRadius)
                .strokeBorder(AppColor.offerCardBorder, lineWidth: 1)
        )
    }

    /// A soft light behind the button.
    private var buttonGlow: some View {
        RoundedRectangle(cornerRadius: AppRadius.offerButton)
            .fill(AppGradient.brand)
            .opacity(0.4)
            .padding(.horizontal, Layout.glowInset)
            .blur(radius: Layout.glowBlur)
    }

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

    /// The design's points (440 wide), scaled to the phone's width.
    private enum Layout {
        static let horizontal: CGFloat = 20.largeScaled
        static let top: CGFloat = 28.largeScaled
        static let bottom: CGFloat = 8.largeScaled
        static let cornerRadius: CGFloat = 30.largeScaled
        static let spacing: CGFloat = 24.largeScaled
        static let stepSize: CGFloat = 26.largeScaled
        static let stepBorder: CGFloat = 1.5.largeScaled
        static let stepCheck: CGFloat = 11.largeScaled
        static let stepToName: CGFloat = 8.largeScaled
        static let stepToLine: CGFloat = 12.largeScaled
        static let stepLine: CGFloat = 2.largeScaled
        static let stepsToLogo: CGFloat = 22.largeScaled

        static let logoSize: CGFloat = 104.largeScaled
        static let logoInset: CGFloat = 6.largeScaled
        static let logoCornerRadius: CGFloat = 26.largeScaled
        static let badgeSize: CGFloat = 48.largeScaled
        static let badgeRing: CGFloat = 5.largeScaled
        static let badgeOffset: CGFloat = 16.largeScaled
        static let heartSize: CGFloat = 21.largeScaled
        static let logoToTitle: CGFloat = 32.largeScaled
        static let countToTitle: CGFloat = 6.largeScaled
        static let titleToText: CGFloat = 10.largeScaled

        static let cardHeight: CGFloat = 52.largeScaled
        static let cardHorizontal: CGFloat = 14.largeScaled
        static let cardVertical: CGFloat = 10.largeScaled
        static let cardCornerRadius: CGFloat = 16.largeScaled
        static let shieldSize: CGFloat = 20.largeScaled
        static let shieldToText: CGFloat = 10.largeScaled

        static let glowInset: CGFloat = 8.largeScaled
        static let glowBlur: CGFloat = 12.largeScaled
        static let buttonToNote: CGFloat = 16.largeScaled
    }
}

extension View {
    /// Slides the sheet up over the view while there is something to explain. Only its button takes it away.
    func permissionSheet(_ content: PermissionSheetContent?, onContinue: @escaping @MainActor () -> Void) -> some View {
        overlay {
            GeometryReader { proxy in
                ZStack(alignment: .bottom) {
                    if let content {
                        Color.black.opacity(0.6)
                            .contentShape(Rectangle())
                            .accessibilityHidden(true)
                            .transition(.opacity)
                        PermissionSheet(content: content, bottomInset: proxy.safeAreaInsets.bottom, onContinue: onContinue)
                            // Moves as one piece.
                            .geometryGroup()
                            .transition(.move(edge: .bottom))
                    }
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .bottom)
                .ignoresSafeArea()
            }
        }
        .animation(AppAnimation.drawer, value: content)
    }
}
