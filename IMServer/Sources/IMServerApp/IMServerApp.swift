import IMServerApplication
import IMServerContracts
import Foundation
import Logging
import IMServer
import IMServerInfrastructure
#if canImport(Darwin)
import Darwin
#else
import Glibc
#endif

@main
enum IMServerApp {
    static func main() async {
        do { try ServiceLogging.bootstrap() }
        catch {
            FileHandle.standardError.write(Data("Invalid IM_LOG_LEVEL; expected a swift-log level.\n".utf8))
            exit(EXIT_FAILURE)
        }
        let logger = Logger(label: "im.gateway")
        do {
            try await withLogger(logger) { scopedLogger in
                try await GatewayRuntime.run(logger: scopedLogger)
            }
        } catch {
            logger.error("IM gateway startup or shutdown failed", metadata:
                SafeLogMetadata.failure(error, stage: "gateway_lifecycle"))
            exit(EXIT_FAILURE)
        }
    }
}
