import Foundation
import CloudKit
import Observation

/// Apple 原生 CloudKit 家庭即時同步引擎（零 Firebase、零第三方收費）
/// 隱私與權限架構：
/// 1. 家長建立兩個完全獨立的 CKRecordZone + CKShare：
///    - FamilyShare_Son（只邀請兒子 Apple ID）
///    - FamilyShare_Daughter（只邀請女兒 Apple ID）
/// 2. 子女「自己付（.selfPaid）」的紀錄在同步邊界直接攔截，永遠只存於子女本機，絕不上傳至共享區。
/// 3. 子女「爸爸付（.parentPaid）」的紀錄立即寫入對應共享區，並觸發靜默推播讓爸爸即時看到明細與累計金額。
@Observable
final class CloudKitFamilySyncService {
    static let recordType = "ChildExpense"
    static let containerIdentifier = "iCloud.com.householdledger.app"

    var syncStatusText: String = "尚未連線 iCloud（本機模式運作中）"
    var lastSyncedAt: Date? = nil
    var isSyncing: Bool = false
    var iCloudAvailable: Bool = false

    private var container: CKContainer {
        CKContainer(identifier: Self.containerIdentifier)
    }

    // MARK: - Availability Check

    func checkAccountStatus() async -> Bool {
        do {
            let status = try await container.accountStatus()
            await MainActor.run {
                switch status {
                case .available:
                    self.iCloudAvailable = true
                    self.syncStatusText = "iCloud 同步已就緒"
                case .noAccount:
                    self.iCloudAvailable = false
                    self.syncStatusText = "尚未登入 iCloud（使用本機儲存）"
                case .restricted, .temporarilyUnavailable:
                    self.iCloudAvailable = false
                    self.syncStatusText = "iCloud 暫時無法使用（使用本機儲存）"
                case .couldNotDetermine:
                    self.iCloudAvailable = false
                    self.syncStatusText = "本機模式（在 Xcode 開啟 iCloud Capability 後啟用即時同步）"
                @unknown default:
                    self.iCloudAvailable = false
                    self.syncStatusText = "本機模式"
                }
            }
            return status == .available
        } catch {
            await MainActor.run {
                self.iCloudAvailable = false
                self.syncStatusText = "本機模式（請確認 Xcode 已開啟 iCloud / CloudKit）"
            }
            return false
        }
    }

    // MARK: - Push Record (嚴格阻擋 .selfPaid，保障子女隱私)

    func syncRecord(_ item: ChildExpenseRecord, actingAs role: AppUserRole) async {
        // 硬性隱私守門員：自己付費的項目絕對不上傳到家長共享區；若從「爸爸付」改為「自己付」則自共享區移除
        if item.payer == .selfPaid {
            await deleteRecordFromCloud(id: item.id, ownerRole: item.ownerRole, actingAs: role)
            return
        }

        guard await checkAccountStatus() else { return }
        await MainActor.run { isSyncing = true }
        defer { Task { @MainActor in self.isSyncing = false } }

        do {
            let database = try await targetDatabase(for: item.ownerRole, actingAs: role)
            let zoneID = try await resolveZoneID(for: item.ownerRole, in: database, actingAs: role)
            let recordID = CKRecord.ID(recordName: item.id.uuidString, zoneID: zoneID)

            let ckRecord: CKRecord
            if let existing = try? await database.record(for: recordID) {
                ckRecord = existing
            } else {
                ckRecord = CKRecord(recordType: Self.recordType, recordID: recordID)
            }

            ckRecord["ownerRole"] = item.ownerRole.rawValue as CKRecordValue
            ckRecord["rocYear"] = item.rocYear as CKRecordValue
            ckRecord["month"] = item.month as CKRecordValue
            ckRecord["date"] = item.date as CKRecordValue
            ckRecord["title"] = item.title as CKRecordValue
            ckRecord["amount"] = item.amount as CKRecordValue
            ckRecord["category"] = item.category.rawValue as CKRecordValue
            ckRecord["payer"] = ExpensePayer.parentPaid.rawValue as CKRecordValue
            ckRecord["note"] = item.note as CKRecordValue
            ckRecord["isSettled"] = (item.isSettled ? 1 : 0) as CKRecordValue
            ckRecord["updatedAt"] = item.updatedAt as CKRecordValue

            _ = try await database.save(ckRecord)
            await MainActor.run {
                self.lastSyncedAt = Date()
                self.syncStatusText = "已即時同步至 iCloud"
            }
        } catch {
            await MainActor.run {
                self.syncStatusText = "已存本機（雲端待同步：\(error.localizedDescription)）"
            }
        }
    }

    func deleteRecordFromCloud(id: UUID, ownerRole: AppUserRole, actingAs role: AppUserRole) async {
        guard await checkAccountStatus() else { return }
        do {
            let database = try await targetDatabase(for: ownerRole, actingAs: role)
            let zoneID = try await resolveZoneID(for: ownerRole, in: database, actingAs: role)
            let recordID = CKRecord.ID(recordName: id.uuidString, zoneID: zoneID)
            try await database.deleteRecord(withID: recordID)
        } catch {
            // Record may not exist in cloud (e.g., was always .selfPaid); safe to ignore
        }
    }

    // MARK: - Fetch Shared Parent-Paid Records

    func fetchParentPaidRecords(actingAs role: AppUserRole) async -> [ChildExpenseRecord] {
        guard await checkAccountStatus() else { return [] }
        await MainActor.run { isSyncing = true }
        defer { Task { @MainActor in self.isSyncing = false } }

        var fetched: [ChildExpenseRecord] = []
        let rolesToFetch: [AppUserRole] = role == .parent ? [.son, .daughter] : [role]

        for targetChild in rolesToFetch {
            do {
                let database = try await targetDatabase(for: targetChild, actingAs: role)
                let zoneID = try await resolveZoneID(for: targetChild, in: database, actingAs: role)
                let query = CKQuery(recordType: Self.recordType, predicate: NSPredicate(value: true))
                let (matchResults, _) = try await database.records(matching: query, inZoneWith: zoneID)

                for (_, result) in matchResults {
                    if case .success(let rec) = result,
                       let decoded = decodeRecord(rec) {
                        // Double-guard: never ingest .selfPaid from shared sync
                        if decoded.payer == .parentPaid {
                            fetched.append(decoded)
                        }
                    }
                }
            } catch {
                // Zone may not be created or shared yet; continue cleanly
            }
        }

        await MainActor.run {
            self.lastSyncedAt = Date()
            self.syncStatusText = "已同步最新家庭明細（\(fetched.count) 筆請款紀錄）"
        }
        return fetched
    }

    // MARK: - Parent Creates Isolated CKShare Link per Child

    func createShareForChild(_ childRole: AppUserRole) async throws -> CKShare {
        precondition(childRole.isChild)
        let db = container.privateCloudDatabase
        let zone = CKRecordZone(zoneName: childRole.cloudZoneName)
        _ = try await db.save(zone)

        let share = CKShare(recordZoneID: zone.zoneID)
        share[CKShare.SystemFieldKey.title] = "\(childRole.shortName)零用錢請款帳本" as CKRecordValue
        share.publicPermission = .none
        let saved = try await db.save(share)
        return (saved as? CKShare) ?? share
    }

    /// 註冊 CloudKit 靜默推播訂閱，讓子女記帳後爸爸手機即時更新
    func registerRealtimeSubscription(actingAs role: AppUserRole) async {
        guard await checkAccountStatus() else { return }
        let db = role == .parent ? container.privateCloudDatabase : container.sharedCloudDatabase
        let subID = "family-allowance-realtime-\(role.rawValue)"
        let subscription = CKDatabaseSubscription(subscriptionID: subID)
        let info = CKSubscription.NotificationInfo()
        info.shouldSendContentAvailable = true
        subscription.notificationInfo = info
        _ = try? await db.save(subscription)
    }

    // MARK: - Internal Helpers

    private func targetDatabase(for ownerRole: AppUserRole, actingAs role: AppUserRole) async throws -> CKDatabase {
        if role == .parent {
            let db = container.privateCloudDatabase
            let zone = CKRecordZone(zoneName: ownerRole.cloudZoneName)
            _ = try? await db.save(zone)
            return db
        } else {
            return container.sharedCloudDatabase
        }
    }

    private func resolveZoneID(for ownerRole: AppUserRole, in database: CKDatabase, actingAs role: AppUserRole) async throws -> CKRecordZone.ID {
        if role == .parent {
            return CKRecordZone.ID(zoneName: ownerRole.cloudZoneName, ownerName: CKCurrentUserDefaultName)
        }
        let zones = try await database.allRecordZones()
        if let matched = zones.first(where: { $0.zoneID.zoneName == ownerRole.cloudZoneName }) {
            return matched.zoneID
        }
        if let first = zones.first {
            return first.zoneID
        }
        throw NSError(domain: "CloudKitFamilySync", code: 404, userInfo: [NSLocalizedDescriptionKey: "尚未接受爸爸的 iCloud 共享邀請"])
    }

    private func decodeRecord(_ rec: CKRecord) -> ChildExpenseRecord? {
        guard let uuid = UUID(uuidString: rec.recordID.recordName),
              let ownerRaw = rec["ownerRole"] as? String,
              let owner = AppUserRole(rawValue: ownerRaw),
              let rocYear = rec["rocYear"] as? Int,
              let month = rec["month"] as? Int,
              let date = rec["date"] as? Date,
              let title = rec["title"] as? String,
              let amount = rec["amount"] as? Double else {
            return nil
        }
        let catRaw = rec["category"] as? String ?? ChildExpenseCategory.other.rawValue
        let payerRaw = rec["payer"] as? String ?? ExpensePayer.parentPaid.rawValue
        let note = rec["note"] as? String ?? ""
        let settledInt = rec["isSettled"] as? Int ?? 0
        let updatedAt = rec["updatedAt"] as? Date ?? date

        return ChildExpenseRecord(
            id: uuid,
            ownerRole: owner,
            rocYear: rocYear,
            month: month,
            date: date,
            title: title,
            amount: amount,
            category: ChildExpenseCategory(rawValue: catRaw) ?? .other,
            payer: ExpensePayer(rawValue: payerRaw) ?? .parentPaid,
            note: note,
            isSettled: settledInt == 1,
            updatedAt: updatedAt
        )
    }
}
