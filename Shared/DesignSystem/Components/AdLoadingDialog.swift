import SwiftUI

/// "Loading Ad.." while an ad the user asked for is still loading: a dark rounded box with a
/// blue rim and a spinning arc over a dimmed screen. Attach it with `.adLoadingDialog(isPresented:)`;
/// it fades in when loading starts and out when the ad opens or fails. The text moves on during
/// a long wait, so the user sees something is still happening.
struct AdLoadingDialog: View {
    @State private var messageIndex = 0

    /// In order; the last stays.
    private static let messages: [LocalizedStringKey] = ["Loading Ad..", "Preparing your ad..", "Almost done"]
    private static let messageInterval: TimeInterval = 6

    var body: some View {
        ZStack {
            Color.black.opacity(0.55)
                .ignoresSafeArea()
                .accessibilityHidden(true)

            VStack(spacing: Layout.spinnerToText) {
                AdLoadingSpinner()
                    .frame(width: Layout.spinnerSize, height: Layout.spinnerSize)
                ZStack {
                    // Every text, unseen: the box is as wide as the longest from the start.
                    ForEach(Self.messages.indices, id: \.self) { index in
                        Text(Self.messages[index]).hidden()
                    }
                    Text(Self.messages[messageIndex])
                        .id(messageIndex)
                        .transition(.opacity)
                }
                .textStyle(.adLoading)
                .foregroundStyle(AppColor.textPrimary)
                .lineLimit(1)
            }
            .padding(.horizontal, Layout.textMargin)
            .frame(minWidth: Layout.boxSize)
            .frame(height: Layout.boxHeight)
            .background(RoundedRectangle(cornerRadius: Layout.cornerRadius).fill(AppColor.adLoadingSurface))
            .overlay(
                RoundedRectangle(cornerRadius: Layout.cornerRadius)
                    .strokeBorder(AppColor.royal, lineWidth: Layout.borderWidth)
            )
            .accessibilityElement(children: .combine)
            .accessibilityIdentifier("ad.loading")
        }
        // Taps don't reach Home while the ad loads.
        .contentShape(Rectangle())
        .accessibilityAddTraits(.isModal)
        .task {
            for index in Self.messages.indices.dropFirst() {
                try? await Task.sleep(for: .seconds(Self.messageInterval))
                guard !Task.isCancelled else { return }
                withAnimation(.easeInOut(duration: 0.3)) { messageIndex = index }
            }
        }
    }

    private enum Layout {
        static let boxSize: CGFloat = 120.narrowScaled
        static let textMargin: CGFloat = 16.narrowScaled
        static let boxHeight: CGFloat = 106.narrowScaled
        static let cornerRadius: CGFloat = 16.narrowScaled
        static let borderWidth: CGFloat = 1.2
        static let spinnerSize: CGFloat = 34.narrowScaled
        static let spinnerToText: CGFloat = 12.narrowScaled
    }
}

/// A blue three-quarter arc turning once a second.
private struct AdLoadingSpinner: View {
    @State private var isTurning = false

    var body: some View {
        Circle()
            .trim(from: 0, to: 0.75)
            .stroke(AppColor.royal, style: StrokeStyle(lineWidth: 3.5, lineCap: .round))
            .rotationEffect(.degrees(isTurning ? 360 : 0))
            .animation(.linear(duration: 0.9).repeatForever(autoreverses: false), value: isTurning)
            .onAppear { isTurning = true }
            .accessibilityHidden(true)
    }
}

extension View {
    /// Shows `AdLoadingDialog` over the view while `isPresented` is true, and dismisses it after.
    func adLoadingDialog(isPresented: Bool) -> some View {
        overlay {
            if isPresented {
                AdLoadingDialog()
                    .transition(.opacity.combined(with: .scale(scale: 0.96)))
            }
        }
        .animation(.easeInOut(duration: 0.2), value: isPresented)
    }
}
