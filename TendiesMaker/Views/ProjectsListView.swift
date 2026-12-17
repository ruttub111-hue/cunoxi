import SwiftUI
import UniformTypeIdentifiers

struct ProjectsListView: View {
    @ObservedObject var store: ProjectsStore
    @EnvironmentObject private var lock: PasscodeLockController
    @State private var openedProject: WallpaperProject?
    @State private var showingImporter = false
    @State private var importError: String?
    @State private var importing = false

    var body: some View {
        NavigationStack {
            ZStack {
                MenuBackground()

                ScrollView {
                    VStack(spacing: 20) {
                        header
                        if store.projects.isEmpty {
                            emptyState
                        } else {
                            LiquidGlassCard {
                                VStack(spacing: 0) {
                                    ForEach(Array(store.projects.enumerated()), id: \.element.id) { index, project in
                                        projectRow(project)
                                        if index < store.projects.count - 1 {
                                            Divider().background(.white.opacity(0.1))
                                        }
                                    }
                                }
                            }
                            .padding(.horizontal, 20)
                        }
                    }
                    .padding(.bottom, 40)
                }
            }
            .navigationDestination(item: $openedProject) { project in
                EditorView(projectID: project.id, store: store)
            }
            .overlay {
                if importing { ProgressView("Открываю проект…").padding(20).background(.ultraThinMaterial, in: RoundedRectangle(cornerRadius: 20)) }
            }
            .fileImporter(
                isPresented: $showingImporter,
                allowedContentTypes: [.item],
                onCompletion: handleImport
            )
            .alert("Не получилось импортировать", isPresented: .constant(importError != nil)) {
                Button("Ок") { importError = nil }
            } message: {
                Text(importError ?? "")
            }
            .onChange(of: lock.locked) { _, locked in
                if locked {
                    showingImporter = false
                    importError = nil
                }
            }
        }
    }

    private var header: some View {
        HStack {
            Text("Обои")
                .font(.largeTitle.weight(.bold))
                .foregroundStyle(.white)
            Spacer()
            Menu {
                Button {
                    let project = store.createProject()
                    openedProject = project
                } label: {
                    Label("Создать проект", systemImage: "plus.square")
                }
                Button {
                    showingImporter = true
                } label: {
                    Label("Импортировать .tendmake", systemImage: "square.and.arrow.down")
                }
            } label: {
                GlassIconButton(systemName: "plus") {}
                    .allowsHitTesting(false) // тап обрабатывает сам Menu
            }
        }
        .padding(.horizontal, 20)
        .padding(.top, 12)
    }

    private var emptyState: some View {
        LiquidGlassCard {
            VStack(spacing: 10) {
                Image(systemName: "photo.stack")
                    .font(.system(size: 36))
                    .foregroundStyle(.white.opacity(0.6))
                Text("Проектов пока нет")
                    .font(.headline)
                    .foregroundStyle(.white)
                Text("Нажми «+» и создай первые обои")
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
            }
            .frame(maxWidth: .infinity)
            .padding(.vertical, 20)
        }
        .padding(.horizontal, 20)
        .padding(.top, 40)
    }

    private func projectRow(_ project: WallpaperProject) -> some View {
        Button {
            openedProject = project
        } label: {
            HStack(spacing: 14) {
                LayerStackView(layers: project.previewLayers, state: .locked,
                    imagesProvider: { ImageStore.load(fileName: $0, in: project) },
                    showClock: false, isPlaying: false)
                    .frame(width: 54, height: 116)
                    .clipShape(RoundedRectangle(cornerRadius: 12))
                    .overlay(RoundedRectangle(cornerRadius: 12).stroke(.white.opacity(0.1)))

                VStack(alignment: .leading, spacing: 4) {
                    Text(project.name)
                        .font(.headline)
                        .foregroundStyle(.white)
                    Text("\(project.layers.count) слоёв · \(formatted(project.updatedAt))")
                        .font(.subheadline)
                        .foregroundStyle(.secondary)
                }
                Spacer()
                Image(systemName: "chevron.right")
                    .foregroundStyle(.white.opacity(0.4))
            }
            .padding(.vertical, 10)
        }
        .buttonStyle(.plain)
        .contextMenu {
            Button(role: .destructive) {
                store.delete(project)
            } label: {
                Label("Удалить", systemImage: "trash")
            }
        }
    }

    private func formatted(_ date: Date) -> String {
        let formatter = DateFormatter()
        formatter.dateStyle = .medium
        formatter.timeStyle = .short
        formatter.locale = Locale(identifier: "ru_RU")
        return formatter.string(from: date)
    }

    private func handleImport(_ result: Result<URL, Error>) {
        switch result {
        case .failure(let error):
            importError = error.localizedDescription
        case .success(let url):
            let accessed = url.startAccessingSecurityScopedResource()
            importing = true
            DispatchQueue.global(qos: .userInitiated).async {
                let imported = TendiesExporter.importProjectFile(from: url)
                if accessed { url.stopAccessingSecurityScopedResource() }
                DispatchQueue.main.async {
                    importing = false
                    guard let imported else {
                        importError = "Проект повреждён, не поддерживается или в нём отсутствуют файлы слоёв."
                        return
                    }
                    store.projects.insert(imported, at: 0)
                    store.save()
                    openedProject = imported
                }
            }
        }
    }
}
