# 家庭理財記帳（HouseholdLedger）— 原生 SwiftUI iOS App

專為台灣家庭財務管理設計的原生 **iOS 17+ SwiftUI + Swift Charts** 應用程式，完整對應「家用記帳」Excel 工作簿的 6 大財務模組，並採用 5 個底部導覽分頁整合操作體驗。

## 功能模組一覽

| 分頁 | 對應功能與原 Excel 工作表 |
| --- | --- |
| **1. 總覽** | 民國年切換、6 大核心指標（收入／支出／結餘／股利／投入／期末累計現金）、1–12 月累計現金流曲線圖、9 大支出分類圓環圖（房貸、生活費、稅費、保險、教育、旅遊活動、年節、還款、其他）、房貸存摺餘額不足提醒。 |
| **2. 帳本與零花** | **年度收支帳本**：收入／支出／股利／投入獨立記錄、年終獎金一鍵連帶估算 5% 預扣稅與 2.11% 補充保費、年度固定收支參數一鍵產生 1–12 月固定項目。<br>**每月零花**：1–12 月「現金 vs 刷卡」分開記帳、累計月平均、右滑一鍵同步至年度帳本。 |
| **3. 房貸與投資** | **房貸與增貸**：多筆貸款管理、寬限期與分段利率本息平均攤還表、提前多還本金即時省息試算、扣款存摺餘額警示。<br>**ETF 持股與配息**：股數／張數、成本、淨值、未實現損益、歷次配息明細與含息總報酬率。 |
| **4. 專項清單** | 支援 **過年紅包、春節送禮、過年支出、補憑證清單** 4 種範本，內建數量 × 單價加總、缺額追蹤，並支援一鍵彙整寫入年度帳本。 |
| **5. 稅務與退休** | **台灣繳稅預估**：116 年度綜所稅級距與累進差額、自動比較列舉 vs 標準扣除、自用房貸利息上限 30 萬扣儲蓄特扣、股利 28% 分離課稅、房屋稅合計，還可一鍵帶入房貸年度利息。<br>**歷年年終統計**：民國歷年稅前／5% 預扣／實領長條圖與紀錄。<br>**勞保勞退試算**：65 歲退休勞保年金 A 式 vs B 式擇優月領、勞退舊制結清與新制複利成長曲線。 |

---

## 如何在 Mac 上開啟並安裝到 iPhone

1. 將整個 `HouseholdLedger-iOS` 資料夾複製到 **Mac**（需安裝 **Xcode 15.4 或以上版本**）。
2. 雙擊開啟 `HouseholdLedger.xcodeproj`。
3. 在 Xcode 左側點選最上層藍色專案圖示 `HouseholdLedger` → 選擇 Target `HouseholdLedger` → 切換到 **Signing & Capabilities** 分頁：
   - 勾選 **Automatically manage signing**。
   - **Team** 選擇你的 Apple ID（免費個人帳號即可安裝到自己的 iPhone 測試；若已有年費 Apple Developer 帳號則不受 7 天重簽限制）。
   - 若提示 Bundle Identifier 重複，將 `com.householdledger.app` 改為專屬名稱（例如 `com.yourname.householdledger`）。
4. 接上 iPhone（或選擇 iOS 17+ 模擬器），按下左上角 **▶ Run（Cmd + R）** 即可建置並安裝到手機！

> 若你偏好使用 XcodeGen，專案根目錄也附有 `project.yml`，可在終端機執行 `xcodegen generate` 重新產生 `.xcodeproj`。

---

## 如何把你自己的 Excel（`.xlsm`）資料匯入 iPhone App

App 預設使用**去識別化的範例資料**，不會在程式碼中寫入任何個人隱私資料。若你想把自己的家用記帳 `.xlsm` 完整匯入 App：

1. 在 Windows 或 Mac 終端機執行零相依轉換腳本（無需安裝任何 Python 套件）：
   ```powershell
   python scripts/excel_to_app_json.py "你的路徑\家用記帳-1151109.xlsm" "my_backup.json"
   ```
2. 將產出的 `my_backup.json` 透過 AirDrop、iCloud Drive 或 Google Drive 傳送到 iPhone 的「檔案」App。
3. 開啟 iPhone 上的「**家庭理財記帳**」App → 點擊右上角齒輪圖示（設定與資料備份）→ 點選「**覆蓋還原 JSON（含 Excel 轉檔匯入）**」並選擇 `my_backup.json` 即可完成匯入！
