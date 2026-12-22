import Foundation

public extension String {
    var localized: String {
        LanguageManager.shared.localizedString(self)
    }
    
    func localizedWithArgs(_ arguments: CVarArg...) -> String {
        return String(format: self.localized, arguments: arguments)
    }
}

enum LocalizedPlural {
    enum Form {
        case one, few, many
    }

    static func form(for count: Int) -> Form {
        let language = LanguageManager.shared.currentLanguage.rawValue
        let slavic = language == "ru" || language == "uk" || language == "pl"
        guard slavic else {
            return count == 1 ? .one : .many
        }
        let mod10 = abs(count) % 10
        let mod100 = abs(count) % 100
        if mod10 == 1 && mod100 != 11 { return .one }
        if (2...4).contains(mod10) && !(12...14).contains(mod100) { return .few }
        return .many
    }
}

public extension ByteCountFormatter {
    static func localizedString(fromByteCount count: Int64, countStyle: ByteCountFormatter.CountStyle) -> String {
        if abs(count) < 1000 {
            let isRussian = LanguageManager.shared.currentLocale.language.languageCode?.identifier == "ru" ||
                            LanguageManager.shared.currentLocale.language.languageCode?.identifier == "uk"
            let unit = isRussian ? "Б" : "B"
            return "\(count) \(unit)"
        }
        let style: ByteCountFormatStyle.Style = (countStyle == .memory) ? .memory : .file
        return count.formatted(.byteCount(style: style).locale(LanguageManager.shared.currentLocale))
    }
    
    static func makeLocalized(countStyle: ByteCountFormatter.CountStyle = .file) -> ByteCountFormatter {
        let f = ByteCountFormatter()
        f.countStyle = countStyle
        return f
    }
}

public extension Int64 {
    func formattedByteCount(style: ByteCountFormatStyle.Style = .file, forceGB: Bool = false) -> String {
        let locale = LanguageManager.shared.currentLocale
        if forceGB {
            return self.formatted(.byteCount(style: style, allowedUnits: [.gb]).locale(locale))
        }
        if abs(self) < 1000 {
            let isRussian = locale.language.languageCode?.identifier == "ru" ||
                            locale.language.languageCode?.identifier == "uk"
            let unit = isRussian ? "Б" : "B"
            return "\(self) \(unit)"
        }
        return self.formatted(.byteCount(style: style).locale(locale))
    }
}

public extension DateFormatter {
    static func makeLocalized(dateStyle: DateFormatter.Style = .medium, timeStyle: DateFormatter.Style = .none) -> DateFormatter {
        let f = DateFormatter()
        f.dateStyle = dateStyle
        f.timeStyle = timeStyle
        f.locale = LanguageManager.shared.currentLocale
        return f
    }
}
