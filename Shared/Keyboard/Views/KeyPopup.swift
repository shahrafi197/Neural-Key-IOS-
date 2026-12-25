import SwiftUI

struct KeyCalloutShape: Shape {
    let keySize: CGSize
    let leadingOverhang: CGFloat
    let trailingOverhang: CGFloat
    let balloonHeight: CGFloat
    let neckHeight: CGFloat
    let cornerRadius: CGFloat
    let keyCornerRadius: CGFloat

    func path(in rect: CGRect) -> Path {
        let balloonLeft = rect.minX
        let balloonRight = rect.maxX
        let keyLeft = rect.minX + leadingOverhang
        let keyRight = keyLeft + keySize.width
        let balloonBottom = rect.minY + balloonHeight
        let keyStraightTop = balloonBottom + neckHeight
        let bottom = rect.maxY
        let radius = min(cornerRadius, balloonHeight / 2)
        let neckControl = balloonBottom + neckHeight * 0.55

        var path = Path()
        path.move(to: CGPoint(x: balloonLeft + radius, y: rect.minY))
        path.addLine(to: CGPoint(x: balloonRight - radius, y: rect.minY))
        path.addQuadCurve(to: CGPoint(x: balloonRight, y: rect.minY + radius), control: CGPoint(x: balloonRight, y: rect.minY))
        path.addLine(to: CGPoint(x: balloonRight, y: balloonBottom - radius))
        path.addCurve(
            to: CGPoint(x: keyRight, y: keyStraightTop),
            control1: CGPoint(x: balloonRight, y: neckControl),
            control2: CGPoint(x: keyRight, y: balloonBottom + neckHeight * 0.3)
        )
        path.addLine(to: CGPoint(x: keyRight, y: bottom - keyCornerRadius))
        path.addQuadCurve(to: CGPoint(x: keyRight - keyCornerRadius, y: bottom), control: CGPoint(x: keyRight, y: bottom))
        path.addLine(to: CGPoint(x: keyLeft + keyCornerRadius, y: bottom))
        path.addQuadCurve(to: CGPoint(x: keyLeft, y: bottom - keyCornerRadius), control: CGPoint(x: keyLeft, y: bottom))
        path.addLine(to: CGPoint(x: keyLeft, y: keyStraightTop))
        path.addCurve(
            to: CGPoint(x: balloonLeft, y: balloonBottom - radius),
            control1: CGPoint(x: keyLeft, y: balloonBottom + neckHeight * 0.3),
            control2: CGPoint(x: balloonLeft, y: neckControl)
        )
        path.addLine(to: CGPoint(x: balloonLeft, y: rect.minY + radius))
        path.addQuadCurve(to: CGPoint(x: balloonLeft + radius, y: rect.minY), control: CGPoint(x: balloonLeft, y: rect.minY))
        path.closeSubpath()
        return path
    }
}

enum KeyEdge {
    case leading
    case trailing
    case none
}

struct KeyPopup: View {
    let label: String
    let keySize: CGSize
    let edge: KeyEdge
    /// How far it rises above the key: the iPhone's height, or less on the top row.
    var rise: CGFloat = KeyboardMetrics.popupExtraHeight

    var body: some View {
        let leading = edge == .leading ? 0 : KeyboardMetrics.popupOverhang
        let trailing = edge == .trailing ? 0 : KeyboardMetrics.popupOverhang
        let balloonHeight = rise - KeyboardMetrics.popupNeckHeight
        // A shorter bubble (top row) gets a letter shrunk to match.
        let fontSize = KeyboardMetrics.popupFontSize * max(min(rise / KeyboardMetrics.popupExtraHeight, 1), 0.7)
        let shape = KeyCalloutShape(
            keySize: keySize,
            leadingOverhang: leading,
            trailingOverhang: trailing,
            balloonHeight: balloonHeight,
            neckHeight: KeyboardMetrics.popupNeckHeight,
            cornerRadius: KeyboardMetrics.popupCornerRadius,
            keyCornerRadius: KeyboardMetrics.keyCornerRadius
        )

        shape
            .fill(AppColor.keyboardKeyPopup)
            .overlay(shape.stroke(AppColor.keyboardPopupBorder, lineWidth: 0.5))
            .shadow(color: AppColor.keyboardPopupShadow, radius: 3, y: 1)
            .overlay(alignment: .top) {
                Text(label)
                    .font(.system(size: fontSize, weight: .light))
                    .foregroundStyle(AppColor.keyboardPopupLabel)
                    // Centred on the bubble's top part and its neck, where the iPhone puts it.
                    .frame(height: rise)
            }
            .frame(
                width: keySize.width + leading + trailing,
                height: keySize.height + rise
            )
            .offset(x: -leading)
            .allowsHitTesting(false)
            .accessibilityHidden(true)
    }
}

/// Where a held key's characters go: one row up to 9 (a and its accents), two rows above that,
/// beside the key (to the left for keys on the right half) and inside the keyboard's edges.
struct KeyAlternatesLayout: Equatable {
    static let maxPerRow = 9

    let count: Int
    let columns: Int
    let rows: Int
    /// How far the bubble reaches left and right of the key.
    let leadingOverhang: CGFloat
    let trailingOverhang: CGFloat
    /// How far the bubble rises above the key.
    let rise: CGFloat
    let cellHeight: CGFloat

    /// `leadingRoom` and `trailingRoom`: from the key to the keyboard's left and right edges.
    init(
        count: Int, keyWidth: CGFloat, expandsLeading: Bool,
        leadingRoom: CGFloat, trailingRoom: CGFloat, rowRise: CGFloat
    ) {
        self.count = count
        rows = count > Self.maxPerRow ? 2 : 1
        columns = (count + rows - 1) / rows
        cellHeight = rowRise - KeyboardMetrics.popupNeckHeight - 2 * Self.verticalPadding
        rise = rowRise + CGFloat(rows - 1) * cellHeight
        let extra = CGFloat(columns) * KeyboardMetrics.alternateWidth + 2 * Self.sidePadding - keyWidth
        var leading = expandsLeading ? extra : 0
        if extra > 0 {
            // A long list moves over instead of leaving the keyboard.
            leading = min(max(leading, extra - trailingRoom), max(leadingRoom, 0))
        }
        leadingOverhang = leading
        trailingOverhang = extra - leading
    }

    static let verticalPadding: CGFloat = 4
    static let sidePadding = KeyboardMetrics.popupCornerRadius / 2

    /// The character under the finger, at `point` from the key's top left corner. The first row is
    /// the one next to the key.
    func index(at point: CGPoint) -> Int {
        let column = ((point.x + leadingOverhang - Self.sidePadding) / KeyboardMetrics.alternateWidth).rounded(.down)
        let row = rows > 1 && point.y < -(KeyboardMetrics.popupNeckHeight + Self.verticalPadding + cellHeight) ? 1 : 0
        return min(row * columns + min(max(Int(column), 0), columns - 1), count - 1)
    }

    /// The characters of each row, top to bottom.
    var rowRanges: [Range<Int>] {
        (0..<rows).reversed().map { $0 * columns..<min(($0 + 1) * columns, count) }
    }
}

struct KeyAlternatesPopup: View {
    let alternates: [String]
    let selectedIndex: Int
    let keySize: CGSize
    let layout: KeyAlternatesLayout

    var body: some View {
        let shape = KeyCalloutShape(
            keySize: keySize,
            leadingOverhang: layout.leadingOverhang,
            trailingOverhang: layout.trailingOverhang,
            balloonHeight: layout.rise - KeyboardMetrics.popupNeckHeight,
            neckHeight: KeyboardMetrics.popupNeckHeight,
            cornerRadius: KeyboardMetrics.popupCornerRadius,
            keyCornerRadius: KeyboardMetrics.keyCornerRadius
        )

        shape
            .fill(AppColor.keyboardKeyPopup)
            .overlay(shape.stroke(AppColor.keyboardPopupBorder, lineWidth: 0.5))
            .shadow(color: AppColor.keyboardPopupShadow, radius: 3, y: 1)
            .overlay(alignment: .top) {
                VStack(alignment: .leading, spacing: 0) {
                    ForEach(layout.rowRanges, id: \.lowerBound) { range in
                        HStack(spacing: 0) {
                            ForEach(range, id: \.self) { index in
                                cell(alternates[index], isSelected: index == selectedIndex)
                            }
                        }
                    }
                }
                .padding(.top, KeyAlternatesLayout.verticalPadding)
            }
            .frame(
                width: keySize.width + layout.leadingOverhang + layout.trailingOverhang,
                height: keySize.height + layout.rise
            )
            .offset(x: -layout.leadingOverhang)
            .allowsHitTesting(false)
            .accessibilityHidden(true)
    }

    private func cell(_ alternate: String, isSelected: Bool) -> some View {
        Text(KeyboardKeyView.keyCap(alternate))
            .font(.system(size: KeyboardMetrics.alternateFontSize))
            // ﷺ and ﷲ are wider than a letter.
            .lineLimit(1)
            .minimumScaleFactor(0.4)
            .foregroundStyle(isSelected ? Color.white : AppColor.keyboardPopupLabel)
            .frame(width: KeyboardMetrics.alternateWidth, height: layout.cellHeight)
            .background(
                RoundedRectangle(cornerRadius: KeyboardMetrics.keyCornerRadius, style: .continuous)
                    .fill(isSelected ? AppColor.keyboardPrimary : .clear)
            )
    }
}
