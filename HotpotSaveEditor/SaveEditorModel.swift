import Foundation
import SwiftUI
import UniformTypeIdentifiers

struct EditField: Identifiable, Hashable {
    let key: String; let title: String; let detail: String
    var id: String { key }
}
struct GourmetJourneyField: Identifiable, Hashable {
    let key: String
    let title: String
    let detail: String
    var id: String { key }
}
struct EditableRow: Identifiable, Hashable {
    let id = UUID()
    var identifier: String
    var subtitle: String
    var values: [String]
    let storageKey: String?

    init(identifier: String, subtitle: String, values: [String], storageKey: String? = nil) {
        self.identifier = identifier
        self.subtitle = subtitle
        self.values = values
        self.storageKey = storageKey
    }
}

struct ItemCatalogEntry: Identifiable, Hashable {
    let id = UUID()
    let isBuiltIn: Bool
    let allowsBuiltInNameEdit: Bool
    var itemID: String
    var type: String
    var name: String
    var description: String
    var isUseful: Bool

    init(itemID: String, type: String, name: String, description: String = "", isUseful: Bool = false, isBuiltIn: Bool) {
        self.itemID = itemID
        self.type = type
        self.name = name
        self.description = description
        self.isUseful = isUseful
        self.isBuiltIn = isBuiltIn
        allowsBuiltInNameEdit = isBuiltIn && name.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
    }

    var allowsTypeEdit: Bool { name.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty }
}

struct BuiltInItemMetadata: Codable, Hashable {
    let type: Int?
    let description: String?
    let isUseful: Bool?
}
enum ManualArea: String, CaseIterable, Identifiable {
    case facilities = "Cơ sở vật chất", foods = "Món ăn", customers = "Khách hàng", inventory = "Túi & vật phẩm"
    var id: String { rawValue }
}
enum TaskArea: String, CaseIterable, Identifiable {
    case normal = "Nhiệm vụ thường", daily = "Nhiệm vụ ngày", activity = "Hoạt động ngày", chapter = "Nhiệm vụ chương"
    var id: String { rawValue }
    var key: String { switch self { case .normal: "normalTaskDatas"; case .daily: "dailyTaskDatas"; case .activity: "dailyActTaskDatas"; case .chapter: "chapterTasks" } }
}

@MainActor
final class SaveEditorModel: ObservableObject {
    @Published private(set) var importedFileName = "Chưa có file"
    @Published private(set) var status = "Chọn file com.lxqd.hotpotiver.plist từ Files để bắt đầu."
    @Published private(set) var isLoaded = false
    @Published var errorMessage: String?
    @Published var infoMessage: String?
    @Published private(set) var hasWorkspace = false
    @Published var showAdFreeTool = false
    @Published var appearance = "Hệ thống" { didSet { UserDefaults.standard.set(appearance, forKey: "studioAppearance") } }
    @Published private(set) var itemCatalog: [String: String] = [:]
    @Published private(set) var itemTypes: [String: String] = [:]
    private var bundledItemMetadata: [String: BuiltInItemMetadata] = [:]
    private var sourcePlist: [String: Any] = [:]
    private var player: JSONValue = .object([:])
    private var backup: JSONValue = .object([:])
    private var originalPlayer: JSONValue = .object([:])

    init() { appearance = UserDefaults.standard.string(forKey: "studioAppearance") ?? "Hệ thống"; loadItemCatalog() }

    let quickFields: [EditField] = [
        .init(key: "gold", title: "Tiền vàng", detail: "Vàng"), .init(key: "diamond", title: "Kim cương", detail: "Kim cương"), .init(key: "actionPoint", title: "Thể lực", detail: "Điểm hành động"), .init(key: "integral", title: "Điểm sự kiện", detail: "Điểm tích lũy sự kiện"), .init(key: "staffTrainPoint", title: "Sổ đào tạo", detail: "Điểm đào tạo nhân viên"), .init(key: "foodLimitCutPoint", title: "Bánh quy", detail: "Điểm giới hạn món ăn"), .init(key: "playerLevel", title: "Cấp độ cửa hàng", detail: "Cấp độ"), .init(key: "playerExp", title: "Điểm kinh nghiệm", detail: "Kinh nghiệm người chơi"), .init(key: "starLevel", title: "Cấp sao", detail: "Cấp sao"), .init(key: "facilityScore", title: "Tổng điểm cơ sở", detail: "Điểm cơ sở vật chất"), .init(key: "serverScore", title: "Tổng điểm phục vụ", detail: "Điểm phục vụ"), .init(key: "foodScore", title: "Tổng điểm thức ăn", detail: "Điểm món ăn"), .init(key: "vipPoint", title: "Điểm VIP", detail: "Điểm đặc quyền"), .init(key: "capsuleToysCoin", title: "Xu gắp thú", detail: "Tiền tệ gắp thú"), .init(key: "shopSkinCoin", title: "Xu thời trang", detail: "Tiền tệ thời trang"), .init(key: "crawFishCoin", title: "Xu tôm hùm", detail: "Tiền tệ câu tôm hùm"), .init(key: "fireflyCoin", title: "Xu đom đóm", detail: "Tiền tệ đom đóm")]
    let minigameFields: [EditField] = [
        .init(key: "crawFishCoin", title: "Xu tôm hùm (Câu cá)", detail: "Tiền tệ câu cá tôm hùm"), .init(key: "baitNum", title: "Mồi câu tôm hùm", detail: "Số mồi câu hiện có"), .init(key: "fireflyCoin", title: "Xu đom đóm", detail: "Tiền tệ sự kiện đom đóm"), .init(key: "worldCup22Score", title: "Điểm World Cup", detail: "Điểm sự kiện World Cup"), .init(key: "stackTower22Score", title: "Điểm xếp tháp", detail: "Điểm trò chơi xếp tháp"), .init(key: "scoreXmas23", title: "Điểm Giáng Sinh", detail: "Điểm sự kiện Giáng Sinh"), .init(key: "thanksGivingIntegral", title: "Điểm Lễ Tạ Ơn", detail: "Điểm sự kiện Lễ Tạ Ơn"), .init(key: "dragonScore", title: "Điểm sự kiện Rồng", detail: "Điểm sự kiện Rồng"), .init(key: "dragonEggPoint", title: "Điểm trứng Rồng", detail: "Điểm đổi trứng Rồng"), .init(key: "arcadeIntegral", title: "Xu Arcade (Máy xèng)", detail: "Tiền tệ máy xèng"), .init(key: "capsuleToysCoin", title: "Xu gắp thú", detail: "Tiền tệ gắp thú")]
    let shopFields: [EditField] = [.init(key: "vipPoint", title: "Điểm VIP", detail: "vipPoint"), .init(key: "shopSkinCoin", title: "Xu thời trang", detail: "shopSkinCoin"), .init(key: "shopFoodCoin", title: "Xu thức ăn", detail: "shopFoodCoin"), .init(key: "shopFruitSlotsScore", title: "Điểm máy xèng trái cây", detail: "shopFruitSlotsScore")]
    let gourmetResourceFields: [GourmetJourneyField] = [
        .init(key: "咖喱粉", title: "Bột cà ri", detail: "Tài nguyên Hành trình sành ăn"),
        .init(key: "红杉木", title: "Gỗ đỏ", detail: "Tài nguyên Hành trình sành ăn"),
        .init(key: "竹节", title: "Đốt tre", detail: "Tài nguyên Hành trình sành ăn"),
        .init(key: "原木", title: "Gỗ nguyên", detail: "Tài nguyên Hành trình sành ăn"),
        .init(key: "蓝图", title: "Bản vẽ", detail: "Tài nguyên Hành trình sành ăn"),
        .init(key: "岩盐", title: "Muối đá", detail: "Tài nguyên Hành trình sành ăn"),
        .init(key: "食谱", title: "Công thức", detail: "Tài nguyên Hành trình sành ăn"),
        .init(key: "辣椒粉", title: "Bột ớt", detail: "Tài nguyên Hành trình sành ăn"),
        .init(key: "食册", title: "Sổ món ăn", detail: "Tài nguyên Hành trình sành ăn"),
        .init(key: "卷轴", title: "Cuộn giấy", detail: "Tài nguyên Hành trình sành ăn"),
        .init(key: "香港蓝图", title: "Bản vẽ Hồng Kông", detail: "Tài nguyên Hành trình sành ăn"),
        .init(key: "香港食册", title: "Sổ món ăn Hồng Kông", detail: "Tài nguyên Hành trình sành ăn")
    ]
    let gourmetPlistFields: [GourmetJourneyField] = [
        .init(key: "monopoly_auto_mode", title: "Chế độ tự động", detail: "Chế độ tự động của Hành trình"),
        .init(key: "monopoly_auto_remain", title: "Lượt tự động còn lại", detail: "Số lượt/hành động tự động còn lại"),
        .init(key: "monopoly_exchange_count", title: "Lượt đổi cửa hàng", detail: "Số lượt đổi trong cửa hàng")
    ]

    func importPlist(from url: URL) {
        do {
            let acquired = url.startAccessingSecurityScopedResource(); defer { if acquired { url.stopAccessingSecurityScopedResource() } }
            let data = try Data(contentsOf: url)
            guard let plist = try PropertyListSerialization.propertyList(from: data, options: [], format: nil) as? [String: Any] else { throw SaveEditorError.invalidPlist }
            guard let rawPlayer = plist["key_player_data"], let rawBackup = plist["Data_BackUp"] else { throw SaveEditorError.requiredKeysMissing }
            player = try decodePlayer(rawPlayer); originalPlayer = player; backup = try decodeBackup(rawBackup); sourcePlist = plist; importedFileName = url.lastPathComponent; isLoaded = true; try writeWorkspace(); status = "Đã giải mã. Chọn mục ở tab Chỉnh sửa để bắt đầu."
        } catch { errorMessage = error.localizedDescription }
    }
    func value(for key: String) -> String { string(player[key]) }
    func updateValue(_ text: String, key: String) { let value = text.trimmingCharacters(in: .whitespacesAndNewlines); guard !value.isEmpty else { return }; player[key] = Double(value).map(JSONValue.number) ?? .string(value); persist() }
    func boolValue(_ key: String) -> Bool { player[key]?.boolValue ?? false }
    func setBool(_ key: String, _ value: Bool) { player[key] = .bool(value); persist() }

    func runMassAction(_ action: String) {
        guard ensureLoaded() else { return }; var changed = 0
        switch action {
        case "foods": changed = mutateArray("foodDatas") { $0["isUnlock"] = .bool(true); $0["IsUnlcked"] = .bool(true) }
        case "facilities": changed = mutateArray("facilityDatas") { $0["isOwn"] = .bool(true) }
        case "areas": for key in ["regionUnlock", "areaUnlock", "regionInitFlag"] { changed += fillBooleanValues(key) }
        case "favor": changed = mutateValues("FavorabilityData") { $0["CurrentFavorScore"] = .number(99999) }
        case "staff": changed = mutateArray("staffDatas") { $0["isOwn"] = .bool(true) }
        case "tasks": for key in ["normalTaskDatas", "dailyTaskDatas", "dailyActTaskDatas", "chapterTasks"] { changed += completeTasks(key) }
        default: break }
        persist(); infoMessage = "Đã cập nhật \(changed) mục."
    }
    func extendCard(superCard: Bool) { guard ensureLoaded() else { return }; let key = superCard ? "superMonthCardData" : "monthCardData"; let now = Date().timeIntervalSince1970; var wrapper = player[key]?.objectValue ?? [:]; var values = wrapper["values"]?.arrayValue ?? []; if values.isEmpty { values = [.object(["EndTime": .number(now + 2_592_000)])] } else { values = values.map { var item = $0.objectValue ?? [:]; item["EndTime"] = .number(max(item["EndTime"]?.numberValue ?? 0, now) + 2_592_000); return .object(item) } }; wrapper["values"] = .array(values); player[key] = .object(wrapper); persist(); infoMessage = "Đã gia hạn thẻ tháng thêm 30 ngày." }
    func activateAdFree() { for key in ["isBoughtRemoveAd", "hasRemoveAd", "removeAdCard", "isRemoveAd"] { player[key] = .bool(true) }; persist(); infoMessage = "Đã cập nhật trạng thái loại bỏ quảng cáo." }
    func resetGiftCodes() { player["cdkUsedList"] = .array([]); persist(); infoMessage = "Đã xóa lịch sử Giftcode." }
    func unlockPurchases(_ key: String) { guard var value = player[key] else { return }; recursiveUnlock(&value); player[key] = value; persist(); infoMessage = "Đã mở khóa gói \(key)." }
    func purchaseKeys() -> [String] { player.objectValue?.keys.filter { $0.localizedCaseInsensitiveContains("iap") || $0.localizedCaseInsensitiveContains("purchase") || $0.localizedCaseInsensitiveContains("pack") }.sorted() ?? [] }
    func unlockSkins() { guard var item = player["roleSkinIdUnlock"]?.objectValue, let values = item["values"]?.arrayValue else { infoMessage = "Không tìm thấy roleSkinIdUnlock."; return }; item["values"] = .array(values.map { _ in .bool(true) }); player["roleSkinIdUnlock"] = .object(item); persist(); infoMessage = "Đã mở khóa trang phục nhân viên." }
    func advancedValue(_ key: String) -> String { string(keyedValues(key).first?.2) }
    func advancedDate(_ key: String) -> Date {
        let stamp = keyedValues(key).first?.2.numberValue ?? Date().timeIntervalSince1970 * 1_000
        return Date(timeIntervalSince1970: stamp / 1_000)
    }
    func gatePassScore() -> String { string(player["gatePassData"]?.objectValue?["values"]?.arrayValue?.first?.objectValue?["score"]) }
    func setAdvanced(adCount: String, nextReward: Date, eventScore: String, freeUntil: Date, passScore: String) {
        setAllKeyedValues("rewardAdCount", value: number(adCount))
        setAllKeyedValues("rewardAdNextRewardTs", value: .number(nextReward.timeIntervalSince1970 * 1_000))
        setAllKeyedValues("DoubleElevenScoreAll", value: number(eventScore))
        setAllKeyedValues("DoubleElevenFreeBuyTs", value: .number(freeUntil.timeIntervalSince1970 * 1_000))
        guard var gate = player["gatePassData"]?.objectValue else { persist(); infoMessage = "Đã lưu quảng cáo và sự kiện."; return }
        gate["values"] = .array((gate["values"]?.arrayValue ?? []).map { var pass = $0.objectValue ?? [:]; pass["score"] = number(passScore); return .object(pass) })
        player["gatePassData"] = .object(gate); persist(); infoMessage = "Đã lưu quảng cáo và sự kiện."
    }
    func cardEndDate(superCard: Bool) -> Date {
        let key = superCard ? "superMonthCardData" : "monthCardData"
        let timestamp = player[key]?.objectValue?["values"]?.arrayValue?.first?.objectValue?["EndTime"]?.numberValue ?? Date().timeIntervalSince1970
        return Date(timeIntervalSince1970: timestamp)
    }
    func setCardEndDate(_ date: Date, superCard: Bool) {
        let key = superCard ? "superMonthCardData" : "monthCardData"
        var wrapper = player[key]?.objectValue ?? [:]
        var values = wrapper["values"]?.arrayValue ?? []
        if values.isEmpty { values = [.object(["EndTime": .number(date.timeIntervalSince1970)])] }
        else { var first = values[0].objectValue ?? [:]; first["EndTime"] = .number(date.timeIntervalSince1970); values[0] = .object(first) }
        wrapper["values"] = .array(values); player[key] = .object(wrapper); persist()
    }

    func gourmetResourceValue(for key: String) -> String {
        let map = player["monopolyCoinMap"]?.objectValue ?? [:]
        let keys = map["keys"]?.arrayValue ?? []
        let values = map["values"]?.arrayValue ?? []
        guard let index = keys.firstIndex(where: { string($0) == key }), values.indices.contains(index) else { return "0" }
        return string(values[index])
    }
    func gourmetPlistValue(for key: String) -> String {
        if let number = sourcePlist[key] as? NSNumber { return String(number.intValue) }
        if let number = sourcePlist[key] as? Int { return String(number) }
        if let text = sourcePlist[key] as? String { return text }
        return "0"
    }
    func saveGourmetJourney(resources: [String: String], plistSettings: [String: String]) {
        guard ensureLoaded() else { return }
        var parsedResources: [String: JSONValue] = [:]
        var parsedSettings: [String: Int] = [:]
        for field in gourmetResourceFields {
            let raw = resources[field.key]?.trimmingCharacters(in: .whitespacesAndNewlines) ?? "0"
            guard let value = Int(raw), value >= 0 else { errorMessage = "\(field.title) phải là số nguyên không âm."; return }
            parsedResources[field.key] = .number(Double(value))
        }
        for field in gourmetPlistFields {
            let raw = plistSettings[field.key]?.trimmingCharacters(in: .whitespacesAndNewlines) ?? "0"
            guard let value = Int(raw), value >= 0 else { errorMessage = "\(field.title) phải là số nguyên không âm."; return }
            parsedSettings[field.key] = value
        }
        for (key, value) in parsedResources {
            upsertKeyedValue(on: &player, mapKey: "monopolyCoinMap", id: key, value: value)
            upsertKeyedValue(on: &backup, mapKey: "monopolyCoinMap", id: key, value: value)
        }
        for (key, value) in parsedSettings { sourcePlist[key] = value }
        persist()
        infoMessage = "Đã lưu 12 tài nguyên và 3 thiết lập Hành trình sành ăn."
    }

    func manualRows(_ area: ManualArea) -> [EditableRow] {
        switch area {
        case .facilities: return (player["facilityDatas"]?.arrayValue ?? []).map { let o = $0.objectValue ?? [:]; return .init(identifier: string(o["id"]), subtitle: "Vùng \(string(o["region"])) · Loại \(string(o["category"]))", values: [string(o["lv"]), boolString(o["isOwn"])]) }
        case .foods: return (player["foodDatas"]?.arrayValue ?? []).map { let o = $0.objectValue ?? [:]; return .init(identifier: string(o["id"]), subtitle: "Món ăn", values: [string(o["proficiency"]), boolString(o["isUnlock"]), boolString(o["isLimitCut"]), string(o["salesVolume"])]) }
        case .customers: return valuesArray("FavorabilityData").map { let o = $0.objectValue ?? [:]; return .init(identifier: string(o["CustomerId"]), subtitle: "Khách hàng", values: [string(o["CurrentLevel"]), string(o["CurrentFavorScore"])]) }
        case .inventory: return ["pointData", "countData", "bagData"].flatMap { key in keyedValues(key).map { .init(identifier: $0.1, subtitle: displayName(for: key), values: [string($0.2)], storageKey: key) } }
        }
    }
    func saveManualRows(_ rows: [EditableRow], area: ManualArea) {
        switch area {
        case .facilities: mutateArrayAt("facilityDatas") { i, item in item["lv"] = number(rows[safe: i]?.values[safe: 0]); item["isOwn"] = .bool(bool(rows[safe: i]?.values[safe: 1])) }
        case .foods: mutateArrayAt("foodDatas") { i, item in item["proficiency"] = number(rows[safe: i]?.values[safe: 0]); let unlocked = bool(rows[safe: i]?.values[safe: 1]); item["isUnlock"] = .bool(unlocked); item["IsUnlcked"] = .bool(unlocked); item["isLimitCut"] = .bool(bool(rows[safe: i]?.values[safe: 2])); item["salesVolume"] = number(rows[safe: i]?.values[safe: 3]) }
        case .customers: mutateValuesAt("FavorabilityData") { i, item in item["CurrentLevel"] = number(rows[safe: i]?.values[safe: 0]); item["CurrentFavorScore"] = number(rows[safe: i]?.values[safe: 1]) }
        case .inventory: for row in rows { setKeyedValue(row.storageKey ?? row.subtitle, id: row.identifier, value: number(row.values.first)) }
        }; persist(); infoMessage = "Đã lưu các thay đổi thủ công."
    }
    func limitRows() -> [EditableRow] {
        let words = ["Count", "Limit", "Ts", "Flag", "Purchase"]
        var rows: [EditableRow] = []
        for (key, value) in player.objectValue ?? [:] {
            guard words.contains(where: { key.localizedCaseInsensitiveContains($0) }),
                  let object = value.objectValue,
                  let keys = object["keys"]?.arrayValue,
                  let values = object["values"]?.arrayValue else { continue }
            for (identifier, currentValue) in zip(keys, values) {
                rows.append(.init(identifier: string(identifier), subtitle: displayName(for: key), values: [string(currentValue)], storageKey: key))
            }
        }
        return rows.sorted { $0.subtitle < $1.subtitle }
    }
    func saveLimitRows(_ rows: [EditableRow]) { for row in rows { setKeyedValue(row.storageKey ?? row.subtitle, id: row.identifier, value: number(row.values.first)) }; persist(); infoMessage = "Đã lưu lượt và giới hạn." }
    func fusionRows(_ key: String) -> [EditableRow] { keyedValues(key).map { .init(identifier: $0.1, subtitle: displayName(for: key), values: [string($0.2)], storageKey: key) } }
    func saveFusionRows(_ rows: [EditableRow]) { for row in rows { setKeyedValue(row.storageKey ?? row.subtitle, id: row.identifier, value: number(row.values.first)) }; persist(); infoMessage = "Đã lưu dữ liệu ghép đồ." }
    func taskRows(_ area: TaskArea) -> [EditableRow] { (player[area.key]?.arrayValue ?? []).map { let o = $0.objectValue ?? [:]; return .init(identifier: string(o["taskId"] ?? o["id"]), subtitle: area.rawValue, values: [string(o["completeNum"]), string(o["task_count"])]) } }
    func saveTaskRows(_ rows: [EditableRow], area: TaskArea) { mutateArrayAt(area.key) { i, item in item["completeNum"] = number(rows[safe: i]?.values[safe: 0]) }; persist(); infoMessage = "Đã lưu nhiệm vụ." }
    func maxTasks(_ area: TaskArea) { let count = completeTasks(area.key); persist(); infoMessage = "Đã hoàn thành \(count) nhiệm vụ." }
    func luckyRewards() -> [EditableRow] {
        (player["luckyCatRewardItems"]?.arrayValue ?? []).map {
            let object = $0.objectValue ?? [:]
            let itemID = string(object["itemId"])
            let savedType = string(object["type"])
            let type = bundledItemMetadata[itemID]?.type.map { String($0) } ?? (savedType.isEmpty ? itemType(for: itemID) : savedType)
            return .init(identifier: itemID, subtitle: type, values: [string(object["num"]), itemName(for: itemID)])
        }
    }
    func saveLuckyRewards(_ rows: [EditableRow]) {
        player["luckyCatRewardItems"] = .array(rows.map { .object(["type": number($0.subtitle), "itemId": number($0.identifier), "num": number($0.values.first)]) })
        for row in rows {
            if row.values.count > 1, !row.values[1].trimmingCharacters(in: .whitespacesAndNewlines).isEmpty { setItemName(row.values[1], for: row.identifier) }
            setItemType(row.subtitle, for: row.identifier)
        }
        persist(); infoMessage = "Đã lưu phần thưởng Mèo Thần Tài."
    }
    func addLuckyReward(type: String = "3", itemID: String = "0", quantity: String = "1") {
        var values = player["luckyCatRewardItems"]?.arrayValue ?? []
        values.append(.object(["type": number(type), "itemId": number(itemID), "num": number(quantity)]))
        player["luckyCatRewardItems"] = .array(values)
        persist()
    }
    func itemName(for id: String) -> String { itemCatalog[id] ?? "" }
    func itemType(for id: String) -> String { itemTypes[id] ?? "3" }
    func itemDescription(for id: String) -> String { bundledItemMetadata[id]?.description?.trimmingCharacters(in: .whitespacesAndNewlines) ?? "" }
    func isUsefulItem(for id: String) -> Bool { bundledItemMetadata[id]?.isUseful ?? false }
    func canEditItemType(for id: String) -> Bool {
        itemName(for: id).trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
    }
    func canEditItemName(for id: String) -> Bool {
        guard let value = Int(id) else { return false }
        return value >= 3001 || (itemCatalog[id] ?? "").trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
    }
    func setItemName(_ name: String, for id: String) {
        guard !id.isEmpty, canEditItemName(for: id) else { return }
        itemCatalog[id] = name.trimmingCharacters(in: .whitespacesAndNewlines)
        UserDefaults.standard.set(itemCatalog, forKey: "luckyItemCatalog")
    }
    func setItemType(_ type: String, for id: String) {
        guard !id.isEmpty, Int(type) != nil else { return }
        itemTypes[id] = type
        UserDefaults.standard.set(itemTypes, forKey: "luckyItemTypes")
    }
    func itemCatalogEntries() -> [ItemCatalogEntry] {
        itemCatalog
            .map {
                ItemCatalogEntry(
                    itemID: $0.key,
                    type: itemType(for: $0.key),
                    name: $0.value,
                    description: itemDescription(for: $0.key),
                    isUseful: isUsefulItem(for: $0.key),
                    isBuiltIn: (Int($0.key) ?? 3001) <= 3000
                )
            }
            .sorted { lhs, rhs in
                let left = Int(lhs.itemID) ?? .max
                let right = Int(rhs.itemID) ?? .max
                return left == right ? lhs.itemID.localizedStandardCompare(rhs.itemID) == .orderedAscending : left < right
            }
    }
    func saveItemCatalogEntries(_ entries: [ItemCatalogEntry]) -> Bool {
        var result = itemCatalog.filter { (Int($0.key) ?? 3001) <= 3000 }
        var resultTypes = itemTypes.filter { (Int($0.key) ?? 3001) <= 3000 }
        var usedCustomIDs = Set<String>()

        for entry in entries where entry.isBuiltIn {
            guard let number = Int(entry.itemID), number <= 3000 else { continue }
            let currentName = result[entry.itemID] ?? ""
            if entry.allowsBuiltInNameEdit && currentName.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                result[entry.itemID] = entry.name.trimmingCharacters(in: .whitespacesAndNewlines)
            }
            if entry.allowsTypeEdit, Int(entry.type) != nil { resultTypes[entry.itemID] = entry.type }
        }
        for entry in entries where !entry.isBuiltIn {
            let id = entry.itemID.trimmingCharacters(in: .whitespacesAndNewlines)
            guard let number = Int(id), number >= 3001 else {
                errorMessage = "ID item tự thêm phải là số từ 3001 trở lên."
                return false
            }
            guard usedCustomIDs.insert(id).inserted else {
                errorMessage = "ID item \(id) bị trùng trong danh sách."
                return false
            }
            guard Int(entry.type) != nil else {
                errorMessage = "Loại của Item \(id) phải là số nguyên."
                return false
            }
            result[id] = entry.name.trimmingCharacters(in: .whitespacesAndNewlines)
            resultTypes[id] = entry.type
        }

        itemCatalog = result
        itemTypes = resultTypes
        UserDefaults.standard.set(itemCatalog, forKey: "luckyItemCatalog")
        UserDefaults.standard.set(itemTypes, forKey: "luckyItemTypes")
        infoMessage = "Đã lưu Danh sách Item."
        return true
    }
    func importItemCatalog(_ catalog: [String: String], types: [String: String] = [:]) {
        itemCatalog.merge(catalog) { _, imported in imported }
        itemTypes.merge(types) { _, imported in imported }
        UserDefaults.standard.set(itemCatalog, forKey: "luckyItemCatalog")
        UserDefaults.standard.set(itemTypes, forKey: "luckyItemTypes")
        infoMessage = "Đã nhập \(catalog.count) Item và thông tin Loại tương ứng."
    }
    func resetToOriginal() { guard isLoaded else { return }; player = originalPlayer; persist(); infoMessage = "Đã đưa dữ liệu về trạng thái vừa giải mã." }
    func luckyRecords() -> [EditableRow] { (player["luckyCatRecords"]?.arrayValue ?? []).map { let o = $0.objectValue ?? [:]; return .init(identifier: string(o["talkId"]), subtitle: "Vật phẩm \(string(o["itemId"]))", values: [string(o["reward"])]) } }
    func saveLuckyRecords(_ rows: [EditableRow]) {
        guard var records = player["luckyCatRecords"]?.arrayValue else { return }
        for index in records.indices where rows.indices.contains(index) {
            var record = records[index].objectValue ?? [:]
            record["talkId"] = number(rows[index].identifier)
            record["itemId"] = number(rows[index].subtitle.replacingOccurrences(of: "Vật phẩm ", with: ""))
            record["reward"] = number(rows[index].values.first)
            records[index] = .object(record)
        }
        player["luckyCatRecords"] = .array(records); persist(); infoMessage = "Đã lưu lịch sử Mèo Thần Tài."
    }
    func maxGatePass() { guard var wrapper = player["gatePassData"]?.objectValue else { infoMessage = "Không có thẻ mùa giải trong save này."; return }; var values = wrapper["values"]?.arrayValue ?? []; values = values.map { value in var pass = value.objectValue ?? [:]; pass["score"] = .number(100000); pass["taskDatas"] = .array((pass["taskDatas"]?.arrayValue ?? []).map { var x = $0.objectValue ?? [:]; x["taskProgress"] = .number(999); x["taskState"] = .number(2); return .object(x) }); pass["challengeDatas"] = .array((pass["challengeDatas"]?.arrayValue ?? []).map { var x = $0.objectValue ?? [:]; x["score"] = .number(999); x["grade"] = .number(99); return .object(x) }); return .object(pass) }; wrapper["values"] = .array(values); player["gatePassData"] = .object(wrapper); persist(); infoMessage = "Đã tối đa thẻ mùa giải." }
    func claimEventRewards() { let keys = ["signInmidAutumnReward", "signInMasParkourReward", "CommonSign2Reward", "christmasDayReward", "signInSevenReward", "CommonSign3Reward", "thanksGivingIntegralOnceReward"]; var count = 0; for key in keys { guard var object = player[key]?.objectValue, let values = object["values"]?.arrayValue else { continue }; object["values"] = .array(values.map { if case .bool(false) = $0 { count += 1; return .bool(true) }; return $0 }); player[key] = .object(object) }; persist(); infoMessage = count == 0 ? "Không tìm thấy quà sự kiện chưa nhận." : "Đã đánh dấu nhận \(count) phần thưởng." }

    func prepareExport() -> BinaryPlistDocument? { guard isLoaded else { return nil }; do { var output = sourcePlist; output["key_player_data"] = try encodePlayer(player); output["Data_BackUp"] = try encodeBackup(backup); status = "Đã đóng gói Binary PLIST. Chọn nơi lưu trong Files."; return .init(data: try PropertyListSerialization.data(fromPropertyList: output, format: .binary, options: 0)) } catch { errorMessage = error.localizedDescription; return nil } }
    func finishExport(deleteWorkspace: Bool = true) { clearWorkspace(); infoMessage = "Đã xuất file và xóa dữ liệu giải mã khỏi ứng dụng." }
    func clearWorkspace() { do { if FileManager.default.fileExists(atPath: workspaceURL.path) { try FileManager.default.removeItem(at: workspaceURL) }; hasWorkspace = false; status = "Đã xóa dữ liệu giải mã khỏi app." } catch { errorMessage = error.localizedDescription } }
    private func ensureLoaded() -> Bool { guard isLoaded else { errorMessage = "Hãy chọn file PLIST trước."; return false }; return true }
    private func loadItemCatalog() {
        var catalog: [String: String] = [:]
        if let url = Bundle.main.url(forResource: "ItemCatalog", withExtension: "json"), let data = try? Data(contentsOf: url), let bundled = try? JSONDecoder().decode([String: String].self, from: data) { catalog = bundled }
        if let saved = UserDefaults.standard.dictionary(forKey: "luckyItemCatalog") as? [String: String] { catalog.merge(saved) { _, savedValue in savedValue } }
        itemCatalog = catalog
        if let url = Bundle.main.url(forResource: "ItemCatalogMetadata", withExtension: "json"), let data = try? Data(contentsOf: url), let metadata = try? JSONDecoder().decode([String: BuiltInItemMetadata].self, from: data) {
            bundledItemMetadata = metadata
        }
        var types = bundledItemMetadata.compactMapValues { $0.type.map { String($0) } }
        if let saved = UserDefaults.standard.dictionary(forKey: "luckyItemTypes") as? [String: String] {
            // Built-in metadata is authoritative for known Items. Keep saved values
            // for custom IDs and the built-in IDs which still have no known Type.
            for (id, type) in saved where bundledItemMetadata[id]?.type == nil {
                types[id] = type
            }
        }
        itemTypes = types
    }
    private func persist() { do { try writeWorkspace() } catch { errorMessage = error.localizedDescription } }
    private func mutateArray(_ key: String, _ body: (inout JSONValue) -> Void) -> Int { guard var values = player[key]?.arrayValue else { return 0 }; for i in values.indices { body(&values[i]) }; player[key] = .array(values); return values.count }
    private func mutateArrayAt(_ key: String, _ body: (Int, inout JSONValue) -> Void) { guard var values = player[key]?.arrayValue else { return }; for i in values.indices { body(i, &values[i]) }; player[key] = .array(values) }
    private func valuesArray(_ key: String) -> [JSONValue] { player[key]?.objectValue?["values"]?.arrayValue ?? [] }
    private func mutateValues(_ key: String, _ body: (inout JSONValue) -> Void) -> Int { guard var wrapper = player[key]?.objectValue, var values = wrapper["values"]?.arrayValue else { return 0 }; for i in values.indices { body(&values[i]) }; wrapper["values"] = .array(values); player[key] = .object(wrapper); return values.count }
    private func mutateValuesAt(_ key: String, _ body: (Int, inout JSONValue) -> Void) { guard var wrapper = player[key]?.objectValue, var values = wrapper["values"]?.arrayValue else { return }; for i in values.indices { body(i, &values[i]) }; wrapper["values"] = .array(values); player[key] = .object(wrapper) }
    private func fillBooleanValues(_ key: String) -> Int { guard var wrapper = player[key]?.objectValue, let values = wrapper["values"]?.arrayValue else { return 0 }; wrapper["values"] = .array(values.map { _ in .bool(true) }); player[key] = .object(wrapper); return values.count }
    private func completeTasks(_ key: String) -> Int { guard var tasks = player[key]?.arrayValue else { return 0 }; for i in tasks.indices { var task = tasks[i].objectValue ?? [:]; let target = max(task["task_count"]?.numberValue ?? 0, 1); if (task["completeNum"]?.numberValue ?? 0) < target { task["completeNum"] = .number(target) }; tasks[i] = .object(task) }; player[key] = .array(tasks); return tasks.count }
    private func keyedValues(_ key: String) -> [(Int, String, JSONValue)] { guard let object = player[key]?.objectValue, let keys = object["keys"]?.arrayValue, let values = object["values"]?.arrayValue else { return [] }; return zip(keys.indices, zip(keys, values)).map { ($0.0, string($0.1.0), $0.1.1) } }
    private func setKeyedValue(_ key: String, id: String, value: JSONValue) { guard var object = player[key]?.objectValue, let keys = object["keys"]?.arrayValue, var values = object["values"]?.arrayValue, let index = keys.firstIndex(where: { string($0) == id }), values.indices.contains(index) else { return }; values[index] = value; object["values"] = .array(values); player[key] = .object(object) }
    private func upsertKeyedValue(on document: inout JSONValue, mapKey: String, id: String, value: JSONValue) {
        var root = document.objectValue ?? [:]
        var map = root[mapKey]?.objectValue ?? [:]
        var keys = map["keys"]?.arrayValue ?? []
        var values = map["values"]?.arrayValue ?? []
        if let index = keys.firstIndex(where: { string($0) == id }) {
            while values.count <= index { values.append(.number(0)) }
            values[index] = value
        } else {
            keys.append(.string(id))
            values.append(value)
        }
        map["keys"] = .array(keys)
        map["values"] = .array(values)
        root[mapKey] = .object(map)
        document = .object(root)
    }
    private func setAllKeyedValues(_ key: String, value: JSONValue) { guard var object = player[key]?.objectValue, let values = object["values"]?.arrayValue else { return }; object["values"] = .array(values.map { _ in value }); player[key] = .object(object) }
    private func recursiveUnlock(_ value: inout JSONValue) { switch value { case .object(var object): for key in object.keys { if ["isBought", "hasPurchased", "isUnlock", "isPremium", "IsUnlcked"].contains(key) { object[key] = .bool(true) } else if var child = object[key] { recursiveUnlock(&child); object[key] = child } }; value = .object(object); case .array(var array): for i in array.indices { recursiveUnlock(&array[i]) }; value = .array(array); default: break } }
    private func string(_ value: JSONValue?) -> String { guard let value else { return "" }; switch value { case .number(let x): return x.rounded() == x ? String(Int64(x)) : String(x); case .string(let x): return x; case .bool(let x): return x ? "true" : "false"; default: return "" } }
    private func displayName(for key: String) -> String {
        let names = ["pointData": "Dữ liệu điểm", "countData": "Dữ liệu số lượng", "bagData": "Túi đồ", "fusionElementBalls": "Bóng nguyên tố", "fusionStockItems": "Kho ghép đồ"]
        return names[key] ?? "Dữ liệu cấu hình"
    }
    private func boolString(_ value: JSONValue?) -> String { value?.boolValue == true ? "true" : "false" }
    private func bool(_ value: String?) -> Bool { ["true", "1", "yes", "y"].contains((value ?? "").lowercased()) }
    private func number(_ value: String?) -> JSONValue { .number(Double(value ?? "0") ?? 0) }
    private func decodePlayer(_ raw: Any) throws -> JSONValue { let text: String; if let data = raw as? Data { text = String(decoding: data, as: UTF8.self) } else if let string = raw as? String { text = string } else { throw SaveEditorError.invalidPlayerData }; return try JSONValue.parse(text: text.replacingOccurrences(of: "\0", with: "").trimmingCharacters(in: .whitespacesAndNewlines)) }
    private func decodeBackup(_ raw: Any) throws -> JSONValue { let encoded: Data; if let data = raw as? Data { encoded = data } else if let string = raw as? String { encoded = Data(string.utf8) } else { throw SaveEditorError.invalidBackupData }; guard let compressed = Data(base64Encoded: encoded) else { throw SaveEditorError.invalidBackupData }; return try JSONDecoder().decode(JSONValue.self, from: GzipCodec.decompress(compressed)) }
    private func encodePlayer(_ data: JSONValue) throws -> String { guard let text = String(data: try JSONEncoder().encode(data), encoding: .utf8) else { throw SaveEditorError.encodingFailed }; return text }
    private func encodeBackup(_ data: JSONValue) throws -> Data { try GzipCodec.compress(JSONEncoder().encode(data)).base64EncodedData() }
    private var workspaceURL: URL { FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0].appendingPathComponent("Decoded_GameData", isDirectory: true) }
    private func writeWorkspace() throws { try FileManager.default.createDirectory(at: workspaceURL, withIntermediateDirectories: true); try player.prettyText.write(to: workspaceURL.appendingPathComponent("key_player_data_DECODED.json"), atomically: true, encoding: .utf8); try backup.prettyText.write(to: workspaceURL.appendingPathComponent("Data_BackUp_DECODED.json"), atomically: true, encoding: .utf8); hasWorkspace = true }
}

private extension JSONValue { var objectValue: [String: JSONValue]? { if case .object(let value) = self { value } else { nil } }; var arrayValue: [JSONValue]? { if case .array(let value) = self { value } else { nil } }; var numberValue: Double? { if case .number(let value) = self { value } else { nil } }; var boolValue: Bool? { if case .bool(let value) = self { value } else { nil } } }
private extension Array { subscript(safe index: Int) -> Element? { indices.contains(index) ? self[index] : nil } }
enum SaveEditorError: LocalizedError { case invalidPlist, requiredKeysMissing, invalidPlayerData, invalidBackupData, encodingFailed; var errorDescription: String? { switch self { case .invalidPlist: "File không phải Binary PLIST hợp lệ."; case .requiredKeysMissing: "Không tìm thấy key_player_data hoặc Data_BackUp trong file."; case .invalidPlayerData: "key_player_data không phải JSON hợp lệ."; case .invalidBackupData: "Data_BackUp không có Base64/GZIP hợp lệ."; case .encodingFailed: "Không thể mã hóa JSON." } } }
struct BinaryPlistDocument: FileDocument { static var readableContentTypes: [UTType] { [.data] }; var data: Data; init(data: Data) { self.data = data }; init(configuration: ReadConfiguration) throws { data = configuration.file.regularFileContents ?? Data() }; func fileWrapper(configuration: WriteConfiguration) throws -> FileWrapper { FileWrapper(regularFileWithContents: data) } }
struct LuckyCatalogDocument: FileDocument {
    static var readableContentTypes: [UTType] { [.json] }
    var catalog: [String: String]
    var types: [String: String]
    init(catalog: [String: String], types: [String: String] = [:]) { self.catalog = catalog; self.types = types }
    init(configuration: ReadConfiguration) throws {
        let data = configuration.file.regularFileContents ?? Data()
        if let payload = try? JSONDecoder().decode(LuckyCatalogPayload.self, from: data) {
            catalog = payload.catalog
            types = payload.types
        } else {
            catalog = try JSONDecoder().decode([String: String].self, from: data)
            types = [:]
        }
    }
    func fileWrapper(configuration: WriteConfiguration) throws -> FileWrapper {
        FileWrapper(regularFileWithContents: try JSONEncoder().encode(LuckyCatalogPayload(catalog: catalog, types: types)))
    }
}
struct LuckyCatalogPayload: Codable { var catalog: [String: String]; var types: [String: String] }
