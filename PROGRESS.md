# 開發進度與交接文件（PROGRESS.md）

> **給 Mac 端 Antigravity 助手的快速接手指南**：此專案是在 Windows 環境中依使用者的家用記帳 Excel 工作簿（15 個工作表）需求所建立的 **iOS 17+ 原生 SwiftUI + Swift Charts** 專案。因 Windows 無法執行 `xcodebuild`，目前已完成全部原始碼、Xcode 專案檔與 Excel 轉檔腳本的靜態驗證，**切換至 Mac 後的首要任務是在 Xcode 中編譯、修正任何編譯細節並於 iOS 模擬器／實機驗證**。

---

## 1. 技術棧與設計決策

> [!IMPORTANT]
> **使用者明確要求（Mac 端開發必守）**
> - **零付費第三方服務**：嚴禁引入任何收費或需綁卡／計費的服務（包含 Firebase、付費雲端資料庫、付費 API、付費套件等），App 本身亦不依賴 Python 或外部後端。
> - **目標為正式部署 iOS App**：維持 100% Apple 原生框架（SwiftUI、Swift Charts、Foundation、本地檔案儲存；若未來需要跨裝置同步，僅優先考慮 Apple 原生免費機制或本機 JSON／CSV 匯出入）。

- **最低系統版本**：iOS 17.0+（Swift 5.9+）
- **架構與框架**：
  - 純原生 **SwiftUI** + **Observation (`@Observable`)**（不使用舊版 `ObservableObject` / `@Published`）
  - **Swift Charts**（`AreaMark`、`LineMark`、`BarMark`、`SectorMark` 圓環圖）
  - **本機資料持久化**：`Codable` JSON 存於 App `Documents/household_ledger_v1.json`（ISO-8601 日期格式），主題偏好存於 `UserDefaults`
  - **匯入／匯出**：原生 `.fileExporter` / `.fileImporter`（`JSONExportDocument`、`CSVExportDocument` 含 UTF-8 BOM）
- **隱私與初始資料**：
  - 此 GitHub 倉庫為 **Private 私有倉庫**。依使用者要求，已將「家用記帳-1151109.xlsm」轉換為 `HouseholdLedger/InitialSeedData.json` 並內建至 App Bundle Resources 中（首次啟動自動載入 **115 年記帳、116 年預估收支、主房貸與三信增貸含歷史利率與提前還本、115 年每月零花、ETF 持股配息、年節清單、116 繳稅預估、歷年年終與勞保勞退資料**）。
  - **請維持此倉庫為 Private，勿改為 Public**；`.gitignore` 仍持續排除原始 `.xlsm`、`.xlsx` 與臨時備份檔。

---

## 2. 功能規劃與現況（6 大模組整合為 5 個底部 Tab）

| Tab | 模組 | 核心檔案 | 狀態 |
| --- | --- | --- | --- |
| **Tab 1：總覽** | 民國年切換、6 大 KPI（收入／支出／結餘／股利／投入／期末現金）、房貸存摺不足警示、1–12 月累計現金流曲線、9 大支出分類圓環圖與月度摘要表 | `Views/Overview/OverviewView.swift` | ✅ 已完成初版 |
| **Tab 2：帳本與零花** | ① 年度收支帳本（收入／支出／股利／投入、年終獎金自動連帶 5% 預扣稅 + 2.11% 補充保費、年度固定參數一鍵補齊 1–12 月）<br>② 每月零花（現金 vs 刷卡、累計月平均、右滑同步至年度帳本） | `Views/Ledger/LedgerHubView.swift`<br>`Views/Ledger/CashflowLedgerView.swift`<br>`Views/Ledger/AllowanceView.swift` | ✅ 已完成初版 |
| **Tab 3：房貸與投資** | ① 多筆房貸／增貸（分段利率、寬限期、本息攤還表、提前多還本金即時試算、存摺扣款餘額提醒）<br>② ETF 持股與配息明細（股數／張數、成本、現價、未實現損益、歷次配息與含息總報酬） | `Views/Assets/AssetsHubView.swift`<br>`Views/Assets/LoansView.swift`<br>`Views/Assets/ETFPortfolioView.swift` | ✅ 已完成初版 |
| **Tab 4：專項清單** | 4 種範本：過年紅包、春節送禮、過年支出、補憑證清單（數量 × 單價、缺額追蹤、一鍵彙整寫入年度帳本） | `Views/Lists/SpecialListsView.swift` | ✅ 已完成初版 |
| **Tab 5：稅務與退休** | ① 台灣 116 綜所稅試算（級距累進差額、自動比較列舉 vs 標準扣除、房貸利息上限 30 萬扣儲蓄特扣、股利 28% 分離課稅、可帶入房貸年利息）＋房屋稅試算<br>② 歷年年終獎金統計圖表與明細<br>③ 勞保年金（A／B 式擇優）＋ 勞退新舊制 65 歲退休複利試算 | `Views/Planning/PlanningHubView.swift`<br>`Views/Planning/TaxEstimatorView.swift`<br>`Views/Planning/BonusHistoryView.swift`<br>`Views/Planning/RetirementView.swift` | ✅ 已完成初版 |
| **設定與資料備份** | 家庭角色切換（家長／兒子／女兒）、淺色／深色／系統主題、JSON 完整匯出／合併匯入／覆蓋還原、UTF-8 BOM CSV 匯出、重載初始資料 | `Views/Shared/BackupSettingsView.swift`<br>`Store/HouseholdStore.swift` | ✅ 已完成初版 |
| **家庭角色與即時請款連動** | 兒子／女兒各自獨立極簡記帳頁（支援「爸爸付」vs「自己付」隱私隔離）、Apple CloudKit 雙獨立共享區即時同步（`FamilyShare_Son` / `FamilyShare_Daughter`）、爸爸端「子女請款」即時明細與自動連動更新每月生活費＋月底一鍵匯款結算 | `Models/FamilyAllowanceModels.swift`<br>`Services/CloudKitFamilySyncService.swift`<br>`Views/Family/FamilyAllowanceView.swift` | ✅ 已完成初版（待於 Mac Xcode 開啟 iCloud/CloudKit Capability 實測） |
| **Excel 轉檔工具** | 零相依 Python 腳本，解析 `.xlsm` 15 個工作表輸出 App 可匯入之 `HouseholdSnapshot` JSON | `scripts/excel_to_app_json.py` | ✅ 已實測通過（283 筆收支等全數通過 Schema 檢查） |

---

## 3. 檔案架構地圖（23 支 Swift 檔案）

```text
HouseholdLedger-iOS/
├── HouseholdLedger.xcodeproj/project.pbxproj   # 已登錄全部 23 支 Swift 與 Assets.xcassets
├── project.yml                                 # XcodeGen 備用設定檔
├── README.md                                   # 專案介紹、安裝與 Excel 匯入教學
├── PROGRESS.md                                 # 本交接文件
├── scripts/excel_to_app_json.py                # Excel (.xlsm) -> App JSON 轉換腳本
└── HouseholdLedger/
    ├── HouseholdLedgerApp.swift
    ├── Assets.xcassets/
    ├── Models/
    │   ├── LedgerModels.swift
    │   ├── AssetModels.swift
    │   ├── SpecialListModels.swift
    │   └── PlanningModels.swift
    ├── Engine/
    │   ├── FinancialCalculators.swift
    │   └── SampleDataFactory.swift
    ├── Store/
    │   └── HouseholdStore.swift
    └── Views/
        ├── ContentView.swift
        ├── Shared/ (Formatters.swift, BackupSettingsView.swift)
        ├── Overview/ (OverviewView.swift)
        ├── Ledger/ (LedgerHubView.swift, CashflowLedgerView.swift, AllowanceView.swift)
        ├── Assets/ (AssetsHubView.swift, LoansView.swift, ETFPortfolioView.swift)
        ├── Lists/ (SpecialListsView.swift)
        └── Planning/ (PlanningHubView.swift, TaxEstimatorView.swift, BonusHistoryView.swift, RetirementView.swift)
```

---

## 4. 切到 Mac 後的待辦清單（Next Steps）

1. **首次建置與編譯檢查（最優先）**
   - 用 Xcode 15.4+ 開啟 `HouseholdLedger.xcodeproj`，或在終端機執行：
     ```bash
     xcodebuild -project HouseholdLedger.xcodeproj -scheme HouseholdLedger -sdk iphonesimulator -destination 'platform=iOS Simulator,name=iPhone 16' build
     ```
   - 若出現任何 Swift 編譯警告或錯誤（例如 Swift 6 strict concurrency、iOS 17/18 API 微調），優先修到 **0 errors, 0 warnings**。
2. **補齊 XCTest 單元測試**
   - 為 `FinancialCalculators` 新增 XCTest Target，驗證月度累計現金流、房貸攤還＋提前還本、116 綜所稅級距與列舉／標準自動切換、65 歲勞保年金 A/B 式與勞退複利計算。
3. **啟用 Apple CloudKit 家庭即時同步（零第三方費用）**
   - 在 Xcode Target → **Signing & Capabilities** 點擊 `+ Capability` 加入：
     1. **iCloud** → 勾選 **CloudKit** → 建立／勾選容器 `iCloud.com.householdledger.app`（需與 `CloudKitFamilySyncService.containerIdentifier` 一致，若改 Bundle ID 請同步修改該常數）。
     2. **Background Modes** → 勾選 **Remote notifications**（接收 CloudKit 靜默即時推播）。
   - 在實機上用 TestFlight 安裝給兒子與女兒，於爸爸手機「帳本與零花 → 子女請款」分別產生兒子與女兒的專屬 iCloud 共享邀請連結並各自接受，即可實現即時同步與嚴格權限隔離。
4. **模擬器與實機互動驗證**
   - 在 iPhone 模擬器逐頁操作 5 個 Tab（淺色與深色模式）、新增／編輯／刪除紀錄、測試 `.fileExporter` / `.fileImporter` 匯入由 `excel_to_app_json.py` 產出的 JSON。
4. **視覺與細節強化（選配）**
   - 製作 1024×1024 App Icon 放進 `Assets.xcassets/AppIcon.appiconset/`。
   - 依實機手感調整數字輸入鍵盤工具列（加上「完成」收鍵盤按鈕）、加入 App 鎖（Face ID / Touch ID）或 iCloud Drive 自動同步。
   - 設定 Signing Team 並安裝到使用者的實體 iPhone。
