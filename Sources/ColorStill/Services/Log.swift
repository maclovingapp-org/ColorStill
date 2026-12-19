import OSLog

/// Structured logging. Color values and clipboard contents are never logged.
enum Log {
    static let app = Logger(subsystem: "com.macloving.colorstill", category: "app")
    static let persistence = Logger(subsystem: "com.macloving.colorstill", category: "persistence")
    static let sampling = Logger(subsystem: "com.macloving.colorstill", category: "sampling")
}
