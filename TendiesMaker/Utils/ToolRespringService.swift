// Reuses the existing Swiss Knife-derived RespringView in a retained UIWindow.
// This entry point belongs only to Status Bar, Dynamic Island and Therminal.
import SwiftUI
import UIKit
import WebKit

extension Notification.Name {
    static let toolRespringUnconfirmed = Notification.Name("PocketForge.toolRespringUnconfirmed")
}

@MainActor
final class ToolRespringService {
    static let shared = ToolRespringService()
    private var triggerWindow: UIWindow?
    private var timeout: DispatchWorkItem?
    private var requestID: UUID?
    private let attemptDuration: TimeInterval = 8
    private init() {}

    func request() {
        // Never start repeated payloads when Apply is tapped again or a command is duplicated.
        guard requestID == nil else { return }
        #if targetEnvironment(simulator)
        report("Настройки сохранены. Автоматический respring доступен только на устройстве.")
        return
        #else
        guard let scene = UIApplication.shared.connectedScenes.compactMap({ $0 as? UIWindowScene })
            .first(where: { $0.activationState == .foregroundActive }) else {
            report("Настройки сохранены, но respring не запущен: нет активного окна приложения. Открой приложение и повтори применение.")
            return
        }
        let id = UUID()
        let window = UIWindow(windowScene: scene)
        window.frame = scene.screen.bounds
        window.windowLevel = UIWindow.Level(rawValue: UIWindow.Level.statusBar.rawValue + 100)
        window.backgroundColor = .black
        let controller = UIHostingController(rootView: RespringView().brightness(-1).ignoresSafeArea())
        controller.view.backgroundColor = .black
        window.rootViewController = controller
        // Keep a strong reference: a local-only UIWindow is destroyed before WebKit can load.
        triggerWindow = window
        requestID = id
        window.isHidden = false

        let cleanup = DispatchWorkItem { [weak self] in
            MainActor.assumeIsolated {
                guard let self, self.requestID == id else { return }
                self.releaseWindow()
                // A surviving app cannot prove SpringBoard restarted. Never claim success here.
                self.report("Настройки сохранены, но автоматический respring не подтверждён. Автоматическая попытка остановлена. Перезагрузи устройство вручную, если изменения ещё не видны.")
            }
        }
        timeout = cleanup
        DispatchQueue.main.asyncAfter(deadline: .now() + attemptDuration, execute: cleanup)
        #endif
    }

    private func releaseWindow() {
        timeout?.cancel()
        timeout = nil
        if let view = triggerWindow?.rootViewController?.view { stopWebContent(in: view) }
        triggerWindow?.isHidden = true
        triggerWindow?.rootViewController = nil
        triggerWindow = nil
        requestID = nil
    }
    private func stopWebContent(in view: UIView) {
        if let webView = view as? WKWebView {
            webView.stopLoading()
            webView.loadHTMLString("<html><body></body></html>", baseURL: nil)
        }
        for child in view.subviews { stopWebContent(in: child) }
    }
    private func report(_ message: String) {
        NotificationCenter.default.post(name: .toolRespringUnconfirmed, object: nil, userInfo: ["message": message])
    }
}
