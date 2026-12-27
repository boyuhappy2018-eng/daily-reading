import Foundation
import Observation
import CoreImage
import CoreImage.CIFilterBuiltins
import DailyReadingCore

#if os(macOS)
import AppKit
import Network
import Darwin
#elseif canImport(UIKit)
import UIKit
#endif

public enum QRCodeImageHelper {
    #if os(macOS)
    public static func makeImage(from string: String, scale: CGFloat = 8) -> NSImage? {
        guard let data = string.data(using: .utf8) else { return nil }
        let filter = CIFilter.qrCodeGenerator()
        filter.message = data
        filter.correctionLevel = "M"
        guard let output = filter.outputImage else { return nil }
        let transformed = output.transformed(by: CGAffineTransform(scaleX: scale, y: scale))
        let rep = NSCIImageRep(ciImage: transformed)
        let nsImage = NSImage(size: rep.size)
        nsImage.addRepresentation(rep)
        return nsImage
    }
    #elseif canImport(UIKit)
    public static func makeImage(from string: String, scale: CGFloat = 8) -> UIImage? {
        guard let data = string.data(using: .utf8) else { return nil }
        let filter = CIFilter.qrCodeGenerator()
        filter.message = data
        filter.correctionLevel = "M"
        guard let output = filter.outputImage else { return nil }
        let transformed = output.transformed(by: CGAffineTransform(scaleX: scale, y: scale))
        let context = CIContext()
        guard let cgImage = context.createCGImage(transformed, from: transformed.extent) else { return nil }
        return UIImage(cgImage: cgImage)
    }
    #endif
}

@MainActor
@Observable
public final class LanSyncServer {
    public static let shared = LanSyncServer()

    public var isRunning: Bool = false
    public var activePort: UInt16 = 8765
    public var localIPAddress: String = "127.0.0.1"
    public var lastLanSyncMessage: String? = nil

    public var baseURLString: String {
        "http://\(localIPAddress):\(activePort)"
    }

    private var sessionToken = ""
    private weak var attachedStore: CurriculumStore?

    #if os(macOS)
    private var listener: NWListener?
    private let queue = DispatchQueue(label: "com.dailyreading.lansync", qos: .utility)
    #endif

    private init() {}

    public func start(store: CurriculumStore, persistentToken: String? = nil) {
        self.attachedStore = store
        #if os(macOS)
        self.localIPAddress = Self.detectLocalWiFiIPv4() ?? "127.0.0.1"
        if let persistentToken, !persistentToken.isEmpty {
            sessionToken = persistentToken
        } else if sessionToken.isEmpty {
            sessionToken = UUID().uuidString
        }
        if isRunning { return }
        startListener(startingPort: 8765)
        #endif
    }

    public func stop() {
        #if os(macOS)
        sessionToken = ""
        listener?.cancel()
        listener = nil
        isRunning = false
        #endif
    }

    public func refreshLocalIP() {
        #if os(macOS)
        self.localIPAddress = Self.detectLocalWiFiIPv4() ?? "127.0.0.1"
        #endif
    }

    /// Generates a pairing URL whose `#pair=...` hash fragment carries Cloud Gist + LAN config
    /// locally to the iPhone/iPad PWA (hash fragments are never sent over the network to static hosts).
    public func buildPairingURL(
        preferPublicPWA: Bool,
        publicPWABaseURL: String = "https://boyuhappy2018-eng.github.io/daily-reading/",
        cloudService: CloudGistSyncService
    ) -> String {
        #if os(macOS)
        let deviceName = Host.current().localizedName ?? "Mac"
        #else
        let deviceName = "DailyReading"
        #endif

        let gistClean = cloudService.gistId.trimmingCharacters(in: .whitespacesAndNewlines)
        var payload = DailyReadingPairingPayload(
            gistId: preferPublicPWA && !gistClean.isEmpty ? gistClean : nil,
            lanURL: !preferPublicPWA && isRunning ? baseURLString : nil,
            deviceName: deviceName
        )
        if !preferPublicPWA && isRunning { payload.lanToken = sessionToken }

        let base = preferPublicPWA
            ? publicPWABaseURL
            : "\(baseURLString)/"

        if let fragment = DailyReadingSyncCoder.encodePairingFragment(payload),
           (!gistClean.isEmpty || isRunning) {
            return "\(base)#pair=\(fragment)"
        }
        return base
    }

    #if os(macOS)
    private func startListener(startingPort: UInt16) {
        guard startingPort <= 8780 else {
            self.lastLanSyncMessage = "Could not bind a local Wi-Fi port (8765–8780)."
            return
        }
        guard let nwPort = NWEndpoint.Port(rawValue: startingPort) else { return }

        do {
            let params = NWParameters.tcp
            params.allowLocalEndpointReuse = true
            let newListener = try NWListener(using: params, on: nwPort)
            newListener.stateUpdateHandler = { [weak self] state in
                Task { @MainActor [weak self] in
                    guard let self, self.listener === newListener, !self.sessionToken.isEmpty else { return }
                    switch state {
                    case .ready:
                        self.activePort = startingPort
                        self.isRunning = true
                        self.localIPAddress = Self.detectLocalWiFiIPv4() ?? "127.0.0.1"
                    case .failed:
                        newListener.cancel()
                        self.isRunning = false
                        self.startListener(startingPort: startingPort + 1)
                    default:
                        break
                    }
                }
            }
            newListener.newConnectionHandler = { [weak self] connection in
                self?.handleConnection(connection)
            }
            self.listener = newListener
            newListener.start(queue: queue)
        } catch {
            startListener(startingPort: startingPort + 1)
        }
    }

    private nonisolated func handleConnection(_ connection: NWConnection) {
        connection.start(queue: queue)
        receiveHTTPRequest(on: connection, accumulated: Data())
    }

    private nonisolated func receiveHTTPRequest(on connection: NWConnection, accumulated: Data) {
        connection.receive(minimumIncompleteLength: 1, maximumLength: 262_144) { [weak self] chunk, _, isComplete, error in
            guard let self else {
                connection.cancel()
                return
            }
            var buffer = accumulated
            if let chunk {
                buffer.append(chunk)
            }

            if let separatorRange = buffer.range(of: Data("\r\n\r\n".utf8)) {
                let headerData = buffer[..<separatorRange.lowerBound]
                let bodyStart = separatorRange.upperBound
                let headerText = String(decoding: headerData, as: UTF8.self)
                let contentLength = Self.extractContentLength(from: headerText)
                guard (0...12_000_000).contains(contentLength) else { connection.cancel(); return }
                let currentBodyLength = buffer.count - bodyStart

                if currentBodyLength >= contentLength || isComplete || error != nil {
                    let bodyData = Data(buffer[bodyStart..<min(buffer.count, bodyStart + max(contentLength, 0))])
                    Task {
                        let responseData = await self.routeHTTPRequest(headerText: headerText, bodyData: bodyData)
                        connection.send(content: responseData, completion: .contentProcessed { _ in
                            connection.cancel()
                        })
                    }
                    return
                }
            }

            if isComplete || error != nil || buffer.count > 12_000_000 {
                connection.cancel()
            } else {
                self.receiveHTTPRequest(on: connection, accumulated: buffer)
            }
        }
    }

    private nonisolated static func extractContentLength(from headerText: String) -> Int {
        for line in headerText.components(separatedBy: "\r\n") {
            let lower = line.lowercased()
            if lower.hasPrefix("content-length:") {
                let value = line.dropFirst("content-length:".count).trimmingCharacters(in: .whitespaces)
                return Int(value) ?? 0
            }
        }
        return 0
    }

    private func routeHTTPRequest(headerText: String, bodyData: Data) async -> Data {
        let firstLine = headerText.components(separatedBy: "\r\n").first ?? ""
        let parts = firstLine.split(separator: " ")
        guard parts.count >= 2 else {
            return makeHTTPResponse(status: "400 Bad Request", contentType: "text/plain", body: Data("Bad Request".utf8))
        }
        let method = String(parts[0]).uppercased()
        let rawPath = String(parts[1])
        let path = rawPath.split(separator: "?").first.map(String.init) ?? "/"

        if method == "OPTIONS" {
            return makeHTTPResponse(status: "204 No Content", contentType: "text/plain", body: Data())
        }

        if method == "GET" && path == "/api/ping" {
            let device = Host.current().localizedName ?? "Mac"
            let json = "{\"ok\":true,\"app\":\"DailyReading\",\"device\":\"\(device)\"}"
            return makeHTTPResponse(status: "200 OK", contentType: "application/json; charset=utf-8", body: Data(json.utf8))
        }

        if method == "POST" && path == "/api/sync" {
            guard isRunning, !sessionToken.isEmpty,
                  headerText.components(separatedBy: "\r\n").contains(where: {
                      $0.lowercased().hasPrefix("authorization:") &&
                      $0.dropFirst("authorization:".count).trimmingCharacters(in: .whitespaces) == "Bearer \(sessionToken)"
                  }) else {
                return makeHTTPResponse(status: "401 Unauthorized", contentType: "text/plain", body: Data())
            }
            guard let store = attachedStore else {
                return makeHTTPResponse(status: "503 Service Unavailable", contentType: "application/json", body: Data("{\"error\":\"Store not ready\"}".utf8))
            }
            do {
                let incoming = try DailyReadingSyncCoder.makeDecoder().decode(DailyReadingSyncEnvelope.self, from: bodyData)
                let local = store.buildSyncEnvelope()
                try DailyReadingSyncCoder.validate(incoming, against: local)
                let merged = DailyReadingSyncMerger.merge(
                    local: local,
                    remote: incoming,
                    deviceLabel: local.deviceLabel
                )
                guard store.applyMergedSyncEnvelope(merged) else { throw CocoaError(.fileWriteUnknown) }
                let formatter = DateFormatter()
                formatter.dateFormat = "HH:mm:ss"
                self.lastLanSyncMessage = "Wi-Fi synced with \(incoming.deviceLabel) at \(formatter.string(from: Date()))"
                CloudGistSyncService.shared.scheduleDebouncedSync()
                MagicCloudSyncService.shared.scheduleDebouncedSync()

                let mergedData = try DailyReadingSyncCoder.makeEncoder().encode(merged)
                return makeHTTPResponse(status: "200 OK", contentType: "application/json; charset=utf-8", body: mergedData)
            } catch {
                let errJSON = "{\"error\":\"Invalid sync payload\"}"
                return makeHTTPResponse(status: "400 Bad Request", contentType: "application/json", body: Data(errJSON.utf8))
            }
        }

        if method == "GET" {
            return serveStaticPWAFile(path: path)
        }

        return makeHTTPResponse(status: "404 Not Found", contentType: "text/plain", body: Data("Not Found".utf8))
    }

    private func serveStaticPWAFile(path: String) -> Data {
        let filename: String
        switch path {
        case "/", "/index.html":
            filename = "index.html"
        case "/manifest.json":
            filename = "manifest.json"
        case "/sw.js":
            filename = "sw.js"
        case "/icon-192.png":
            filename = "icon-192.png"
        case "/icon-512.png":
            filename = "icon-512.png"
        case "/apple-touch-icon.png":
            filename = "apple-touch-icon.png"
        default:
            return makeHTTPResponse(status: "404 Not Found", contentType: "text/plain", body: Data("Not Found".utf8))
        }

        if let fileURL = resolvePWAResourceURL(filename: filename),
           let data = try? Data(contentsOf: fileURL) {
            return makeHTTPResponse(status: "200 OK", contentType: mimeType(for: filename), body: data)
        }

        let fallbackHTML = """
        <!doctype html><html><head><meta charset="utf-8"><meta name="viewport" content="width=device-width,initial-scale=1"><title>Daily Reading Sync Ready</title></head>
        <body style="font-family:-apple-system,sans-serif;padding:32px;max-width:520px;margin:auto;line-height:1.6;">
        <h2>Daily Reading Mac Sync Server is Online</h2>
        <p>Your Mac is ready for local Wi-Fi sync at <code>\(baseURLString)</code>.</p>
        </body></html>
        """
        return makeHTTPResponse(status: "200 OK", contentType: "text/html; charset=utf-8", body: Data(fallbackHTML.utf8))
    }

    private func resolvePWAResourceURL(filename: String) -> URL? {
        if let resURL = Bundle.main.resourceURL {
            let bundled = resURL.appendingPathComponent("PWA").appendingPathComponent(filename)
            if FileManager.default.fileExists(atPath: bundled.path) {
                return bundled
            }
        }
        return nil
    }

    private func mimeType(for filename: String) -> String {
        if filename.hasSuffix(".html") { return "text/html; charset=utf-8" }
        if filename.hasSuffix(".json") { return "application/json; charset=utf-8" }
        if filename.hasSuffix(".js") { return "application/javascript; charset=utf-8" }
        if filename.hasSuffix(".png") { return "image/png" }
        return "application/octet-stream"
    }

    private func makeHTTPResponse(status: String, contentType: String, body: Data) -> Data {
        let headers = [
            "HTTP/1.1 \(status)",
            "Content-Type: \(contentType)",
            "Content-Length: \(body.count)",
            "Access-Control-Allow-Origin: https://boyuhappy2018-eng.github.io",
            "Access-Control-Allow-Methods: GET, POST, OPTIONS",
            "Access-Control-Allow-Headers: Content-Type, Authorization",
            "Cache-Control: no-store",
            "Connection: close",
            "",
            ""
        ].joined(separator: "\r\n")
        var data = Data(headers.utf8)
        data.append(body)
        return data
    }

    public static func detectLocalWiFiIPv4() -> String? {
        var ifaddr: UnsafeMutablePointer<ifaddrs>?
        guard getifaddrs(&ifaddr) == 0, let firstAddr = ifaddr else { return nil }
        defer { freeifaddrs(ifaddr) }

        var fallbackIP: String?
        var ptr: UnsafeMutablePointer<ifaddrs>? = firstAddr
        while let current = ptr {
            defer { ptr = current.pointee.ifa_next }
            let flags = Int32(current.pointee.ifa_flags)
            guard (flags & IFF_UP) != 0, (flags & IFF_LOOPBACK) == 0 else { continue }
            guard let addr = current.pointee.ifa_addr, addr.pointee.sa_family == UInt8(AF_INET) else { continue }

            var hostBuffer = [CChar](repeating: 0, count: Int(NI_MAXHOST))
            let result = getnameinfo(
                addr,
                socklen_t(addr.pointee.sa_len),
                &hostBuffer,
                socklen_t(hostBuffer.count),
                nil,
                0,
                NI_NUMERICHOST
            )
            guard result == 0 else { continue }
            let ip = String(cString: hostBuffer)
            guard !ip.hasPrefix("169.254.") else { continue }
            let name = String(cString: current.pointee.ifa_name)
            if name == "en0" {
                return ip
            }
            if fallbackIP == nil {
                fallbackIP = ip
            }
        }
        return fallbackIP
    }
    #endif
}
