// Kopierad från Misoki: Misoki/Utilities/MisokiLog.swift @ 2c4107c7
import os.log

/// Tona's loggers. Never call them from a real-time audio block.
enum TonaLog {
    static let subsystem = "com.enovira.tona"

    static let app   = Logger(subsystem: subsystem, category: "app")
    static let audio = Logger(subsystem: subsystem, category: "audio")
}
