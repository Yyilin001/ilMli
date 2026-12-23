import FluentKit
import Foundation
import IMServerApplication
import IMServerContracts
import Logging

/// 到期扫描不依赖浏览器在线。多个管理服务共用封禁记录预分配的操作号。
package struct AdminExpiryWorker: Sendable {
    private let database: any Database
    private let store: any AdminStore
    private let service: AdminService

    package init(database: any Database, store: any AdminStore, service: AdminService) {
        self.database = database
        self.store = store
        self.service = service
    }

    package func run(logger: Logger) async {
        while !Task.isCancelled {
            do {
                let processed = try await sweep()
                try await Task.sleep(for: .seconds(processed >= 25 ? 1 : 15))
            } catch {
                guard !Task.isCancelled else { return }
                logger.error("到期解封未全部完成，稍后重试")
                try? await Task.sleep(for: .seconds(15))
            }
        }
    }

    package func sweep() async throws -> Int {
        // 若上次已执行解封但进程在写审计结果前退出，原封禁已不在到期表，须主动补齐。
        let pending = try await store.audits(before: nil, target: nil,
            filter: .init(principal: "admin:system.expiry", action: "account_restore", outcome: "pending"), limit: 25)
        var due = try await PostgresAccountDisableService.expiredDisables(database: database, limit: 25)
        for item in pending {
            if let user = item.targetUserID, let original = item.disableOperationID,
               !due.contains(where: { $0.operationID == item.operationID }) {
                due.append((user, original, item.operationID))
            }
        }
        var failed = false
        for item in due {
            try Task.checkCancellation()
            do {
                try await service.restoreExpired(id: item.operationID, userID: item.userID, disableOperationID: item.disableOperationID)
            } catch {
                failed = true
            }
        }
        if failed { throw AdminError.unavailable }
        return due.count
    }
}
