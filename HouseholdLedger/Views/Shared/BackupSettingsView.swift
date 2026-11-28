import SwiftUI
import UniformTypeIdentifiers

// MARK: - Native iOS FileDocument Types

struct JSONExportDocument: FileDocument {
    static var readableContentTypes: [UTType] { [.json] }
    var data: Data

    init(data: Data) {
        self.data = data
    }

    init(configuration: ReadConfiguration) throws {
        self.data = configuration.file.regularFileContents ?? Data()
    }

    func fileWrapper(configuration: WriteConfiguration) throws -> FileWrapper {
        FileWrapper(regularFileWithContents: data)
    }
}

struct CSVExportDocument: FileDocument {
    static var readableContentTypes: [UTType] { [.commaSeparatedText] }
    var text: String

    init(text: String) {
        self.text = text
    }

    init(configuration: ReadConfiguration) throws {
        if let data = configuration.file.regularFileContents {
            self.text = String(decoding: data, as: UTF8.self)
        } else {
            self.text = ""
        }
    }

    func fileWrapper(configuration: WriteConfiguration) throws -> FileWrapper {
        FileWrapper(regularFileWithContents: Data(text.utf8))
    }
}

// MARK: - Backup & Settings Sheet

struct BackupSettingsView: View {
    @Environment(HouseholdStore.self) private var store
    @Environment(\.dismiss) private var dismiss

    @State private var showJSONExporter = false
    @State private var showCSVExporter = false
    @State private var showJSONImporter = false
    @State private var importReplaceMode = false

    @State private var jsonDoc: JSONExportDocument?
    @State private var csvDoc: CSVExportDocument?

    @State private var statusMessage: String?
    @State private var showResetConfirm = false

    var body: some View {
        @Bindable var bindableStore = store

        NavigationStack {
            Form {
                Section {
                    Picker("本機使用角色", selection: $bindableStore.userRole) {
                        ForEach(AppUserRole.allCases) { role in
                            Text(role.label).tag(role)
                        }
                    }
                } header: {
                    Text("家庭角色與權限模式")
                } footer: {
                    Text("同一個 App 裝在家人手機上，選擇「兒子」或「女兒」即切換為專屬精簡記帳頁，僅能看到自己的紀錄；「自己付」永遠不公開給家長，「爸爸付」即時同步至家長帳本。")
                }

                Section("外觀主題") {
                    Picker("顯示風格", selection: $bindableStore.themePreference) {
                        ForEach(AppThemePreference.allCases) { pref in
                            Text(pref.label).tag(pref)
                        }
                    }
                    .pickerStyle(.segmented)
                }

                Section {
                    Button {
                        if let data = try? store.exportJSONData() {
                            jsonDoc = JSONExportDocument(data: data)
                            showJSONExporter = true
                        }
                    } label: {
                        Label("匯出完整 JSON 備份", systemImage: "square.and.arrow.up")
                    }

                    Button {
                        let csv = store.exportEntriesCSV(rocYear: store.selectedROCYear)
                        csvDoc = CSVExportDocument(text: csv)
                        showCSVExporter = true
                    } label: {
                        Label("匯出民國 \(store.selectedROCYear) 年 CSV 報表（Excel 相容）", systemImage: "tablecells")
                    }
                } header: {
                    Text("匯出與備份")
                } footer: {
                    Text("CSV 檔案包含 UTF-8 BOM，在電腦 Excel 直接開啟繁體中文不亂碼。")
                }

                Section {
                    Button {
                        importReplaceMode = false
                        showJSONImporter = true
                    } label: {
                        Label("合併匯入 JSON（保留現有資料）", systemImage: "tray.and.arrow.down")
                    }

                    Button {
                        importReplaceMode = true
                        showJSONImporter = true
                    } label: {
                        Label("覆蓋還原 JSON（含 Excel 轉檔匯入）", systemImage: "arrow.triangle.2.circlepath.doc.on.clipboard")
                    }
                } header: {
                    Text("從 JSON / Excel 轉換檔匯入")
                } footer: {
                    Text("在電腦上執行 scripts/excel_to_app_json.py 將 .xlsm 轉為 JSON 並傳至 iPhone「檔案」App，即可在此一鍵覆蓋還原。")
                }

                Section("資料工具") {
                    Button {
                        store.reloadInitialSeedData()
                        statusMessage = "已重新載入內建的 115／116 年與房貸初始資料。"
                    } label: {
                        Label("重新載入內建初始帳本（115／116／房貸）", systemImage: "arrow.counterclockwise.circle")
                    }

                    Button {
                        store.loadSampleData()
                        statusMessage = "已載入去識別化範例資料。"
                    } label: {
                        Label("載入範例示範資料", systemImage: "sparkles.rectangle.stack")
                    }

                    Button(role: .destructive) {
                        showResetConfirm = true
                    } label: {
                        Label("清空為空白帳本", systemImage: "trash")
                    }
                }

                if let statusMessage {
                    Section("執行結果") {
                        Text(statusMessage)
                            .font(.subheadline)
                            .foregroundStyle(.secondary)
                    }
                }
            }
            .navigationTitle("設定與資料備份")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button("完成") { dismiss() }
                }
            }
            .fileExporter(
                isPresented: $showJSONExporter,
                document: jsonDoc,
                contentType: .json,
                defaultFilename: "HouseholdLedger_ROC\(store.selectedROCYear)_Backup"
            ) { result in
                switch result {
                case .success:
                    statusMessage = "已成功匯出 JSON 備份檔。"
                case .failure(let error):
                    statusMessage = "匯出失敗：\(error.localizedDescription)"
                }
            }
            .fileExporter(
                isPresented: $showCSVExporter,
                document: csvDoc,
                contentType: .commaSeparatedText,
                defaultFilename: "HouseholdLedger_ROC\(store.selectedROCYear)"
            ) { result in
                switch result {
                case .success:
                    statusMessage = "已成功匯出 CSV 報表。"
                case .failure(let error):
                    statusMessage = "匯出失敗：\(error.localizedDescription)"
                }
            }
            .fileImporter(
                isPresented: $showJSONImporter,
                allowedContentTypes: [.json],
                allowsMultipleSelection: false
            ) { result in
                handleJSONImport(result: result)
            }
            .alert("確定要清空所有紀錄？", isPresented: $showResetConfirm) {
                Button("取消", role: .cancel) {}
                Button("清空帳本", role: .destructive) {
                    store.resetToEmpty()
                    statusMessage = "已重設為空白帳本。"
                }
            } message: {
                Text("建議先匯出 JSON 備份檔再執行清空。")
            }
        }
    }

    private func handleJSONImport(result: Result<[URL], Error>) {
        switch result {
        case .failure(let error):
            statusMessage = "選取檔案失敗：\(error.localizedDescription)"
        case .success(let urls):
            guard let url = urls.first else { return }
            let accessed = url.startAccessingSecurityScopedResource()
            defer {
                if accessed { url.stopAccessingSecurityScopedResource() }
            }
            do {
                let data = try Data(contentsOf: url)
                let count = try store.importJSONData(data, replaceExisting: importReplaceMode)
                statusMessage = importReplaceMode
                    ? "覆蓋還原完成！共載入 \(count) 筆年度收支紀錄與各模組資料。"
                    : "合併匯入完成！共新增 \(count) 筆收支紀錄。"
            } catch {
                statusMessage = "解析 JSON 失敗，請確認檔案格式正確：\(error.localizedDescription)"
            }
        }
    }
}
