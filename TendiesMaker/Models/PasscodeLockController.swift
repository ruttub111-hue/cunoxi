import Foundation
import Combine
import UIKit

/// Состояние блокировки приложения. Живёт в AppRootView и передаётся
/// вкладке «Пасскод» и экрану блокировки через environmentObject.
final class PasscodeLockController: ObservableObject {
    let store: PasscodeLockStore

    @Published private(set) var enabled: Bool
    @Published private(set) var codeLength: Int
    @Published private(set) var locked: Bool
    @Published private(set) var background: UIImage?

    init(store: PasscodeLockStore = PasscodeLockStore()) {
        self.store = store
        let enabled = store.isEnabled
        self.enabled = enabled
        self.codeLength = store.codeLength
        self.locked = enabled
        self.background = store.loadBackground()
    }

    /// Применяет новое фото-фон и код. Не запирает — это делает вызывающий код.
    @discardableResult
    func apply(code: String, length: Int, background image: UIImage) -> Bool {
        guard store.apply(code: code, length: length, renderedBackground: image) else { return false }
        enabled = store.isEnabled
        codeLength = store.codeLength
        background = store.loadBackground()
        return true
    }

    /// Меняет только код, оставляя сохранённый фон.
    @discardableResult
    func changeCode(_ code: String, length: Int) -> Bool {
        guard store.setCode(code, length: length) else { return false }
        enabled = store.isEnabled
        codeLength = store.codeLength
        return true
    }

    func verify(_ code: String) -> Bool {
        store.verify(code)
    }

    func lockNow() {
        guard enabled else { return }
        background = store.loadBackground()
        locked = true
    }

    /// Вызывается при уходе приложения в фон: включаем экран пасскода.
    func lockWhenBackgrounded() {
        guard enabled else {
            locked = false
            return
        }
        background = store.loadBackground()
        locked = true
    }

    func unlock() {
        locked = false
    }

    /// Отключает блокировку только при верном текущем коде.
    @discardableResult
    func disable(currentCode: String) -> Bool {
        guard store.verify(currentCode) else { return false }
        store.disable()
        enabled = false
        locked = false
        background = nil
        return true
    }

    /// Перечитывает сохранённые настройки (например, при возврате в приложение).
    func refresh() {
        enabled = store.isEnabled
        codeLength = store.codeLength
        background = store.loadBackground()
        if !enabled { locked = false }
    }
}
