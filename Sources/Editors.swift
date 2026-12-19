import SwiftUI
import PhotosUI
import UIKit

@MainActor
struct PasscodeStudio: View {
    @Binding var draft: ThemeDraft
    let model: String
    @State private var pickedWhole: PhotosPickerItem?
    @State private var pickedTile: PhotosPickerItem?
    @State private var tile = 1
    @State private var editing = false
    @State private var controls = true
    @State private var undo: [ThemeDraft] = []
    @State private var redo: [ThemeDraft] = []
    @State private var startDrag: ThemeDraft?
    @State private var startZoom: ThemeDraft?
    @State private var export: ShareDocument?
    @State private var issue: String?
    @State private var loadWhole: Task<Void,Never>?
    @State private var loadTile: Task<Void,Never>?

    var body: some View {
        ScrollView {
            VStack(spacing:16) {
                StudioCard {
                    PhotosPicker(selection:$pickedWhole,matching:.images) {
                        StudioRow(title:draft.image == nil ? "Выбрать общее фото" : "Заменить общее фото",icon:"photo")
                    }.buttonStyle(.plain)
                    Divider().padding(.leading,57)
                    Button {
                        editing.toggle()
                    } label: {
                        StudioRow(title:editing ? "Показать кружки" : "Перейти в режим изображения",
                                  icon:editing ? "circle.grid.3x3.fill" : "rectangle.inset.filled",tint:.cyan)
                    }.buttonStyle(.plain).disabled(draft.image == nil)
                }
                StudioSection(title:"Интерактивное превью",tag:model)
                previewCard
                StudioSection(title:"Действия")
                actionsCard
                Text("Это редактор дизайна: ввод кода и установка темы на системный экран не выполняются.")
                    .font(.footnote).foregroundStyle(.secondary).frame(maxWidth:.infinity,alignment:.leading).padding(.horizontal,4)
            }.padding(16).frame(maxWidth:530).frame(maxWidth:.infinity)
        }.background(Color.black.ignoresSafeArea())
            .navigationTitle("Кастомизация пароля").navigationBarTitleDisplayMode(.inline)
            .onChange(of:pickedWhole) { _,item in importWhole(item) }
            .onChange(of:pickedTile) { _,item in importTile(item,number:tile) }
            .sheet(item:$export) { StudioShare(item:$0) }
            .alert("Tendies Studio",isPresented:Binding(get:{issue != nil},set:{ if !$0 { issue=nil } })) {
                Button("ОК",role:.cancel) { issue=nil }
            } message: { Text(issue ?? "") }
            .onDisappear { loadWhole?.cancel(); loadTile?.cancel() }
    }

    private var previewCard: some View {
        StudioCard {
            VStack(spacing:13) {
                Toggle("Кастомное разрешение (PNG)",isOn:$draft.custom).font(.subheadline.weight(.semibold))
                if draft.custom {
                    HStack {
                        TextField("Ширина",text:$draft.width).keyboardType(.numberPad).textFieldStyle(.roundedBorder)
                            .accessibilityLabel("Ширина PNG")
                        Text("×").foregroundStyle(.secondary)
                        TextField("Высота",text:$draft.height).keyboardType(.numberPad).textFieldStyle(.roundedBorder)
                            .accessibilityLabel("Высота PNG")
                    }
                    Text("256–4096 px на сторону, до 12 мегапикселей.").font(.caption).foregroundStyle(.secondary)
                }
                Divider()
                if draft.image != nil {
                    Toggle("Растянуть",isOn:Binding(get:{draft.pose.stretch},set:{ v in change { $0.pose.stretch=v } }))
                        .font(.subheadline.weight(.semibold))
                    Button {
                        editing=false
                    } label: {
                        Label("Нарезать на кружочки",systemImage:"circle.grid.3x3.fill").font(.subheadline.bold()).frame(maxWidth:.infinity).padding(.vertical,4)
                    }.buttonStyle(.borderedProminent).tint(StudioStyle.blue).padding(.bottom,1)
                }
                preview.frame(width:224,height:282).padding(.vertical,8).frame(maxWidth:.infinity)
                Divider()
                DisclosureGroup("Редактировать",isExpanded:$controls) {
                    VStack(alignment:.leading,spacing:10) {
                        HStack {
                            Text("Панель управления").font(.caption.weight(.semibold)).foregroundStyle(.secondary)
                            Spacer()
                            Text("X \(Int(draft.pose.x*100)) · Y \(Int(draft.pose.y*100)) · \(Int(draft.pose.zoom*100))% · \(draft.pose.turns*90)°")
                                .font(.system(.caption2,design:.monospaced)).padding(.horizontal,6).padding(.vertical,5)
                                .background(.white.opacity(0.10),in:Capsule())
                        }
                        if draft.image != nil {
                            Button { editing = true } label: {
                                Label("Кадрировать пальцем",systemImage:"crop").frame(maxWidth:.infinity)
                            }.buttonStyle(.bordered)
                        }
                        HStack {
                            Button { undoStep() } label: { Image(systemName:"arrow.uturn.backward").frame(maxWidth:.infinity).frame(minHeight:30) }
                                .accessibilityLabel("Отменить").disabled(undo.isEmpty)
                            Button { redoStep() } label: { Image(systemName:"arrow.uturn.forward").frame(maxWidth:.infinity).frame(minHeight:30) }
                                .accessibilityLabel("Повторить").disabled(redo.isEmpty)
                            Button { change { $0.pose=$0.pose.rotated }; editing=true } label: { Image(systemName:"rotate.right").frame(maxWidth:.infinity).frame(minHeight:30) }
                                .accessibilityLabel("Повернуть на 90 градусов").disabled(draft.image == nil)
                            Button { change { $0.pose=PhotoPose() } } label: { Image(systemName:"arrow.counterclockwise").frame(maxWidth:.infinity).frame(minHeight:30) }
                                .accessibilityLabel("Сбросить кадрирование").disabled(draft.image == nil)
                        }.buttonStyle(.bordered)
                        HStack {
                            Text("Кружок").font(.subheadline)
                            Picker("Кружок",selection:$tile) { ForEach(StudioArt.digits,id:\.self) { Text(String($0)).tag($0) } }
                            Spacer(minLength:0)
                            PhotosPicker(selection:$pickedTile,matching:.images) { Label("Фото",systemImage:"photo.badge.plus") }.buttonStyle(.bordered)
                            if draft.tiles[tile] != nil {
                                Button(role:.destructive) { change { $0.tiles.removeValue(forKey:tile) } } label: { Image(systemName:"trash") }
                                    .accessibilityLabel("Убрать фото кружка")
                            }
                        }
                    }.padding(.top,12)
                }.font(.subheadline.weight(.semibold)).tint(.white)
            }.padding(14)
        }
    }

    private var preview: some View {
        GeometryReader { geo in
            KeyArt(draft:draft,editing:editing,selection:editing ? nil : tile)
                .clipShape(RoundedRectangle(cornerRadius:18))
                .overlay { RoundedRectangle(cornerRadius:18).strokeBorder(StudioStyle.border,lineWidth:1) }
                .contentShape(Rectangle())
                .gesture(DragGesture(minimumDistance:3).onChanged { v in
                    guard editing, draft.image != nil else { return }
                    if startDrag == nil { startDrag = draft }
                    guard let prior = startDrag else { return }
                    draft.pose.x=max(-3,min(3,prior.pose.x+Double(v.translation.width/geo.size.width)))
                    draft.pose.y=max(-3,min(3,prior.pose.y+Double(v.translation.height/geo.size.height)))
                }.onEnded { _ in
                    if let prior = startDrag { remember(prior) }
                    startDrag=nil
                })
                .simultaneousGesture(MagnificationGesture().onChanged { v in
                    guard editing, draft.image != nil else { return }
                    if startZoom == nil { startZoom=draft }
                    guard let prior=startZoom else { return }
                    draft.pose.zoom=max(1,min(5,prior.pose.zoom*Double(v)))
                }.onEnded { _ in
                    if let prior=startZoom { remember(prior) }
                    startZoom=nil
                })
                .onTapGesture(coordinateSpace:.local) { p in
                    guard !editing else { return }
                    if let index=StudioArt.circles(geo.size).firstIndex(where:{ $0.contains(p) }) {
                        tile=StudioArt.digits[index]
                    }
                }
        }
    }

    private var actionsCard: some View {
        StudioCard {
            HStack {
                Image(systemName:"globe").foregroundStyle(StudioStyle.blue).frame(width:26)
                Text("Язык букв").font(.subheadline.weight(.semibold))
                Spacer()
                Picker("Язык букв",selection:$draft.language) {
                    ForEach(DigitLanguage.allCases) { Text($0.rawValue).tag($0) }
                }.labelsHidden().tint(.secondary)
            }.padding(14)
            Divider().padding(.horizontal,14)
            VStack(alignment:.leading,spacing:8) {
                Toggle("Жирный шрифт",isOn:$draft.fontBold)
                Toggle("Показывать цифры",isOn:$draft.showDigits)
                HStack {
                    Text("Затемнение")
                    Slider(value:$draft.dim,in:0...0.72)
                    Text("\(Int(draft.dim*100))%").foregroundStyle(.secondary).monospacedDigit()
                }
            }.font(.subheadline).padding(14)
            Divider().padding(.leading,57)
            Button { writePNG() } label: {
                StudioRow(title:"Сохранить дизайн PNG",icon:"square.and.arrow.up",tint:.purple)
            }.buttonStyle(.plain)
            Divider().padding(.leading,57)
            Button {
                change { $0=ThemeDraft() }; editing=false
            } label: {
                StudioRow(title:"Сбросить превью",icon:"arrow.counterclockwise",tint:.orange,arrow:false)
            }.buttonStyle(.plain).foregroundStyle(.orange)
        }
    }

    private func importWhole(_ item: PhotosPickerItem?) {
        guard let item else { return }
        loadWhole?.cancel()
        loadWhole=Task {
            do {
                let image=try await StudioArt.load(item)
                guard !Task.isCancelled else { return }
                change { $0.image=image; $0.pose=PhotoPose() }
                editing=true
            } catch {
                if !Task.isCancelled { issue="Не удалось открыть выбранное фото." }
            }
            if !Task.isCancelled { pickedWhole=nil }
        }
    }

    private func importTile(_ item: PhotosPickerItem?, number: Int) {
        guard let item else { return }
        loadTile?.cancel()
        loadTile=Task {
            do {
                let image=try await StudioArt.load(item)
                guard !Task.isCancelled else { return }
                change { $0.tiles[number]=image }; editing=false
            } catch {
                if !Task.isCancelled { issue="Не удалось открыть фото для кружка." }
            }
            if !Task.isCancelled { pickedTile=nil }
        }
    }

    private func remember(_ item: ThemeDraft) {
        undo.append(item)
        if undo.count>12 { undo.removeFirst() }
        redo=[]
    }
    private func change(_ update:(inout ThemeDraft)->Void) {
        let prior=draft
        var next=prior
        update(&next)
        remember(prior)
        draft=next
    }
    private func undoStep() {
        guard let previous=undo.popLast() else { return }
        redo.append(draft); draft=previous
        if draft.image == nil { editing=false }
    }
    private func redoStep() {
        guard let next=redo.popLast() else { return }
        undo.append(draft); draft=next
    }
    private func writePNG() {
        let pixels: (Int,Int)
        if draft.custom {
            guard let size=StudioMath.pixels(width:draft.width,height:draft.height) else {
                issue="Укажи от 256 до 4096 пикселей на сторону, не больше 12 Мп."; return
            }
            pixels=size
        } else { pixels=(1080,1368) }
        export=StudioExport.png(KeyArt(draft:draft,watermark:true),width:pixels.0,height:pixels.1,name:"Tendies-Design.png")
        if export == nil { issue="PNG сохранить не удалось." }
    }
}

@MainActor
struct WallpaperStudio: View {
    @Binding var draft: WallpaperDraft
    let model: String
    let pixels: CGSize
    @State private var picked: PhotosPickerItem?
    @State private var loading: Task<Void,Never>?
    @State private var export: ShareDocument?
    @State private var issue: String?
    @State private var start: PhotoPose?
    @State private var pinch: Double?
    @State private var clock = true
    var body: some View {
        ScrollView {
            VStack(spacing:16) {
                StudioSection(title:"Предпросмотр",tag:model)
                StudioCard {
                    GeometryReader { geo in
                        ZStack(alignment:.top) {
                            WallpaperArt(draft:draft)
                            if clock {
                                VStack(spacing:0) {
                                    Text("ЭКРАН БЛОКИРОВКИ").font(.caption2.weight(.bold)).tracking(1.2)
                                    Text("12:14").font(.system(size:45,weight:.semibold,design:.rounded))
                                }.shadow(color:.black.opacity(0.4),radius:3).padding(.top,26).allowsHitTesting(false)
                            }
                        }.clipShape(RoundedRectangle(cornerRadius:22)).contentShape(Rectangle())
                            .gesture(DragGesture().onChanged { v in
                                guard draft.image != nil else { return }
                                if start == nil { start=draft.pose }
                                guard let old=start else { return }
                                draft.pose.x=max(-3,min(3,old.x+Double(v.translation.width/geo.size.width)))
                                draft.pose.y=max(-3,min(3,old.y+Double(v.translation.height/geo.size.height)))
                            }.onEnded { _ in start=nil })
                            .simultaneousGesture(MagnificationGesture().onChanged { v in
                                guard draft.image != nil else { return }
                                if pinch == nil { pinch=draft.pose.zoom }
                                draft.pose.zoom=max(1,min(5,(pinch ?? 1)*Double(v)))
                            }.onEnded { _ in pinch=nil })
                    }.aspectRatio(max(0.34,min(0.65,pixels.width/max(1,pixels.height))),contentMode:.fit)
                        .frame(maxHeight:330).frame(maxWidth:.infinity).padding(16)
                }
                StudioCard {
                    PhotosPicker(selection:$picked,matching:.images) {
                        StudioRow(title:"Выбрать фото",icon:"photo")
                    }.buttonStyle(.plain)
                    Divider().padding(.horizontal,14)
                    VStack(spacing:10) {
                        Toggle("Часы в превью",isOn:$clock)
                        HStack { Text("Затемнение"); Slider(value:$draft.shade,in:0...0.7) }
                        HStack {
                            Button("Повернуть",systemImage:"rotate.right") { draft.pose=draft.pose.rotated }.disabled(draft.image == nil)
                            Spacer()
                            Button("Сбросить кадр") { draft.pose=PhotoPose() }.disabled(draft.image == nil)
                        }.buttonStyle(.bordered)
                    }.font(.subheadline).padding(14)
                    Divider().padding(.leading,57)
                    Button {
                        export=StudioExport.png(WallpaperArt(draft:draft),width:max(256,Int(pixels.width)),height:max(256,Int(pixels.height)),name:"Tendies-Wallpaper.png")
                        if export == nil { issue="PNG сохранить не удалось." }
                    } label: {
                        StudioRow(title:"Сохранить обои",detail:"\(Int(pixels.width)) × \(Int(pixels.height)) · без часов",icon:"square.and.arrow.up",tint:.purple)
                    }.buttonStyle(.plain)
                }
                Text("Сохрани изображение в «Фото», затем открой «Настройки» → «Обои» на iPhone.")
                    .font(.footnote).foregroundStyle(.secondary).frame(maxWidth:.infinity,alignment:.leading)
            }.padding(16).frame(maxWidth:530).frame(maxWidth:.infinity)
        }.background(Color.black.ignoresSafeArea())
            .navigationTitle("Кастомные обои").navigationBarTitleDisplayMode(.inline)
            .sheet(item:$export) { StudioShare(item:$0) }
            .onChange(of:picked) { _,item in
                guard let item else { return }
                loading?.cancel()
                loading=Task {
                    do {
                        let image=try await StudioArt.load(item)
                        if !Task.isCancelled { draft.image=image; draft.pose=PhotoPose() }
                    } catch { if !Task.isCancelled { issue="Не удалось открыть фото." } }
                    if !Task.isCancelled { picked=nil }
                }
            }
            .onDisappear { loading?.cancel() }
            .alert("Tendies Studio",isPresented:Binding(get:{issue != nil},set:{ if !$0 { issue=nil } })) {
                Button("ОК",role:.cancel) { issue=nil }
            } message: { Text(issue ?? "") }
    }
}

