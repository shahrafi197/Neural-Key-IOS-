import SwiftUI

/// The number pad, opened with the 12/34 key on the 123 keys (like Gboard's): + − / * in a tall
/// key on the left, the digits in a 3 × 3 grid, - = and delete on the right, and ABC, !?#, comma,
/// 0, dot and return along the bottom. Its keys are as tall as the letter keys, with the same
/// gaps, and the keyboard has no toolbar above them.
struct NumberPadView: View {
    let controller: KeyboardController

    // Design points on the 402 pt keyboard (scaled to the keyboard's width).
    private static let edge: CGFloat = 6
    private static let gap: CGFloat = 6
    private static let sideWidth: CGFloat = 46
    private static let symbolsWidth: CGFloat = 44

    private static let operators = ["+", "-", "/", "*"]
    private static let grid = [["1", "2", "3", "-"], ["4", "5", "6", "="], ["7", "8", "9"]]

    var body: some View {
        let width = controller.keyboardWidth
        let unit = width / KeyboardLayout.designWidth
        let edge = Self.edge * unit
        let gap = Self.gap * unit
        let side = Self.sideWidth * unit
        let column = (width - 2 * edge - side - 4 * gap) / 4
        let rowHeight = controller.vertical.rowHeight
        let rowGap = controller.vertical.rowSpacing
        VStack(spacing: 0) {
            HStack(alignment: .top, spacing: 0) {
                operatorColumn(width: side, rowHeight: rowHeight, rowGap: rowGap, edge: edge, gap: gap)
                VStack(spacing: 0) {
                    ForEach(Array(Self.grid.enumerated()), id: \.offset) { row, values in
                        HStack(spacing: 0) {
                            ForEach(Array(values.enumerated()), id: \.offset) { index, value in
                                keyView(
                                    Self.characterKey(value, row: row, column: index),
                                    width: column, height: rowHeight,
                                    insets: insets(leading: gap / 2, trailing: index == 3 ? edge : gap / 2, rowGap: rowGap)
                                )
                            }
                            if values.count == 3 {
                                keyView(
                                    KeyboardKey(id: "key.delete", action: .backspace, width: 0, gapAfter: 0, style: .function),
                                    width: column, height: rowHeight,
                                    insets: insets(leading: gap / 2, trailing: edge, rowGap: rowGap)
                                )
                            }
                        }
                    }
                }
            }
            bottomRow(edge: edge, gap: gap, side: side, column: column, rowHeight: rowHeight, rowGap: rowGap, unit: unit)
        }
        .frame(width: width)
    }

    /// + − / * stacked in one tall key (three rows high); each sign is its own touch area and
    /// lights up on its own.
    private func operatorColumn(width: CGFloat, rowHeight: CGFloat, rowGap: CGFloat, edge: CGFloat, gap: CGFloat) -> some View {
        let total = 3 * rowHeight + 2 * rowGap
        let slot = total / CGFloat(Self.operators.count)
        return VStack(spacing: 0) {
            ForEach(Array(Self.operators.enumerated()), id: \.offset) { index, value in
                keyView(
                    KeyboardKey(id: "key.pad.op\(index)", action: .character(value), width: 0, gapAfter: 0, style: .transparent),
                    width: width, height: slot,
                    insets: EdgeInsets(
                        top: index == 0 ? rowGap / 2 : 0, leading: edge,
                        bottom: index == Self.operators.count - 1 ? rowGap / 2 : 0, trailing: gap / 2
                    )
                )
            }
        }
        // One key face behind the four signs (the touch areas around it are not drawn).
        .background(alignment: .topLeading) {
            RoundedRectangle(cornerRadius: KeyboardMetrics.keyCornerRadius, style: .continuous)
                .fill(AppColor.keyboardKey)
                .frame(width: width, height: total)
                .offset(x: edge, y: rowGap / 2)
        }
    }

    private func bottomRow(edge: CGFloat, gap: CGFloat, side: CGFloat, column: CGFloat, rowHeight: CGFloat, rowGap: CGFloat, unit: CGFloat) -> some View {
        let symbols = Self.symbolsWidth * unit
        let comma = column - symbols - gap
        let returnStyle: KeyboardKey.Style = controller.configuration.primaryReturn ? .primary : .function
        let keys: [(KeyboardKey, CGFloat)] = [
            (KeyboardKey(id: "key.layer.ABC", action: .layer(.letters), width: 0, gapAfter: 0, style: .function,
                         subtitle: controller.configuration.language.lettersLabel), side),
            (KeyboardKey(id: "key.layer.!?#", action: .layer(.numbers), width: 0, gapAfter: 0, style: .function, subtitle: "!?#"), symbols),
            (Self.characterKey(",", row: 3, column: 0), comma),
            (Self.characterKey("0", row: 3, column: 1), column),
            // Space in place of the dot (rarely needed on a number pad), with the space sign.
            (KeyboardKey(id: "key.pad.space", action: .space, width: 0, gapAfter: 0), column),
            (KeyboardKey(id: "key.return", action: .returnKey, width: 0, gapAfter: 0, style: returnStyle), column)
        ]
        return HStack(spacing: 0) {
            ForEach(Array(keys.enumerated()), id: \.offset) { index, item in
                keyView(
                    item.0, width: item.1, height: rowHeight,
                    insets: EdgeInsets(
                        top: rowGap / 2,
                        leading: index == 0 ? edge : gap / 2,
                        bottom: bottomReach(rowGap: rowGap),
                        trailing: index == keys.count - 1 ? edge : gap / 2
                    )
                )
            }
        }
    }

    /// As a system keyboard there is nothing below the last row (iOS draws its own strip), so
    /// its keys take touches all the way down to the keyboard's bottom edge.
    private func bottomReach(rowGap: CGFloat) -> CGFloat {
        controller.configuration.placement == .systemKeyboard
            ? KeyboardMetrics.bottomHeight(for: controller.configuration, landscape: controller.isLandscape)
            : rowGap / 2
    }

    private func insets(leading: CGFloat, trailing: CGFloat, rowGap: CGFloat) -> EdgeInsets {
        EdgeInsets(top: rowGap / 2, leading: leading, bottom: rowGap / 2, trailing: trailing)
    }

    /// Digits keep the letter keyboard's ids (key.1 …); the other keys get the pad's own (the
    /// minus is there twice).
    private static func characterKey(_ value: String, row: Int, column: Int) -> KeyboardKey {
        let id = value.first?.isNumber == true ? "key.\(value)" : "key.pad.\(row).\(column)"
        return KeyboardKey(id: id, action: .character(value), width: 0, gapAfter: 0)
    }

    private func keyView(_ key: KeyboardKey, width: CGFloat, height: CGFloat, insets: EdgeInsets) -> some View {
        KeyboardKeyView(
            key: key,
            size: CGSize(width: width, height: height),
            edge: .none,
            expandsAlternatesLeading: false,
            hitInsets: insets,
            controller: controller
        )
    }
}
