import SwiftUI

/// Язык интерфейса. Русский — исходный (ключи в Localizable.xcstrings — русские фразы), норвежский — перевод.
/// Выбор в приложении: «как в телефоне», русский или norsk. Хранится в настройках приложения.
enum Lang {
    static let key = "ui.language"
    static let supported = ["ru", "nb"]

    /// "" — как в телефоне.
    static var chosen: String { UserDefaults.standard.string(forKey: key) ?? "" }

    /// Код языка, на котором реально показываем интерфейс.
    static func effective(_ chosen: String) -> String {
        if supported.contains(chosen) { return chosen }
        return Bundle.main.preferredLocalizations.first { supported.contains($0) } ?? "ru"
    }

    static func locale(_ chosen: String) -> Locale { Locale(identifier: effective(chosen)) }

    /// Папка перевода выбранного языка (Bundle кэширует экземпляры, вызывать можно часто).
    static var bundle: Bundle {
        guard let p = Bundle.main.path(forResource: effective(chosen), ofType: "lproj"), let b = Bundle(path: p) else { return .main }
        return b
    }
}

/// Перевод там, где SwiftUI не переводит сам: статусы, сообщения об ошибках, склейки строк.
/// Подстановки работают как обычно: tr("Найдено \(n) из \(count)").
func tr(_ value: String.LocalizationValue) -> String {
    String(localized: value, bundle: Lang.bundle)
}

/// Перевод строки, которая приходит из данных (название эффекта, сцена по умолчанию).
/// Если перевода нет — например, сцену назвал пользователь — возвращается как есть.
func trKey(_ s: String) -> String {
    Lang.bundle.localizedString(forKey: s, value: s, table: nil)
}
