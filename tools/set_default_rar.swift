// Делает приложение программой по умолчанию для файлов .rar.
// Использование: swift tools/set_default_rar.swift "/путь/к/Распаковщик RAR.app"
import AppKit
import UniformTypeIdentifiers

guard CommandLine.arguments.count == 2 else {
    fputs("usage: swift set_default_rar.swift /path/to/App.app\n", stderr)
    exit(1)
}
let app = URL(fileURLWithPath: CommandLine.arguments[1])
guard let rar = UTType("com.rarlab.rar-archive") else {
    fputs("Тип com.rarlab.rar-archive не найден — сначала запустите приложение один раз.\n", stderr)
    exit(1)
}

var failed = false
let done = DispatchSemaphore(value: 0)
NSWorkspace.shared.setDefaultApplication(at: app, toOpen: rar) { error in
    if let error {
        fputs("Не получилось: \(error.localizedDescription)\n", stderr)
        failed = true
    }
    done.signal()
}
while done.wait(timeout: .now()) == .timedOut {
    RunLoop.main.run(until: Date().addingTimeInterval(0.1))
}
if failed { exit(1) }
print("Файлы .rar теперь открываются в «\(app.deletingPathExtension().lastPathComponent)».")
