import Foundation

/// The number pad's "=": works out the sum typed just before it, so "12+56" and "=" give
/// "12+56=68" (the keyboard adds a space after it). + - * / (and × ÷ −), whole numbers and decimals, * and / before + and -.
enum NumberPadCalculator {
    private static let operators: Set<Character> = ["+", "-", "*", "/", "×", "÷", "−"]
    private static let digits: Set<Character> = ["0", "1", "2", "3", "4", "5", "6", "7", "8", "9", "."]
    /// Digits after the point in a result (1/3 gives 0.3333333333).
    private static let decimals: Int16 = 10

    /// The result of the sum at the end of `text`, or nil when there is none to work out (no
    /// sign between two numbers, a sign at the end, or a division by zero).
    static func result(of text: String) -> String? {
        let expression = String(text.reversed().prefix { digits.contains($0) || operators.contains($0) }.reversed())
        guard var (numbers, signs) = parse(expression), !signs.isEmpty else { return nil }

        // * and / first, then + and - from left to right.
        var index = 0
        while index < signs.count {
            let sign = signs[index]
            guard sign == "*" || sign == "/" else {
                index += 1
                continue
            }
            if sign == "/", numbers[index + 1] == 0 { return nil }
            numbers[index] = sign == "*" ? numbers[index] * numbers[index + 1] : numbers[index] / numbers[index + 1]
            numbers.remove(at: index + 1)
            signs.remove(at: index)
        }
        var total = numbers[0]
        for (sign, number) in zip(signs, numbers.dropFirst()) {
            total = sign == "+" ? total + number : total - number
        }
        return format(total)
    }

    /// The numbers and the signs between them ("-12+3.5" → [-12, 3.5], [+]); nil when they do
    /// not alternate. A leading - is the first number's sign; other leading signs are left out.
    private static func parse(_ expression: String) -> (numbers: [Decimal], signs: [Character])? {
        var characters = Substring(expression)
        var negative = false
        while let first = characters.first, operators.contains(first) {
            negative = first == "-" || first == "−"
            characters = characters.dropFirst()
        }
        var numbers: [Decimal] = []
        var signs: [Character] = []
        var current = ""
        func endNumber() -> Bool {
            guard !current.isEmpty, current != ".", current.filter({ $0 == "." }).count <= 1,
                  let value = Decimal(string: current, locale: Locale(identifier: "en_US_POSIX")) else { return false }
            numbers.append(numbers.isEmpty && negative ? -value : value)
            current = ""
            return true
        }
        for character in characters {
            if digits.contains(character) {
                current.append(character)
            } else {
                guard endNumber() else { return nil }
                switch character {
                case "×": signs.append("*")
                case "÷": signs.append("/")
                case "−": signs.append("-")
                default: signs.append(character)
                }
            }
        }
        guard endNumber(), numbers.count == signs.count + 1 else { return nil }
        return (numbers, signs)
    }

    private static func format(_ value: Decimal) -> String {
        var input = value
        var rounded = Decimal()
        NSDecimalRound(&rounded, &input, Int(decimals), .plain)
        return NSDecimalNumber(decimal: rounded).description(withLocale: Locale(identifier: "en_US_POSIX"))
    }
}
