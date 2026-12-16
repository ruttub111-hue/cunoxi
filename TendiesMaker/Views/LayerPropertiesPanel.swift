import SwiftUI

struct LayerPropertiesPanel: View {
    @Binding var layer: WallpaperLayer
    var isRemovingBackground: Bool = false
    let onPickPhoto: () -> Void
    let onRemoveBackground: () -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: 18) {
            TextField("Имя слоя", text: $layer.name)
                .textFieldStyle(.roundedBorder)
                .foregroundStyle(.black)

            GlassSlider(title: "Позиция по X", value: $layer.transform.x, range: 0...1)
            GlassSlider(title: "Позиция по Y", value: $layer.transform.y, range: 0...1)
            GlassSlider(title: "Масштаб", value: $layer.transform.scale, range: 0.1...3) {
                String(format: "%.2fx", $0)
            }
            GlassSlider(title: "Поворот", value: $layer.transform.rotationDegrees, range: -180...180) {
                String(format: "%.0f°", $0)
            }

            Divider().background(.white.opacity(0.15))

            switch layer.kind {
            case .shape: shapeControls
            case .gradient: gradientControls
            case .text: textControls
            case .particles: particlesControls
            case .brush: brushControls
            case .photo: photoControls
            case .video: videoControls
            }

            Divider().background(.white.opacity(0.15))
            animationControls

            Divider().background(.white.opacity(0.15))
            visibilityControls
        }
        .tint(.white)
        .foregroundStyle(.white)
    }

    // MARK: - Фигура

    @ViewBuilder
    private var shapeControls: some View {
        if let binding = Binding($layer.shape) {
            Picker("Форма", selection: binding.kind) {
                Text("Прямоугольник").tag(ShapeKind.rectangle)
                Text("Скруглённый").tag(ShapeKind.roundedRectangle)
                Text("Круг").tag(ShapeKind.circle)
                Text("Треугольник").tag(ShapeKind.triangle)
            }
            .pickerStyle(.segmented)

            GlassSlider(title: "Ширина", value: binding.width, range: 0.05...1) { String(format: "%.0f%%", $0 * 100) }
            GlassSlider(title: "Высота", value: binding.height, range: 0.05...1) { String(format: "%.0f%%", $0 * 100) }
            if binding.wrappedValue.kind == .roundedRectangle {
                GlassSlider(title: "Радиус угла", value: binding.cornerRadius, range: 0...80)
            }
            GlassSlider(title: "Прозрачность", value: binding.opacity, range: 0...1) { String(format: "%.0f%%", $0 * 100) }
            ColorHexField(title: "Цвет", hex: binding.colorHex)
        }
    }

    // MARK: - Градиент

    @ViewBuilder
    private var gradientControls: some View {
        if let binding = Binding($layer.gradient) {
            ColorHexField(title: "Цвет сверху", hex: binding.colorHexTop)
            ColorHexField(title: "Цвет снизу", hex: binding.colorHexBottom)
            GlassSlider(title: "Угол", value: binding.angleDegrees, range: 0...360) { String(format: "%.0f°", $0) }
            GlassSlider(title: "Прозрачность", value: binding.opacity, range: 0...1) { String(format: "%.0f%%", $0 * 100) }
        }
    }

    // MARK: - Текст

    @ViewBuilder
    private var textControls: some View {
        if let binding = Binding($layer.text) {
            TextField("Текст", text: binding.text)
                .textFieldStyle(.roundedBorder)
                .foregroundStyle(.black)
            GlassSlider(title: "Размер шрифта", value: binding.fontSize, range: 10...120)
            Toggle("Жирный", isOn: binding.bold)
            Picker("Выравнивание", selection: binding.alignment) {
                Text("Слева").tag("leading")
                Text("По центру").tag("center")
                Text("Справа").tag("trailing")
            }
            .pickerStyle(.segmented)
            ColorHexField(title: "Цвет текста", hex: binding.colorHex)
        }
    }

    // MARK: - Частицы

    @ViewBuilder
    private var particlesControls: some View {
        if let binding = Binding($layer.particles) {
            Picker("Стиль", selection: binding.style) {
                ForEach(ParticleStyle.allCases, id: \.self) { style in
                    Text(style.title).tag(style)
                }
            }
            .pickerStyle(.segmented)
            GlassSlider(title: "Плотность", value: binding.density, range: 0...1) { String(format: "%.0f%%", $0 * 100) }
            GlassSlider(title: "Скорость", value: binding.speed, range: 0...1) { String(format: "%.0f%%", $0 * 100) }
        }
    }

    // MARK: - Кисть

    @ViewBuilder
    private var brushControls: some View {
        if let binding = Binding($layer.brush) {
            ColorHexField(title: "Цвет линии", hex: binding.strokeColorHex)
            GlassSlider(title: "Толщина линии", value: binding.lineWidth, range: 1...40)

            Text("Рисуй пальцем прямо здесь:")
                .font(.caption)
                .foregroundStyle(.secondary)
            BrushDrawingCanvas(data: binding, canvasSize: CGSize(width: 300, height: 300))
                .frame(width: 300, height: 300)
                .background(RoundedRectangle(cornerRadius: 16).fill(.white.opacity(0.06)))

            Button(role: .destructive) {
                binding.wrappedValue.strokes = []
            } label: {
                Label("Очистить рисунок", systemImage: "trash")
            }
        }
    }

    // MARK: - Фото

    @ViewBuilder
    private var photoControls: some View {
        if let binding = Binding($layer.photo) {
            Button {
                onPickPhoto()
            } label: {
                Label(binding.wrappedValue.fileName.isEmpty ? "Выбрать фото" : "Заменить фото",
                      systemImage: "photo.badge.plus")
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 8)
            }
            .buttonStyle(.borderedProminent)
            .tint(.white.opacity(0.25))

            Picker("Вписывание", selection: binding.fitMode) {
                ForEach(PhotoFitMode.allCases, id: \.self) { mode in
                    Text(mode.title).tag(mode)
                }
            }
            .pickerStyle(.segmented)

            GlassSlider(title: "Скругление углов", value: binding.cornerRadius, range: 0...100)

            Text("Фильтр").font(.subheadline.weight(.medium))
            Picker("Фильтр", selection: binding.filter) {
                ForEach(PhotoFilter.allCases, id: \.self) { filter in
                    Text(filter.title).tag(filter)
                }
            }
            .pickerStyle(.segmented)

            GlassSlider(title: "Яркость", value: binding.brightness, range: -0.5...0.5) { String(format: "%+.2f", $0) }
            GlassSlider(title: "Контраст", value: binding.contrast, range: -0.5...1.0) { String(format: "%+.2f", $0) }
            GlassSlider(title: "Насыщенность", value: binding.saturation, range: -1...1) { String(format: "%+.2f", $0) }
            GlassSlider(title: "Температура", value: binding.temperature, range: -1...1) { String(format: "%+.2f", $0) }
            GlassSlider(title: "Оттенок", value: binding.tint, range: -1...1) { String(format: "%+.2f", $0) }
            GlassSlider(title: "Размытие (жидкое стекло)", value: binding.blurRadius, range: 0...20)

            Toggle("Поверх часов (эффект глубины)", isOn: binding.renderAboveClock)

            Button {
                onRemoveBackground()
            } label: {
                if isRemovingBackground {
                    HStack {
                        ProgressView().tint(.white)
                        Text("Вырезаю фон…")
                    }
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 8)
                } else {
                    Label(binding.wrappedValue.backgroundRemoved ? "Фон вырезан ✓" : "Вырезать фон", systemImage: "person.crop.rectangle")
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 8)
                }
            }
            .buttonStyle(.bordered)
            .tint(.white.opacity(0.5))
            .disabled(isRemovingBackground || binding.wrappedValue.fileName.isEmpty)

            Text("Вырезание фона распознаёт силуэт человека (Vision) — для кадров без людей или со сложными краями результат может быть неточным.")
                .font(.caption2)
                .foregroundStyle(.secondary)
        }
    }

    // MARK: - Видео

    @ViewBuilder
    private var videoControls: some View {
        Text("Слой «Видео» хранит превью-кадр и ссылку на файл. Живое проигрывание видео как обоев средствами обычного (без джейлбрейка) iOS не поддерживается системой — экспорт даст статичный кадр с иконкой play.")
            .font(.caption)
            .foregroundStyle(.secondary)
    }

    // MARK: - Анимация (общая для любого типа слоя)

    private var animationControls: some View {
        // Explicit lookup avoids the Binding.animation(_:) method with the same name.
        let animationBinding: Binding<LayerAnimation> = $layer[dynamicMember: \.animation]

        return VStack(alignment: .leading, spacing: 14) {
            Text("Анимация (всегда в цикле)")
                .font(.subheadline.weight(.semibold))

            Picker("Тип", selection: animationBinding.type) {
                ForEach(LayerAnimationType.allCases, id: \.self) { (type: LayerAnimationType) in
                    Text(type.title).tag(type)
                }
            }

            if layer.animation.type != .none {
                GlassSlider(title: "Длительность", value: animationBinding.duration, range: 0.1...3) {
                    String(format: "%.1f с", $0)
                }
                GlassSlider(title: "Сила", value: animationBinding.strength, range: 0...1) {
                    String(format: "%.2f", $0)
                }
            }

            Text("Анимация видна в живом превью (и в полноэкранном просмотре по значку глаза). В экспортированный .tendies попадает один замороженный кадр — статичные обои не умеют сами двигаться без приложения-хоста.")
                .font(.caption2)
                .foregroundStyle(.secondary)
        }
    }

    // MARK: - Видимость по состояниям экрана

    private var visibilityControls: some View {
        VStack(alignment: .leading, spacing: 10) {
            Text("Показывать слой в состояниях")
                .font(.subheadline.weight(.semibold))
            Toggle("Показывать: Заблокирован", isOn: $layer.showOnLocked)
            Toggle("Показывать: Разблокирован", isOn: $layer.showOnUnlocked)
            Toggle("Показывать: AOD", isOn: $layer.showOnAOD)
        }
    }
}

/// Текстовое поле для HEX-цвета с цветным кружком-превью
struct ColorHexField: View {
    let title: String
    @Binding var hex: String

    var body: some View {
        HStack {
            Text(title)
                .font(.subheadline.weight(.medium))
            Spacer()
            Circle()
                .fill(Color(hex: hex))
                .frame(width: 22, height: 22)
                .overlay(Circle().stroke(.white.opacity(0.4), lineWidth: 1))
            TextField("#RRGGBB", text: $hex)
                .textFieldStyle(.roundedBorder)
                .foregroundStyle(.black)
                .frame(width: 100)
                .autocapitalization(.none)
        }
    }
}
