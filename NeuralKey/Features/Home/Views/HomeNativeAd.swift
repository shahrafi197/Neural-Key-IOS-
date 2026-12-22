import GoogleMobileAds
import SwiftUI
import UIKit

/// Home's native ad at the bottom of the screen: a shimmer while the ad loads, then the ad,
/// laid out as icon, title with the AD badge, text, and the action button.
/// Takes no space when there is no ad (ads off, or the request failed).
struct HomeNativeAd: View {
    let manager: NativeAdManager

    var body: some View {
        Group {
            if let ad = manager.shownAd {
                NativeAdCard(ad: ad)
                    .accessibilityIdentifier(AccessibilityID.homeNativeAd)
                    .transition(.opacity)
            } else if manager.isLoading {
                NativeAdShimmer()
                    .accessibilityIdentifier(AccessibilityID.homeNativeAdLoading)
                    .transition(.opacity)
            }
        }
        .frame(height: manager.shownAd != nil || manager.isLoading ? NativeAdLayout.height : 0)
        .animation(.easeInOut(duration: 0.25), value: manager.shownAd != nil)
        .animation(.easeInOut(duration: 0.25), value: manager.isLoading)
    }
}

enum NativeAdLayout {
    static let padding: CGFloat = 12.compactScaled
    static let iconSize: CGFloat = 41.compactScaled
    static let iconCornerRadius: CGFloat = 12.6.compactScaled
    static let iconToText: CGFloat = 16.5.compactScaled
    static let titleToBody: CGFloat = 6.5.compactScaled
    static let titleToBadge: CGFloat = 4.compactScaled
    static let badgeSize = CGSize(width: 19.compactScaled, height: 14.compactScaled)
    static let badgeCornerRadius: CGFloat = 4.compactScaled
    static let textToAction: CGFloat = 10.5.compactScaled
    static let actionHeight: CGFloat = 50.compactScaled
    static let actionCornerRadius: CGFloat = 16.compactScaled
    static let cornerRadius: CGFloat = 16.compactScaled
    static let height: CGFloat = padding + iconSize + textToAction + actionHeight + padding
}

// MARK: - Loaded ad

/// The SDK's `NativeAdView`, which records impressions and clicks, holding our own layout.
private struct NativeAdCard: UIViewRepresentable {
    let ad: NativeAd

    func makeUIView(context: Context) -> NativeAdCardView {
        NativeAdCardView()
    }

    func updateUIView(_ view: NativeAdCardView, context: Context) {
        if view.nativeAd !== ad {
            view.show(ad)
        }
    }
}

private final class NativeAdCardView: NativeAdView {
    private let icon = UIImageView()
    private let title = UILabel()
    private let badge = UILabel()
    private let bodyText = UILabel()
    private let action = UILabel()

    override init(frame: CGRect) {
        super.init(frame: frame)
        build()
    }

    required init?(coder: NSCoder) {
        super.init(coder: coder)
        build()
    }

    private func build() {
        backgroundColor = UIColor(AppColor.adSurface)
        layer.cornerRadius = NativeAdLayout.cornerRadius
        layer.cornerCurve = .continuous
        layer.borderWidth = 1
        layer.borderColor = UIColor(AppColor.adBorder).cgColor
        clipsToBounds = true

        icon.contentMode = .scaleAspectFit
        icon.backgroundColor = UIColor(AppColor.adIconTile)
        icon.layer.cornerRadius = NativeAdLayout.iconCornerRadius
        icon.clipsToBounds = true

        title.font = AppTextStyle.adTitle.uiFont
        title.textColor = UIColor(AppColor.textPrimary)
        title.lineBreakMode = .byTruncatingTail
        title.setContentCompressionResistancePriority(.defaultLow, for: .horizontal)

        badge.text = "AD"
        badge.font = AppTextStyle.adBadge.uiFont
        badge.textColor = UIColor(AppColor.adBadgeText)
        badge.textAlignment = .center
        badge.backgroundColor = UIColor(AppColor.adBadge)
        badge.layer.cornerRadius = NativeAdLayout.badgeCornerRadius
        badge.clipsToBounds = true
        badge.setContentCompressionResistancePriority(.required, for: .horizontal)

        bodyText.font = AppTextStyle.adSubtitle.uiFont
        bodyText.textColor = UIColor(AppColor.optionSubtitle)
        bodyText.lineBreakMode = .byTruncatingTail

        action.font = AppTextStyle.adAction.uiFont
        action.textColor = UIColor(AppColor.textPrimary)
        action.textAlignment = .center
        action.backgroundColor = UIColor(AppColor.royal)
        action.layer.cornerRadius = NativeAdLayout.actionCornerRadius
        action.layer.cornerCurve = .continuous
        action.clipsToBounds = true
        // The SDK handles the taps on the ad's views.
        action.isUserInteractionEnabled = false

        let titleRow = UIStackView(arrangedSubviews: [title, badge, UIView()])
        titleRow.axis = .horizontal
        titleRow.alignment = .center
        titleRow.spacing = NativeAdLayout.titleToBadge

        let texts = UIStackView(arrangedSubviews: [titleRow, bodyText])
        texts.axis = .vertical
        texts.alignment = .fill
        texts.spacing = NativeAdLayout.titleToBody

        [icon, texts, action].forEach {
            $0.translatesAutoresizingMaskIntoConstraints = false
            addSubview($0)
        }
        let padding = NativeAdLayout.padding
        NSLayoutConstraint.activate([
            icon.leadingAnchor.constraint(equalTo: leadingAnchor, constant: padding),
            icon.topAnchor.constraint(equalTo: topAnchor, constant: padding),
            icon.widthAnchor.constraint(equalToConstant: NativeAdLayout.iconSize),
            icon.heightAnchor.constraint(equalToConstant: NativeAdLayout.iconSize),

            texts.leadingAnchor.constraint(equalTo: icon.trailingAnchor, constant: NativeAdLayout.iconToText),
            // Room on the right for the AdChoices mark the SDK adds in the corner.
            texts.trailingAnchor.constraint(equalTo: trailingAnchor, constant: -padding * 2),
            texts.centerYAnchor.constraint(equalTo: icon.centerYAnchor),

            badge.widthAnchor.constraint(equalToConstant: NativeAdLayout.badgeSize.width),
            badge.heightAnchor.constraint(equalToConstant: NativeAdLayout.badgeSize.height),

            action.leadingAnchor.constraint(equalTo: leadingAnchor, constant: padding),
            action.trailingAnchor.constraint(equalTo: trailingAnchor, constant: -padding),
            action.topAnchor.constraint(equalTo: icon.bottomAnchor, constant: NativeAdLayout.textToAction),
            action.heightAnchor.constraint(equalToConstant: NativeAdLayout.actionHeight),
        ])

        headlineView = title
        bodyView = bodyText
        iconView = icon
        callToActionView = action
    }

    func show(_ ad: NativeAd) {
        title.text = ad.headline
        bodyText.text = ad.body
        bodyText.isHidden = ad.body == nil
        icon.image = ad.icon?.image
        action.text = ad.callToAction ?? String(localized: "Open")
        // Last, after the views are filled: this registers the ad's views for clicks.
        nativeAd = ad
    }
}

// MARK: - Loading

/// The ad's shape in placeholder blocks with light sweeping across, while the ad loads.
private struct NativeAdShimmer: View {
    @State private var phase: CGFloat = -0.6

    var body: some View {
        VStack(spacing: NativeAdLayout.textToAction) {
            HStack(alignment: .center, spacing: NativeAdLayout.iconToText) {
                block(cornerRadius: NativeAdLayout.iconCornerRadius)
                    .frame(width: NativeAdLayout.iconSize, height: NativeAdLayout.iconSize)
                VStack(alignment: .leading, spacing: NativeAdLayout.titleToBody) {
                    HStack(spacing: NativeAdLayout.titleToBadge) {
                        Text("Ad")
                            .textStyle(.adSubtitle)
                            .foregroundStyle(AppColor.optionSubtitle)
                            .padding(.horizontal, 6.compactScaled)
                            .frame(height: 18.compactScaled)
                            .background(RoundedRectangle(cornerRadius: 4.compactScaled).fill(AppColor.adIconTile))
                        block(cornerRadius: 6.compactScaled)
                            .frame(height: 10.compactScaled)
                    }
                    block(cornerRadius: 6.compactScaled)
                        .frame(height: 10.compactScaled)
                }
            }
            block(cornerRadius: NativeAdLayout.actionCornerRadius)
                .frame(height: NativeAdLayout.actionHeight)
        }
        .padding(NativeAdLayout.padding)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
        .background(AppColor.adSurface)
        .overlay {
            GeometryReader { proxy in
                LinearGradient(
                    colors: [.clear, Color.white.opacity(0.07), .clear],
                    startPoint: .leading,
                    endPoint: .trailing
                )
                .frame(width: proxy.size.width * 0.45)
                .offset(x: phase * proxy.size.width)
            }
            .allowsHitTesting(false)
        }
        .clipShape(RoundedRectangle(cornerRadius: NativeAdLayout.cornerRadius, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: NativeAdLayout.cornerRadius, style: .continuous)
                .strokeBorder(AppColor.adBorder, lineWidth: 1)
        )
        .accessibilityElement()
        .accessibilityLabel(Text("Loading ad"))
        .onAppear {
            withAnimation(.linear(duration: 1.3).repeatForever(autoreverses: false)) {
                phase = 1.2
            }
        }
    }

    private func block(cornerRadius: CGFloat) -> some View {
        RoundedRectangle(cornerRadius: cornerRadius, style: .continuous)
            .fill(AppColor.royal.opacity(0.16))
    }
}
