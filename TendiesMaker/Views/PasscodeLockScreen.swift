import SwiftUI
import Combine
import Foundation
import LocalAuthentication

/// Рабочий экран пасскода TendiesMaker: сохранённый фон, живые часы и дата,
/// точки ввода и цифровая клавиатура. Это блокировка самого приложения —
/// системный экран кода iPhone она не заменяет.
struct PasscodeLockScreen: View {
    @EnvironmentObject private var lock: PasscodeLockController
    @State private var entered = ""
    @State private var shakeProgress: CGFloat = 0
    @State private var now = Date()
    @State private var authRunning = false
    @State private var canUseDeviceAuth = false
    @State private var errorText: String?

    private let timer = Timer.publish(every: 20, on: .main, in: .common).autoconnect()

    private static let timeFormatter: DateFormatter = {
        let formatter = DateFormatter()
        formatter.locale = Locale(identifier: "ru_RU")
        formatter.dateFormat = "H:mm"
        return formatter
    }()

    private static let dateFormatter: DateFormatter = {
        let formatter = DateFormatter()
        formatter.locale = Locale(identifier: "ru_RU")
        formatter.dateFormat = "EEEE, d MMMM"
        return formatter
    }()

    private var dateText: String {
        let raw = Self.dateFormatter.string(from: now)
        guard let first = raw.first else { return "" }
        return String(first).uppercased() + String(raw.dropFirst())
    }

    var body: some View {
        GeometryReader { geo in
            let w = geo.size.width
            let h = geo.size.height
            ZStack {
                Color.black
                if let background = lock.background {
                    Image(uiImage: background)
                        .resizable()
                        .scaledToFill()
                        .frame(width: w, height: h)
                        .clipped()
                } else {
                    LinearGradient(colors: [Color(red: 0.09, green: 0.11, blue: 0.18), .black],
                                   startPoint: .top, endPoint: .bottom)
                }
                Color.black.opacity(lock.background == nil ? 0.2 : 0.34)
                content(w: w, h: h)
            }
            .frame(width: w, height: h)
            .clipped()
        }
        .ignoresSafeArea()
        .onReceive(timer) { date in
            now = date
        }
        .onAppear {
            now = Date()
            updateDeviceAuthAvailability()
        }
        .onChange(of: lock.locked) { _, locked in
            if locked {
                entered = ""
                errorText = nil
            }
        }
    }

    // MARK: - Содержимое

    private func content(w: CGFloat, h: CGFloat) -> some View {
        VStack(spacing: 0) {
            Spacer(minLength: h * 0.055)
            Image(systemName: "lock.fill")
                .font(.system(size: w * 0.05, weight: .semibold))
                .foregroundStyle(.white.opacity(0.9))
            Text(dateText)
                .font(.system(size: w * 0.046, weight: .semibold))
                .foregroundStyle(.white.opacity(0.92))
                .lineLimit(1)
                .minimumScaleFactor(0.7)
                .padding(.top, h * 0.012)
            Text(Self.timeFormatter.string(from: now))
                .font(.system(size: w * 0.2, weight: .thin))
                .foregroundStyle(.white.opacity(0.96))
                .lineLimit(1)
                .minimumScaleFactor(0.5)
                .padding(.top, -h * 0.004)
            Text("Введи код приложения")
                .font(.system(size: w * 0.04, weight: .medium))
                .foregroundStyle(.white.opacity(0.72))
                .padding(.top, h * 0.008)
            Spacer(minLength: h * 0.025)
            dots(w: w)
                .padding(.bottom, h * 0.024)
            keypad(w: w, h: h)
            Text(errorText ?? " ")
                .font(.system(size: w * 0.036, weight: .medium))
                .foregroundStyle(.orange)
                .lineLimit(1)
                .frame(height: w * 0.11)
                .padding(.top, 4)
            if canUseDeviceAuth {
                deviceAuthButton(w: w)
            }
            Spacer(minLength: h * 0.025)
        }
        .padding(.horizontal, w * 0.07)
        .frame(width: w, height: h)
    }

    private func dots(w: CGFloat) -> some View {
        HStack(spacing: w * 0.045) {
            ForEach(0..<lock.codeLength, id: \.self) { index in
                ZStack {
                    Circle()
                        .fill(index < entered.count ? Color.white : Color.clear)
                    Circle()
                        .stroke(.white.opacity(0.85), lineWidth: max(1.2, w * 0.006))
                }
                .frame(width: w * 0.042, height: w * 0.042)
            }
        }
        .modifier(ShakeEffect(animatableData: shakeProgress))
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("Введено \(entered.count) из \(lock.codeLength) цифр")
    }

    private func keypad(w: CGFloat, h: CGFloat) -> some View {
        let button = min(w * 0.2, h * 0.092)
        let rows: [[String]] = [["1", "2", "3"], ["4", "5", "6"], ["7", "8", "9"], ["", "0", "delete"]]
        return VStack(spacing: button * 0.17) {
            ForEach(Array(rows.enumerated()), id: \.offset) { rowItem in
                HStack(spacing: w * 0.075) {
                    ForEach(Array(rowItem.element.enumerated()), id: \.offset) { cell in
                        if cell.element.isEmpty {
                            Color.clear.frame(width: button, height: button)
                        } else if cell.element == "delete" {
                            Button {
                                deleteDigit()
                            } label: {
                                Image(systemName: "delete.left")
                                    .font(.system(size: button * 0.34, weight: .medium))
                                    .foregroundStyle(.white.opacity(entered.isEmpty ? 0.35 : 0.95))
                                    .frame(width: button, height: button)
                                    .contentShape(Circle())
                            }
                            .buttonStyle(.plain)
                            .disabled(entered.isEmpty || authRunning)
                            .accessibilityLabel("Удалить цифру")
                        } else {
                            Button {
                                tap(cell.element)
                            } label: {
                                Text(cell.element)
                                    .font(.system(size: button * 0.46, weight: .regular))
                                    .foregroundStyle(.white)
                                    .frame(width: button, height: button)
                                    .background(Circle().fill(.white.opacity(0.14)))
                                    .overlay(Circle().stroke(.white.opacity(0.1), lineWidth: 1))
                                    .contentShape(Circle())
                            }
                            .buttonStyle(.plain)
                            .disabled(authRunning)
                            .accessibilityLabel(Text(cell.element))
                        }
                    }
                }
            }
        }
    }

    private func deviceAuthButton(w: CGFloat) -> some View {
        Button {
            authenticateWithDevice()
        } label: {
            HStack(spacing: 8) {
                if authRunning {
                    ProgressView().tint(.white)
                } else {
                    Image(systemName: "key.fill")
                }
                Text(authRunning ? "Проверяю…" : "Код iPhone или биометрия")
            }
            .font(.system(size: w * 0.038, weight: .semibold))
            .foregroundStyle(.white.opacity(0.92))
            .padding(.horizontal, w * 0.055)
            .padding(.vertical, w * 0.03)
            .background(.ultraThinMaterial, in: Capsule())
        }
        .buttonStyle(.plain)
        .disabled(authRunning)
        .accessibilityHint("Разблокировать приложение кодом устройства или биометрией, если забыт код приложения")
    }

    // MARK: - Ввод и проверка

    private func tap(_ digit: String) {
        guard !authRunning, entered.count < lock.codeLength else { return }
        UIImpactFeedbackGenerator(style: .light).impactOccurred()
        errorText = nil
        entered += digit
        if entered.count == lock.codeLength {
            verify()
        }
    }

    private func deleteDigit() {
        guard !authRunning, !entered.isEmpty else { return }
        UIImpactFeedbackGenerator(style: .light).impactOccurred()
        errorText = nil
        entered.removeLast()
    }

    private func verify() {
        let candidate = entered
        if lock.verify(candidate) {
            UINotificationFeedbackGenerator().notificationOccurred(.success)
            entered = ""
            errorText = nil
            lock.unlock()
            return
        }
        UINotificationFeedbackGenerator().notificationOccurred(.error)
        errorText = "Неверный код"
        withAnimation(.linear(duration: 0.4)) {
            shakeProgress += 1
        }
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.35) {
            if lock.locked, entered == candidate {
                entered = ""
            }
        }
    }

    // MARK: - Разблокировка кодом устройства

    private func updateDeviceAuthAvailability() {
        let context = LAContext()
        var error: NSError?
        canUseDeviceAuth = context.canEvaluatePolicy(.deviceOwnerAuthentication, error: &error)
    }

    private func authenticateWithDevice() {
        guard !authRunning else { return }
        errorText = nil
        let context = LAContext()
        context.localizedCancelTitle = "Отмена"
        var error: NSError?
        guard context.canEvaluatePolicy(.deviceOwnerAuthentication, error: &error) else {
            canUseDeviceAuth = false
            return
        }
        authRunning = true
        context.evaluatePolicy(.deviceOwnerAuthentication,
                               localizedReason: "Разблокировать TendiesMaker без кода приложения") { success, _ in
            DispatchQueue.main.async {
                authRunning = false
                if success {
                    entered = ""
                    errorText = nil
                    lock.unlock()
                }
            }
        }
    }
}

/// Горизонтальное покачивание при неверном коде (3 колебания за 0,4 с).
private struct ShakeEffect: GeometryEffect {
    var travel: CGFloat = 9
    var shakes: CGFloat = 3
    var animatableData: CGFloat

    func effectValue(size: CGSize) -> ProjectionTransform {
        let phase = Double(animatableData) * Double.pi * 2 * Double(shakes)
        let offset = travel * CGFloat(sin(phase))
        return ProjectionTransform(CGAffineTransform(translationX: offset, y: 0))
    }
}
