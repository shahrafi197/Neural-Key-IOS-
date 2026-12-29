import SwiftUI

/// What Home's sheet explains before iOS asks for it, in this order.
enum PermissionTopic: String {
    /// `NotificationPermission`: what the notifications are about.
    case notifications
    /// `TrackingPermission`: why ads matter to a free app, and that typing stays private.
    case ads

    fileprivate var title: LocalizedStringKey {
        switch self {
        case .notifications: "Never miss\nwhat's new"
        case .ads: "Help keep\nNeural Key free"
        }
    }

    fileprivate var text: LocalizedStringKey {
        switch self {
        case .notifications: "New features and tips for writing better replies."
        case .ads: "Ads pay for your free rewrites.\nRelevant ads support us more."
        }
    }

    fileprivate var promise: LocalizedStringKey {
        switch self {
        case .notifications: "Turn them off anytime in Settings."
        case .ads: "What you type is never used for ads."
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
    /// Both questions are asked, one after the other: dots show which this is.
    let isOneOfTwo: Bool
}

/// Home's bottom sheet before one of iOS's questions.
///
/// Apple's rules for a screen before such a question (Human Interface Guidelines, Privacy): one button,
/// that opens the question and isn't called "Allow"; no way to close the sheet without it (so no
/// close button, no drag, no tap outside); no reward for allowing. Breaking them for the tracking
/// question gets the app rejected.
private struct PermissionSheet: View {
    let content: PermissionSheetContent
    /// The home indicator's space, under the note.
    let bottomInset: CGFloat
    let onContinue: @MainActor () -> Void

    @Environment(\.locale) private var locale

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            Group {
                if content.isOneOfTwo {
                    steps
                        .padding(.bottom, Layout.stepsToTitle)
                }
                // Smaller in the languages where its two lines don't fit.
                ViewThatFits(in: .horizontal) {
                    title(.permissionTitle)
                    title(.permissionTitleSmall)
                }
                Text(content.topic.text)
                    .tallScriptRoom(for: .offerSubtitle, locale: locale)
                    .textStyle(.offerSubtitle)
                    .foregroundStyle(AppColor.homeTextSecondary)
                    .padding(.top, Layout.titleToText)
                promise
                    .padding(.top, Layout.textToPromise)
            }
            .padding(.horizontal, Layout.textInset)
            PrimaryButton(title: "Continue", style: .offer, action: onContinue)
                .background { buttonGlow }
                .accessibilityIdentifier(AccessibilityID.permissionContinue)
                .padding(.vertical, Layout.buttonSpacing)
            Text("Next, iOS will ask for your choice.\nThe app works the same either way.")
                .tallScriptRoom(for: .offerFeatureDetail, locale: locale)
                .textStyle(.offerFeatureDetail)
                .foregroundStyle(AppColor.homeTextSecondary)
                .padding(.horizontal, Layout.textInset)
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

    private func title(_ style: AppTextStyle) -> some View {
        Text(content.topic.title)
            .tallScriptRoom(for: style, locale: locale)
            .textStyle(style)
            .foregroundStyle(AppColor.textPrimary)
            .accessibilityAddTraits(.isHeader)
            .accessibilityIdentifier(AccessibilityID.permissionTitle)
    }

    private var steps: some View {
        HStack(spacing: Layout.stepSpacing) {
            ForEach([PermissionTopic.notifications, .ads], id: \.self) { topic in
                Capsule()
                    .fill(topic == content.topic ? AnyShapeStyle(AppGradient.brand) : AnyShapeStyle(AppColor.offerSeparator))
                    .frame(width: Layout.stepSize.width, height: Layout.stepSize.height)
            }
        }
        .accessibilityHidden(true)
    }

    private var promise: some View {
        HStack(spacing: Layout.iconToText) {
            Image(content.topic.promiseIcon)
                .resizable()
                .frame(width: Layout.iconSize, height: Layout.iconSize)
                .foregroundStyle(AppGradient.brandIcon)
                .accessibilityHidden(true)
            Text(content.topic.promise)
                .tallScriptRoom(for: .permissionPromise, locale: locale)
                .textStyle(.permissionPromise)
                .foregroundStyle(AppColor.textPrimary)
        }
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
        /// The text stands in a little from the button's round corners.
        static let textInset: CGFloat = 6.largeScaled
        static let top: CGFloat = 38.largeScaled
        static let bottom: CGFloat = 8.largeScaled
        static let cornerRadius: CGFloat = 30.largeScaled

        static let stepSize = CGSize(width: 22.largeScaled, height: 4.largeScaled)
        static let stepSpacing: CGFloat = 6.largeScaled
        static let stepsToTitle: CGFloat = 22.largeScaled
        static let titleToText: CGFloat = 10.largeScaled
        static let textToPromise: CGFloat = 22.largeScaled
        static let iconSize: CGFloat = 20.largeScaled
        static let iconToText: CGFloat = 10.largeScaled

        static let buttonSpacing: CGFloat = 24.largeScaled
        static let glowInset: CGFloat = 8.largeScaled
        static let glowBlur: CGFloat = 12.largeScaled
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
