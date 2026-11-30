import Foundation
import ImageIO
import UniformTypeIdentifiers

enum ImageFileExport {
    static func contentType(of data: Data) async -> UTType? {
        await Task.detached(priority: .userInitiated) {
            guard let source = CGImageSourceCreateWithData(data as CFData, nil),
                  let identifier = CGImageSourceGetType(source),
                  let type = UTType(identifier as String), type.conforms(to: .image),
                  type.preferredFilenameExtension != nil else { return nil }
            return type
        }.value
    }

    static func write(_ data: Data, to url: URL) async throws {
        try await Task.detached(priority: .userInitiated) {
            try data.write(to: url, options: .atomic)
        }.value
    }
}
