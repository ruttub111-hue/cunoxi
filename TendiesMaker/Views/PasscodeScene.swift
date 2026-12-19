import SwiftUI

struct PasscodeScene: View {
    var background: UIImage?
    var keys: [String: UIImage] = [:]
    var selected: String?
    var guides = true
    var bold = false
    var russian = true
    var onKey: ((String) -> Void)?
    var body: some View {
        GeometryReader { geo in
            let w = geo.size.width
            let h = geo.size.height
            ZStack {
                Color.black
                if let background {
                    Image(uiImage: background).resizable().scaledToFill().frame(width: w, height: h).clipped()
                    LinearGradient(colors: [.black.opacity(0.35), .clear, .black.opacity(0.18)], startPoint: .top, endPoint: .bottom)
                }
                VStack(spacing: 12) {
                    Image(systemName: "lock.fill").font(.system(size: w * 0.07))
                    Text(russian ? "Введите код-пароль" : "Enter Passcode").font(.system(size: w * 0.055, weight: .semibold))
                    HStack(spacing: 10) { ForEach(0..<6) { _ in Circle().stroke(.white.opacity(0.85), lineWidth: 1).frame(width: 8, height: 8) } }
                }.foregroundStyle(.white).position(x: w / 2, y: h * 0.20)
                ForEach(PasscodeKeypadLayout.keyOrder, id: \.self) { key in
                    let position = PasscodeKeypadLayout.gridPosition(for: key)
                    let diameter = w * 0.205
                    Button { onKey?(key) } label: {
                        ZStack {
                            Circle().fill(keys[key] == nil ? .white.opacity(background == nil ? 0.2 : 0.15) : .black.opacity(0.25))
                            if let image = keys[key] {
                                let circle = max(1, min(image.size.width * 0.75, image.size.height))
                                Image(uiImage: image).resizable()
                                    .frame(width: image.size.width * diameter / circle, height: image.size.height * diameter / circle)
                            }
                            if guides || keys[key] == nil {
                                Text(key).font(.system(size: w * 0.09, weight: bold ? .bold : .regular)).foregroundStyle(.white)
                                    .shadow(color: .black.opacity(0.6), radius: 3)
                            }
                        }.frame(width: diameter, height: diameter).clipShape(Circle())
                            .overlay(Circle().stroke(selected == key ? Color.cyan : .white.opacity(guides ? 0.24 : 0.08), lineWidth: selected == key ? 3 : 1))
                    }.buttonStyle(.plain).disabled(onKey == nil)
                        .accessibilityLabel("Клавиша \(key)")
                        .position(x: w * (0.23 + CGFloat(position.column) * 0.27), y: h * (0.43 + CGFloat(position.row) * 0.125))
                }
                HStack {
                    Text(russian ? "Экстренный вызов" : "Emergency")
                    Spacer()
                    Text(russian ? "Отменить" : "Cancel")
                }.font(.system(size: w * 0.037)).foregroundStyle(.white).padding(.horizontal, w * 0.1)
                    .position(x: w / 2, y: h * 0.92)
                Capsule().fill(.white).frame(width: w * 0.36, height: 4).position(x: w / 2, y: h * 0.975)
            }.frame(width: w, height: h).clipShape(RoundedRectangle(cornerRadius: w * 0.11))
                .overlay(RoundedRectangle(cornerRadius: w * 0.11).stroke(.white.opacity(0.15)))
        }.aspectRatio(9.0 / 19.5, contentMode: .fit)
    }
}

struct PasscodeCropEditor: View {
    let image: UIImage
    let digit: String?
    let existingBackground: UIImage?
    let existingKeys: [String: UIImage]
    let initial: PasscodePhotoSettings
    let onSave: (PasscodeArtwork) -> Void
    @Environment(\.dismiss) private var dismiss
    @State private var settings: PasscodePhotoSettings
    @State private var rendered: UIImage?
    @State private var keyImage: UIImage?
    @State private var rendering = true
    @State private var history: [PasscodePhotoSettings] = []
    @State private var future: [PasscodePhotoSettings] = []
    @State private var navigatingHistory = false
    @State private var lastHistoryTime: TimeInterval = 0
    @State private var dragStart: CGSize?
    @State private var zoomStart: Double?
    @State private var angleStart: Double?
    init(image: UIImage, digit: String?, background: UIImage?, keys: [String: UIImage],
         initial: PasscodePhotoSettings, onSave: @escaping (PasscodeArtwork) -> Void) {
        self.image = image; self.digit = digit; self.existingBackground = background
        self.existingKeys = keys; self.initial = initial; self.onSave = onSave
        _settings = State(initialValue: initial)
    }
    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(spacing: 20) {
                    Text(digit.map { "Фото только для клавиши \($0)" } ?? "Целое фото на фоне код-пароля")
                        .font(.subheadline).foregroundStyle(.secondary)
                    PasscodeScene(background: digit == nil ? rendered : existingBackground, keys: sceneKeys, selected: digit)
                        .frame(maxWidth: 270).frame(maxWidth: .infinity)
                        .contentShape(Rectangle())
                        .gesture(DragGesture().onChanged { value in
                            if dragStart == nil { dragStart = CGSize(width: settings.offsetX, height: settings.offsetY) }
                            let origin = dragStart ?? .zero
                            settings.offsetX = min(0.5, max(-0.5, Double(origin.width) + Double(value.translation.width / 270)))
                            settings.offsetY = min(0.5, max(-0.5, Double(origin.height) + Double(value.translation.height / 585)))
                        }.onEnded { _ in dragStart = nil })
                        .simultaneousGesture(MagnifyGesture().onChanged { value in
                            if zoomStart == nil { zoomStart = settings.zoom }
                            settings.zoom = min(4, max(1, (zoomStart ?? 1) * Double(value.magnification)))
                        }.onEnded { _ in zoomStart = nil })
                        .simultaneousGesture(RotateGesture().onChanged { value in
                            if angleStart == nil { angleStart = settings.angle }
                            settings.angle = min(180, max(-180, (angleStart ?? 0) + value.rotation.degrees))
                        }.onEnded { _ in angleStart = nil })
                    if rendering { ProgressView("Обновляю превью…") }
                    LiquidGlassCard {
                        VStack(spacing: 15) {
                            Picker("Расположение", selection: $settings.fit) {
                                ForEach(PasscodePhotoFit.allCases) { Text($0.title).tag($0) }
                            }.pickerStyle(.segmented)
                            Text("«Вписать» показывает фото целиком. Двигай, увеличивай и поворачивай его жестами; кружки показывают расположение клавиш.")
                                .font(.caption).foregroundStyle(.secondary)
                            Slider(value: $settings.zoom, in: 1...4) { Text("Масштаб") }
                            Slider(value: $settings.angle, in: -180...180) { Text("Поворот") }
                            Picker("Фильтр", selection: $settings.filter) {
                                ForEach(PasscodePhotoFilter.allCases) { Text($0.title).tag($0) }
                            }
                            HStack { Text("Яркость"); Slider(value: $settings.brightness, in: -0.5...0.5) }
                            HStack { Text("Насыщенность"); Slider(value: $settings.saturation, in: -1...1) }
                            DisclosureGroup("Дополнительные настройки") {
                                VStack(spacing: 14) {
                                    HStack { Text("Контраст"); Slider(value: $settings.contrast, in: -0.5...0.5) }
                                    HStack { Text("Температура"); Slider(value: $settings.temperature, in: -1...1) }
                                    HStack { Text("Оттенок"); Slider(value: $settings.tint, in: -1...1) }
                                    Button("Отразить по горизонтали", systemImage: "arrow.left.and.right") { settings.flipHorizontal.toggle() }
                                    Button("Отразить по вертикали", systemImage: "arrow.up.and.down") { settings.flipVertical.toggle() }
                                    Button("Повернуть на 90°", systemImage: "rotate.right") { settings.rotateQuarter(1) }
                                }.padding(.top, 14)
                            }
                            HStack {
                                Button("Отменить", systemImage: "arrow.uturn.backward") {
                                    guard let previous = history.popLast() else { return }
                                    future.append(settings); navigatingHistory = true; settings = previous
                                }.disabled(history.isEmpty)
                                Spacer()
                                Button("Повторить", systemImage: "arrow.uturn.forward") {
                                    guard let next = future.popLast() else { return }
                                    history.append(settings); navigatingHistory = true; settings = next
                                }.disabled(future.isEmpty)
                            }
                            Button("Сбросить кадр") { settings = initial }
                        }
                    }
                }.padding(20)
            }.background(Color.black)
                .navigationTitle(digit.map { "Клавиша \($0)" } ?? "Фото фона").navigationBarTitleDisplayMode(.inline)
                .toolbar {
                    ToolbarItem(placement: .cancellationAction) { Button("Отмена") { dismiss() } }
                    ToolbarItem(placement: .confirmationAction) {
                        Button("Готово") { onSave(PasscodeArtwork(image: image, settings: settings.normalized())); dismiss() }
                            .disabled(rendering || (digit == nil ? rendered == nil : keyImage == nil))
                    }
                }
                .onChange(of: settings) { old, _ in
                    if navigatingHistory { navigatingHistory = false; return }
                    let now = Date.timeIntervalSinceReferenceDate
                    if now - lastHistoryTime > 0.35 {
                        history.append(old)
                        if history.count > 30 { history.removeFirst() }
                        lastHistoryTime = now
                    }
                    future.removeAll()
                }
                .task(id: settings) { await updatePreview() }
        }
    }
    private var sceneKeys: [String: UIImage] {
        var keys = existingKeys
        if let digit, let keyImage { keys[digit] = keyImage }
        return keys
    }
    @MainActor private func updatePreview() async {
        rendering = true
        try? await Task.sleep(nanoseconds: 80_000_000)
        guard !Task.isCancelled else { return }
        let source = PasscodeArtwork(image: image, settings: settings.normalized())
        let digit = digit
        let result = await Task.detached(priority: .userInitiated) { () -> (UIImage?, UIImage?) in
            let screen = CGSize(width: 540, height: 1170)
            if let digit {
                let png = IndependentKeyRenderer.render([digit: source], screen: screen)[digit]
                return (nil, png.flatMap { UIImage(data: $0) })
            }
            return (IndependentKeyRenderer.background(source, screen: screen), nil)
        }.value
        guard !Task.isCancelled else { return }
        rendered = result.0; keyImage = result.1; rendering = false
    }
}
