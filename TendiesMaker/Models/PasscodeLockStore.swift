import Foundation
import CryptoKit
import UIKit

/// Правила для кода приложения: только цифры 0–9, длина 4 или 6.
enum PasscodeCode {
    static let lengths = [4, 6]

    /// Оставляет только ASCII-цифры.
    static func digits(_ raw: String) -> String {
        String(raw.filter { character in
            character.unicodeScalars.allSatisfy { (48...57).contains($0.value) }
        })
    }

    /// Оставляет только цифры и обрезает до нужной длины (для полей ввода).
    static func limited(_ raw: String, length: Int) -> String {
        String(digits(raw).prefix(max(0, length)))
    }

    static func isValid(_ code: String, length: Int) -> Bool {
        guard lengths.contains(length), code.count == length else { return false }
        return digits(code) == code
    }

    static func makeSalt() -> String {
        UUID().uuidString.replacingOccurrences(of: "-", with: "")
    }

    static func hash(code: String, salt: String, length: Int) -> String {
        let material = "tendies-passcode:\(length):\(salt):\(code)"
        let digest = SHA256.hash(data: Data(material.utf8))
        return digest.map { String(format: "%02x", $0) }.joined()
    }

    static func verify(code: String, salt: String, expectedHash: String, length: Int) -> Bool {
        guard isValid(code, length: length), !salt.isEmpty, !expectedHash.isEmpty else { return false }
        return hash(code: code, salt: salt, length: length) == expectedHash
    }
}

/// Хранит код приложения (соль + SHA-256, не сам код) и фоновое фото
/// экрана пасскода в Application Support/Passcode.
final class PasscodeLockStore {
    private let defaults: UserDefaults
    private let directory: URL

    private enum Keys {
        static let enabled = "passcode.enabled"
        static let length = "passcode.length"
        static let salt = "passcode.salt"
        static let hash = "passcode.hash"
    }

    static var defaultDirectory: URL {
        let base = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask).first
            ?? FileManager.default.temporaryDirectory
        return base.appendingPathComponent("Passcode", isDirectory: true)
    }

    init(defaults: UserDefaults = .standard, directory: URL? = nil) {
        self.defaults = defaults
        self.directory = directory ?? Self.defaultDirectory
    }

    var backgroundURL: URL { directory.appendingPathComponent("background.jpg") }

    var isEnabled: Bool { defaults.bool(forKey: Keys.enabled) }

    var codeLength: Int {
        let stored = defaults.integer(forKey: Keys.length)
        return PasscodeCode.lengths.contains(stored) ? stored : 6
    }

    private var salt: String { defaults.string(forKey: Keys.salt) ?? "" }
    private var codeHash: String { defaults.string(forKey: Keys.hash) ?? "" }

    /// Сохраняет новый код и включает блокировку. Пустой/неверный код отклоняется.
    @discardableResult
    func setCode(_ code: String, length: Int) -> Bool {
        guard PasscodeCode.isValid(code, length: length) else { return false }
        let newSalt = PasscodeCode.makeSalt()
        defaults.set(length, forKey: Keys.length)
        defaults.set(newSalt, forKey: Keys.salt)
        defaults.set(PasscodeCode.hash(code: code, salt: newSalt, length: length), forKey: Keys.hash)
        defaults.set(true, forKey: Keys.enabled)
        return true
    }

    /// Проверяет код, не меняя состояние. Без включённой блокировки всегда false.
    func verify(_ code: String) -> Bool {
        guard isEnabled else { return false }
        return PasscodeCode.verify(code: code, salt: salt, expectedHash: codeHash, length: codeLength)
    }

    /// Выключает блокировку, удаляет хеш и фоновое фото.
    /// Вызывать только после успешной проверки кода.
    func disable() {
        defaults.set(false, forKey: Keys.enabled)
        defaults.removeObject(forKey: Keys.salt)
        defaults.removeObject(forKey: Keys.hash)
        try? FileManager.default.removeItem(at: backgroundURL)
    }

    @discardableResult
    func saveBackground(_ image: UIImage) -> Bool {
        guard let data = image.jpegData(compressionQuality: 0.92) else { return false }
        do {
            try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
            try data.write(to: backgroundURL, options: .atomic)
            return true
        } catch {
            return false
        }
    }

    func loadBackground() -> UIImage? {
        UIImage(contentsOfFile: backgroundURL.path)
    }

    /// Сохраняет фон и код. Если не удалось сохранить фон, прежний код не меняется.
    @discardableResult
    func apply(code: String, length: Int, renderedBackground: UIImage) -> Bool {
        guard PasscodeCode.isValid(code, length: length) else { return false }
        guard saveBackground(renderedBackground) else { return false }
        return setCode(code, length: length)
    }
}
