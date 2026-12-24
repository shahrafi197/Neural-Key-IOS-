import SwiftUI

extension Text {
    /// Urdu is drawn in Nastaliq, whose letters stand taller than the brand font's line, and
    /// SwiftUI cuts off what sticks out of the line. An invisible, larger character makes the line
    /// tall enough. Other languages stay as they are.
    func tallScriptRoom(for style: AppTextStyle, locale: Locale) -> Text {
        guard locale.usesTallScript else { return self }
        return Text(verbatim: "\u{200B}").font(.system(size: style.size * 1.7)) + self
    }
}

extension Locale {
    var usesTallScript: Bool { language.languageCode == .urdu }
}
