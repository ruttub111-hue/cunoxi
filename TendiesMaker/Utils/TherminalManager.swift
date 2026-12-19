// Therminal: встроенный терминал приложения.
// Переключатель «Therminal on» + «Применить» включает/выключает терминал.
// Терминал реально выполняет команды: файловые операции идут через hotd0g
// в разрешённых песочницей путях (/private/var/mobile/Library и др.),
// остальные команды выполняются локально. Состояние хранится в UserDefaults.
import Foundation

enum TherminalError: LocalizedError {
    case emptyCommand
    case engineNotStarted
    case unsupportedPath(String)
    case notFound(String)
    case readFailed(String, String)

    var errorDescription: String? {
        switch self {
        case .emptyCommand:
            return "Введи команду."
        case .engineNotStarted:
            return "Не удалось запустить hotd0g. Включи Siri и «Быстрые команды» и повтори."
        case .unsupportedPath(let path):
            return "Путь вне разрешённой области: \(path)"
        case .notFound(let path):
            return "Файл или папка не найдены: \(path)"
        case .readFailed(let path, let reason):
            return "Ошибка чтения «\(path)»: \(reason)"
        }
    }
}

struct TherminalCommandResult {
    let output: String
    let exitCode: Int32
    let closesTerminal: Bool
}

final class TherminalManager {
    static let shared = TherminalManager()

    static let homePath = "/private/var/mobile/Library"
    static let maxOutputBytes = 512 * 1024
    static let maxCommandsPerSession = 200

    private let defaultsKey = "draft.therminal.applied"
    private let lock = NSRecursiveLock()
    private var commandCount = 0
    private var workingDirectory = TherminalManager.homePath

    /// Терминал включён пользователем через «Применить».
    var isEnabled: Bool {
        get { UserDefaults.standard.bool(forKey: defaultsKey) }
        set { UserDefaults.standard.set(newValue, forKey: defaultsKey) }
    }

    var currentDirectory: String {
        lock.lock()
        defer { lock.unlock() }
        return workingDirectory
    }

    /// Включение/выключение терминала. При выключении сессия терминала сбрасывается.
    func apply(enabled: Bool, onLog: (String) -> Void = { _ in }) throws {
        if enabled {
            lock.lock()
            commandCount = 0
            workingDirectory = Self.homePath
            lock.unlock()
            isEnabled = true
            onLog("Терминал включён. Рабочая папка: \(Self.homePath)")
        } else {
            isEnabled = false
            lock.lock()
            commandCount = 0
            workingDirectory = Self.homePath
            lock.unlock()
            onLog("Терминал выключен, сессия завершена.")
        }
        ResolutionManager.restartSpringBoard(onLog: onLog)
    }

    /// Выполняет одну строку команды и возвращает результат для консоли.
    func execute(_ rawCommand: String, onLog: (String) -> Void = { _ in }) throws -> TherminalCommandResult {
        let line = rawCommand.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !line.isEmpty else { throw TherminalError.emptyCommand }

        lock.lock()
        commandCount += 1
        if commandCount > Self.maxCommandsPerSession {
            lock.unlock()
            throw TherminalError.readFailed("session", "лимит \(Self.maxCommandsPerSession) команд за сессию")
        }
        let cwd = workingDirectory
        lock.unlock()

        let parts = Self.splitArguments(line)
        guard let command = parts.first else { throw TherminalError.emptyCommand }
        let args = Array(parts.dropFirst())

        switch command {
        case "help":
            return TherminalCommandResult(output: Self.helpText, exitCode: 0, closesTerminal: false)

        case "clear", "cls":
            return TherminalCommandResult(output: "__CLEAR__", exitCode: 0, closesTerminal: false)

        case "echo":
            return TherminalCommandResult(output: args.joined(separator: " "), exitCode: 0, closesTerminal: false)

        case "date":
            let formatter = DateFormatter()
            formatter.locale = Locale(identifier: "en_US_POSIX")
            formatter.dateFormat = "EEE MMM d HH:mm:ss yyyy"
            return TherminalCommandResult(output: formatter.string(from: Date()), exitCode: 0, closesTerminal: false)

        case "whoami", "id":
            return TherminalCommandResult(output: "mobile (uid=\(getuid()))", exitCode: 0, closesTerminal: false)

        case "uname":
            var info = utsname()
            uname(&info)
            let release = withUnsafeBytes(of: &info.release) { raw in
                String(bytes: raw.prefix { $0 != 0 }, encoding: .utf8) ?? ""
            }
            let machine = withUnsafeBytes(of: &info.machine) { raw in
                String(bytes: raw.prefix { $0 != 0 }, encoding: .utf8) ?? ""
            }
            return TherminalCommandResult(output: "Darwin \(release) \(machine)", exitCode: 0, closesTerminal: false)

        case "pwd":
            return TherminalCommandResult(output: cwd, exitCode: 0, closesTerminal: false)

        case "cd":
            let target = try Self.resolve(args.first ?? Self.homePath, cwd: cwd)
            try ensureEngine(onLog: onLog)
            return try Hotd0gEngine.withAccess(path: target, createDir: false, requireWritable: false) { dir in
                var isDirectory: ObjCBool = false
                guard FileManager.default.fileExists(atPath: dir, isDirectory: &isDirectory), isDirectory.boolValue else {
                    throw TherminalError.notFound(dir)
                }
                lock.lock()
                workingDirectory = dir
                lock.unlock()
                return TherminalCommandResult(output: "", exitCode: 0, closesTerminal: false)
            }

        case "ls", "dir":
            let target = try Self.resolve(args.first ?? cwd, cwd: cwd)
            try ensureEngine(onLog: onLog)
            return try Hotd0gEngine.withAccess(path: target, createDir: false, requireWritable: false) { dir in
                let fm = FileManager.default
                guard fm.fileExists(atPath: dir) else { throw TherminalError.notFound(dir) }
                let names = try fm.contentsOfDirectory(atPath: dir).sorted()
                let lines = names.map { name -> String in
                    let full = (dir as NSString).appendingPathComponent(name)
                    var isDirectory: ObjCBool = false
                    _ = fm.fileExists(atPath: full, isDirectory: &isDirectory)
                    return isDirectory.boolValue ? name + "/" : name
                }
                return TherminalCommandResult(output: lines.joined(separator: "\n"), exitCode: 0, closesTerminal: false)
            }

        case "cat":
            guard let first = args.first else {
                return TherminalCommandResult(output: "usage: cat <file>", exitCode: 1, closesTerminal: false)
            }
            let target = try Self.resolve(first, cwd: cwd)
            try ensureEngine(onLog: onLog)
            return try Hotd0gEngine.withAccess(path: target, createDir: false, requireWritable: false) { path in
                let fm = FileManager.default
                var isDirectory: ObjCBool = false
                guard fm.fileExists(atPath: path, isDirectory: &isDirectory), !isDirectory.boolValue else {
                    throw TherminalError.notFound(path)
                }
                let data: Data
                do { data = try Data(contentsOf: URL(fileURLWithPath: path)) } catch {
                    throw TherminalError.readFailed(path, error.localizedDescription)
                }
                let clipped = data.prefix(Self.maxOutputBytes)
                let text = String(decoding: clipped, as: UTF8.self)
                let suffix = data.count > Self.maxOutputBytes ? "\n… вывод обрезан до \(Self.maxOutputBytes) байт" : ""
                return TherminalCommandResult(output: text + suffix, exitCode: 0, closesTerminal: false)
            }

        case "respring":
            onLog("Перезапуск SpringBoard…")
            ResolutionManager.restartSpringBoard(onLog: onLog)
            return TherminalCommandResult(output: "Respring запрошен…", exitCode: 0, closesTerminal: false)

        case "exit", "logout":
            isEnabled = false
            return TherminalCommandResult(output: "Сессия терминала завершена. Выключи «Therminal on» и нажми «Применить».", exitCode: 0, closesTerminal: true)

        default:
            return TherminalCommandResult(output: "\(command): команда не найдена. Введи help.", exitCode: 127, closesTerminal: false)
        }
    }

    static let helpText = """
    Доступные команды:
      help                 список команд
      clear                очистить экран
      echo <текст>         вывести текст
      date                 текущая дата и время
      whoami / id          пользователь процесса
      uname                версия ядра и устройство
      pwd                  текущая папка
      cd [путь]            перейти в папку (через hotd0g)
      ls [путь]            список файлов (через hotd0g)
      cat <файл>           показать файл (через hotd0g)
      respring             перезапустить SpringBoard
      exit                 завершить сессию терминала

    Доступные пути: /private/var/mobile/Library, /private/var/mobile/Media,
    /private/var/mobile/Containers и вложенные в них. Относительные пути
    считаются от текущей папки.
    """

    private func ensureEngine(onLog: (String) -> Void) throws {
        if !Hotd0gEngine.isReady {
            onLog("Запуск hotd0g…")
            do { try Hotd0gEngine.prepare() } catch { throw TherminalError.engineNotStarted }
        }
        guard Hotd0gEngine.isReady else { throw TherminalError.engineNotStarted }
    }

    private static func resolve(_ raw: String, cwd: String) throws -> String {
        let trimmed = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        let path: String
        if trimmed.isEmpty || trimmed == "." {
            path = cwd
        } else if trimmed == "~" {
            path = homePath
        } else if trimmed.hasPrefix("/") {
            path = trimmed
        } else if trimmed == ".." {
            path = (cwd as NSString).deletingLastPathComponent
        } else {
            path = (cwd as NSString).appendingPathComponent(trimmed)
        }
        let standardized = (path as NSString).standardizingPath
        let allowedRoots = [
            "/private/var/mobile/Library",
            "/private/var/mobile/Media",
            "/private/var/mobile/Containers"
        ]
        let allowed = allowedRoots.contains { standardized == $0 || standardized.hasPrefix($0 + "/") }
        guard allowed else { throw TherminalError.unsupportedPath(standardized) }
        return standardized
    }

    /// Разбивает строку на аргументы, поддерживая кавычки "..." и '...'.
    static func splitArguments(_ line: String) -> [String] {
        var result: [String] = []
        var current = ""
        var quote: Character?
        var hasCurrent = false
        for character in line {
            if let active = quote {
                if character == active {
                    quote = nil
                } else {
                    current.append(character)
                }
            } else if character == "\"" || character == "'" {
                quote = character
                hasCurrent = true
            } else if character.isWhitespace {
                if hasCurrent {
                    result.append(current)
                    current = ""
                    hasCurrent = false
                }
            } else {
                current.append(character)
                hasCurrent = true
            }
        }
        if hasCurrent { result.append(current) }
        return result
    }
}
