import SwiftUI

/// Вкладка «Пасскод»: предпросмотр экрана ввода кода с выбранным фото,
/// настройка кадрирования круглыми крутилками и применение обоев через hotd0g.
struct PasscodeView: View {
    @EnvironmentObject private var settings: AppSettings
    @StateObject private var engine = PasscodeApplyEngine()

    @State private var photo: UIImage?
    @State private var picker = false
    @State private var loadingPhoto = false
    @State private var zoom = 1.0
    @State private var angle = 0.0
    @State private var offsetX = 0.0
    @State private var offsetY = 0.0
    @State private var alertMessage: String?

    var body: some View {
        NavigationStack {
            ZStack {
                MenuBackground()
                ScrollView {
                    VStack(spacing: 24) {
                        previewSection
                        dialsSection
                        actionSection
                        if !engine.lines.isEmpty { logSection }
                    }
                    .padding(20)
                    .padding(.bottom, 28)
                }
            }
            .navigationTitle("Пасскод")
            .sheet(isPresented: $picker) {
                PhotoPicker(onLoading: {
                    loadingPhoto = true
                }, onFailure: { message in
                    loadingPhoto = false
                    alertMessage = message
                }) { image in
                    photo = image
                    loadingPhoto = false
                    resetAdjustments()
                    engine.reset()
                }
            }
            .alert("Пасскод", isPresented: Binding(
                get: { alertMessage != nil },
                set: { if !$0 { alertMessage = nil } }
            )) {
                Button("ОК") { alertMessage = nil }
            } message: {
                Text(alertMessage ?? "")
            }
        }
    }

    // MARK: - Секции

    private var previewSection: some View {
        PanelSection(title: "Экран пасскода") {
            PasscodePhonePreview(photo: photo, zoom: $zoom, angle: $angle,
                                 offsetX: $offsetX, offsetY: $offsetY)
                .frame(maxWidth: 280)
                .frame(maxWidth: .infinity)
                .overlay {
                    if loadingPhoto {
                        ProgressView("Загружаю фото…")
                            .padding(18)
                            .background(.ultraThinMaterial, in: RoundedRectangle(cornerRadius: 18))
                    }
                }
            Button {
                picker = true
            } label: {
                Label(photo == nil ? "Выбрать фото" : "Заменить фото",
                      systemImage: photo == nil ? "photo.badge.plus" : "photo.on.rectangle")
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 6)
            }
            .buttonStyle(.bordered)
            .disabled(loadingPhoto)
        }
    }

    private var dialsSection: some View {
        PanelSection(title: "Кадрирование") {
            LazyVGrid(columns: [
                GridItem(.flexible(), spacing: 10),
                GridItem(.flexible(), spacing: 10)
            ], spacing: 14) {
                PasscodeDial(title: "Размер", value: $zoom, range: 1.0...3.0,
                             defaultValue: 1.0, tint: settings.accent) {
                    String(format: "×%.2f", $0)
                }
                PasscodeDial(title: "Поворот", value: $angle, range: -180...180,
                             defaultValue: 0, tint: settings.accent) {
                    abs($0) < 0.5 ? "0°" : String(format: "%+.0f°", $0)
                }
                PasscodeDial(title: "Сдвиг ↔", value: $offsetX, range: -0.5...0.5,
                             defaultValue: 0, tint: settings.accent) {
                    String(format: "%+.0f%%", $0 * 100)
                }
                PasscodeDial(title: "Сдвиг ↕", value: $offsetY, range: -0.5...0.5,
                             defaultValue: 0, tint: settings.accent) {
                    String(format: "%+.0f%%", $0 * 100)
                }
            }
            .disabled(photo == nil)
            .opacity(photo == nil ? 0.45 : 1)
            HStack(alignment: .top, spacing: 10) {
                Text("Крути кружки или двигай фото пальцами прямо на превью: сдвиг, щипок и поворот. Двойное касание по кружку сбрасывает его.")
                    .font(.caption)
                    .foregroundStyle(.secondary)
                Spacer(minLength: 4)
                Button("Сброс") { resetAdjustments() }
                    .font(.footnote.weight(.semibold))
                    .disabled(photo == nil)
            }
        }
    }

    private var actionSection: some View {
        PanelSection(title: "Применить") {
            Button {
                apply()
            } label: {
                HStack(spacing: 10) {
                    if engine.running {
                        ProgressView().tint(.white)
                    } else {
                        Image(systemName: "lock.rotation")
                    }
                    Text(engine.running ? "Применяю…" : "Применить")
                    Spacer()
                    if engine.installed && !engine.running {
                        Image(systemName: "checkmark.circle.fill")
                    }
                }
                .font(.headline)
                .frame(maxWidth: .infinity)
                .padding(.vertical, 10)
            }
            .buttonStyle(.borderedProminent)
            .disabled(photo == nil || engine.running)

            Text("Фото отрисуется в разрешении экрана и будет добавлено в системную галерею обоев PosterBoard. Копия сохранится в «Фото» — если новые обои не появятся сразу, их можно поставить вручную.")
                .font(.footnote)
                .foregroundStyle(.secondary)

            if let error = engine.errorMessage {
                Text(error)
                    .font(.footnote)
                    .foregroundStyle(.orange)
            } else if engine.finished && engine.installed {
                Text("Готово: файлы обоев записаны в хранилище PosterBoard и проверены. Открой галерею обоев и выбери новые.")
                    .font(.footnote)
                    .foregroundStyle(.green)
            }

            if engine.installed && !engine.running {
                Button {
                    openWallpaperSettings()
                } label: {
                    Label("Открыть настройки обоев", systemImage: "gearshape")
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 6)
                }
                .buttonStyle(.bordered)
            }
        }
    }

    private var logSection: some View {
        PanelSection(title: "Журнал") {
            ScrollView {
                VStack(alignment: .leading, spacing: 6) {
                    ForEach(Array(engine.lines.enumerated()), id: \.offset) { item in
                        Text(item.element)
                            .font(.system(.caption, design: .monospaced))
                            .foregroundStyle(.white.opacity(0.85))
                            .textSelection(.enabled)
                            .frame(maxWidth: .infinity, alignment: .leading)
                    }
                }
            }
            .frame(maxHeight: 190)
        }
    }

    // MARK: - Действия

    private func resetAdjustments() {
        zoom = 1.0
        angle = 0
        offsetX = 0
        offsetY = 0
    }

    private func apply() {
        guard let photo, !engine.running else { return }
        engine.apply(photo: photo, zoom: zoom, angle: angle, offsetX: offsetX, offsetY: offsetY)
    }

    private func openWallpaperSettings() {
        // Недокументированный маршрут, тот же приём, что и в «Коллекциях»:
        // успешное открытие не гарантирует, что показан именно раздел «Обои».
        guard let url = URL(string: "App-prefs:root=Wallpaper") else { return }
        UIApplication.shared.open(url, options: [:]) { opened in
            if !opened { alertMessage = "Открой Настройки → Обои → Добавить новые обои." }
        }
    }
}

/// Миниатюра экрана ввода кода с фото на фоне. Содержимое (часы, точки, клавиатура)
/// — только предпросмотр, поэтому по нему не нужно попадать пальцем.
struct PasscodePhonePreview: View {
    let photo: UIImage?
    @Binding var zoom: Double
    @Binding var angle: Double
    @Binding var offsetX: Double
    @Binding var offsetY: Double

    @State private var dragStart: CGSize?
    @State private var zoomStart: Double?
    @State private var angleStart: Double?

    private static let dateFormatter: DateFormatter = {
        let formatter = DateFormatter()
        formatter.locale = Locale(identifier: "ru_RU")
        formatter.dateFormat = "EEEE, d MMMM"
        return formatter
    }()

    private var dateText: String {
        let raw = Self.dateFormatter.string(from: Date())
        guard let first = raw.first else { return "" }
        return String(first).uppercased() + String(raw.dropFirst())
    }

    var body: some View {
        GeometryReader { geo in
            let w = geo.size.width
            let h = geo.size.height
            let corner = w * 0.145
            ZStack {
                Color.black
                if let photo {
                    Image(uiImage: photo)
                        .resizable()
                        .scaledToFill()
                        .frame(width: w, height: h)
                        .scaleEffect(max(0.2, zoom))
                        .rotationEffect(.degrees(angle))
                        .offset(x: CGFloat(offsetX) * w, y: CGFloat(offsetY) * h)
                        .blur(radius: 1.2)
                } else {
                    placeholder(w: w)
                }
                Color.black.opacity(photo == nil ? 0 : 0.3)
                chrome(w: w, h: h)
            }
            .frame(width: w, height: h)
            .clipShape(RoundedRectangle(cornerRadius: corner, style: .continuous))
            .overlay(
                RoundedRectangle(cornerRadius: corner, style: .continuous)
                    .stroke(.white.opacity(0.16), lineWidth: 1.2)
            )
            .overlay(alignment: .top) {
                if photo != nil {
                    Capsule()
                        .fill(.black)
                        .frame(width: w * 0.27, height: w * 0.072)
                        .padding(.top, h * 0.016)
                }
            }
            .shadow(color: .black.opacity(0.45), radius: 22, x: 0, y: 12)
            .contentShape(RoundedRectangle(cornerRadius: corner, style: .continuous))
            .gesture(dragGesture(w: w, h: h))
            .simultaneousGesture(magnifyGesture)
            .simultaneousGesture(rotateGesture)
        }
        .aspectRatio(9.0 / 19.5, contentMode: .fit)
    }

    // MARK: - Содержимое экрана

    private func placeholder(w: CGFloat) -> some View {
        VStack(spacing: w * 0.045) {
            Image(systemName: "photo.on.rectangle.angled")
                .font(.system(size: w * 0.15, weight: .light))
                .foregroundStyle(.white.opacity(0.55))
            Text("Выбери фото — оно станет фоном экрана пасскода")
                .font(.system(size: w * 0.05, weight: .medium))
                .foregroundStyle(.white.opacity(0.65))
                .multilineTextAlignment(.center)
                .padding(.horizontal, w * 0.12)
        }
    }

    private func chrome(w: CGFloat, h: CGFloat) -> some View {
        VStack(spacing: 0) {
            HStack {
                Text("9:41")
                    .font(.system(size: w * 0.048, weight: .semibold))
                Spacer()
                HStack(spacing: w * 0.018) {
                    Image(systemName: "cellularbars")
                        .font(.system(size: w * 0.04, weight: .semibold))
                    Image(systemName: "wifi")
                        .font(.system(size: w * 0.04, weight: .semibold))
                    Image(systemName: "battery.100percent")
                        .font(.system(size: w * 0.048, weight: .semibold))
                }
            }
            .foregroundStyle(.white.opacity(0.92))
            .padding(.horizontal, w * 0.09)
            .padding(.top, h * 0.02)

            Spacer().frame(height: h * 0.062)
            Image(systemName: "lock.fill")
                .font(.system(size: w * 0.054, weight: .semibold))
                .foregroundStyle(.white.opacity(0.9))
            Text(dateText)
                .font(.system(size: w * 0.052, weight: .semibold))
                .foregroundStyle(.white.opacity(0.92))
                .padding(.top, h * 0.016)
                .lineLimit(1)
                .minimumScaleFactor(0.7)
            Text("9:41")
                .font(.system(size: w * 0.215, weight: .thin))
                .foregroundStyle(.white.opacity(0.96))
                .lineLimit(1)
                .minimumScaleFactor(0.5)
                .padding(.top, -h * 0.006)
                .padding(.horizontal, w * 0.06)

            Spacer(minLength: h * 0.04)
            HStack(spacing: w * 0.048) {
                ForEach(0..<6, id: \.self) { _ in
                    Circle()
                        .stroke(.white.opacity(0.85), lineWidth: max(1.2, w * 0.006))
                        .frame(width: w * 0.04, height: w * 0.04)
                }
            }
            Spacer().frame(height: h * 0.034)
            keypad(w: w)
            Spacer().frame(height: h * 0.024)
            HStack {
                Text("Экстренный вызов")
                Spacer()
                Text("Отмена")
            }
            .font(.system(size: w * 0.044, weight: .medium))
            .foregroundStyle(.white.opacity(0.92))
            .padding(.horizontal, w * 0.1)
            Spacer().frame(height: h * 0.034)
        }
    }

    private func keypad(w: CGFloat) -> some View {
        let rows: [[String]] = [["1", "2", "3"], ["4", "5", "6"], ["7", "8", "9"], ["", "0", ""]]
        let button = w * 0.195
        return VStack(spacing: w * 0.036) {
            ForEach(Array(rows.enumerated()), id: \.offset) { rowItem in
                HStack(spacing: w * 0.075) {
                    ForEach(Array(rowItem.element.enumerated()), id: \.offset) { digitItem in
                        if digitItem.element.isEmpty {
                            Color.clear.frame(width: button, height: button)
                        } else {
                            Text(digitItem.element)
                                .font(.system(size: w * 0.092, weight: .regular))
                                .foregroundStyle(.white)
                                .frame(width: button, height: button)
                                .background(Circle().fill(.white.opacity(0.14)))
                                .overlay(Circle().stroke(.white.opacity(0.08), lineWidth: 1))
                        }
                    }
                }
            }
        }
    }

    // MARK: - Жесты

    private func dragGesture(w: CGFloat, h: CGFloat) -> some Gesture {
        DragGesture(minimumDistance: 2)
            .onChanged { value in
                guard photo != nil else { return }
                if dragStart == nil { dragStart = CGSize(width: offsetX, height: offsetY) }
                let start = dragStart ?? .zero
                let nextX = Double(start.width) + Double(value.translation.width / max(w, 1))
                let nextY = Double(start.height) + Double(value.translation.height / max(h, 1))
                offsetX = min(0.5, max(-0.5, nextX))
                offsetY = min(0.5, max(-0.5, nextY))
            }
            .onEnded { _ in dragStart = nil }
    }

    private var magnifyGesture: some Gesture {
        MagnifyGesture()
            .onChanged { value in
                guard photo != nil else { return }
                if zoomStart == nil { zoomStart = zoom }
                let base = zoomStart ?? zoom
                zoom = min(3.0, max(1.0, base * Double(value.magnification)))
            }
            .onEnded { _ in zoomStart = nil }
    }

    private var rotateGesture: some Gesture {
        RotateGesture()
            .onChanged { value in
                guard photo != nil else { return }
                if angleStart == nil { angleStart = angle }
                let base = angleStart ?? angle
                angle = min(180, max(-180, base + value.rotation.degrees))
            }
            .onEnded { _ in angleStart = nil }
    }
}
