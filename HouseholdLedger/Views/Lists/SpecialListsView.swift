import SwiftUI

struct SpecialListsView: View {
    @Environment(HouseholdStore.self) private var store
    @State private var showCreateList = false
    @State private var postToast: String? = nil

    var body: some View {
        NavigationStack {
            List {
                if let postToast {
                    Section {
                        Label(postToast, systemImage: "checkmark.circle.fill")
                            .font(.caption)
                            .foregroundStyle(Color(hex: "#059669"))
                    }
                }

                if store.specialLists.isEmpty {
                    ContentUnavailableView("尚無專項清單", systemImage: "gift", description: Text("建立過年紅包、春節送禮、過年支出或補憑證清單。"))
                } else {
                    ForEach(store.specialLists) { list in
                        NavigationLink {
                            SpecialListDetailView(list: list) { updated in
                                store.upsertSpecialList(updated)
                            } onPostToLedger: { month in
                                store.postSpecialListToLedger(list, month: month)
                                postToast = "已將「\(list.title)」總計 \(Formatters.twd(list.totalAmount)) 寫入 \(month) 月帳本。"
                            }
                        } label: {
                            HStack(spacing: 12) {
                                ZStack {
                                    RoundedRectangle(cornerRadius: 10, style: .continuous)
                                        .fill(Color(hex: list.kind.hexColor).opacity(0.15))
                                        .frame(width: 40, height: 40)
                                    Image(systemName: list.kind.systemImage)
                                        .foregroundStyle(Color(hex: list.kind.hexColor))
                                }

                                VStack(alignment: .leading, spacing: 3) {
                                    Text(list.title)
                                        .font(.headline)
                                    HStack(spacing: 6) {
                                        Text(list.kind.rawValue)
                                            .font(.caption2.weight(.semibold))
                                            .padding(.horizontal, 6)
                                            .padding(.vertical, 2)
                                            .background(Color(.tertiarySystemGroupedBackground))
                                            .clipShape(Capsule())
                                        Text("\(list.items.count) 筆項目")
                                            .font(.caption)
                                            .foregroundStyle(.secondary)
                                        if list.targetAmount > 0 {
                                            Text(list.shortfall < 0 ? "尚缺 \(Formatters.twd(abs(list.shortfall)))" : "已達標")
                                                .font(.caption2.weight(.bold))
                                                .foregroundStyle(list.shortfall < 0 ? Color(hex: "#E11D48") : Color(hex: "#059669"))
                                        }
                                    }
                                }

                                Spacer()

                                Text(Formatters.twd(list.totalAmount))
                                    .font(.subheadline.weight(.bold))
                                    .monospacedDigit()
                            }
                            .padding(.vertical, 4)
                        }
                        .swipeActions(edge: .trailing) {
                            Button(role: .destructive) {
                                store.deleteSpecialList(id: list.id)
                            } label: {
                                Label("刪除", systemImage: "trash")
                            }
                        }
                    }
                }
            }
            .listStyle(.insetGrouped)
            .navigationTitle("年節與專項清單")
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) {
                    Button {
                        showCreateList = true
                    } label: {
                        Image(systemName: "plus")
                    }
                }
            }
            .sheet(isPresented: $showCreateList) {
                CreateSpecialListSheet(defaultROCYear: store.selectedROCYear) { newList in
                    store.upsertSpecialList(newList)
                }
            }
        }
    }
}

private struct SpecialListDetailView: View {
    @State var list: SpecialList
    let onUpdate: (SpecialList) -> Void
    let onPostToLedger: (Int) -> Void

    @State private var showAddItem = false
    @State private var postMonth: Int = 2
    @State private var showPostSheet = false

    var body: some View {
        List {
            Section {
                HStack {
                    VStack(alignment: .leading, spacing: 4) {
                        Text("清單總計").font(.caption).foregroundStyle(.secondary)
                        Text(Formatters.twd(list.totalAmount))
                            .font(.title2.weight(.bold))
                            .monospacedDigit()
                    }
                    Spacer()
                    if list.targetAmount > 0 {
                        VStack(alignment: .trailing, spacing: 4) {
                            Text("目標 \(Formatters.twd(list.targetAmount))").font(.caption).foregroundStyle(.secondary)
                            Text(list.shortfall < 0 ? "目前缺額 \(Formatters.twd(abs(list.shortfall)))" : "已補足額度")
                                .font(.subheadline.weight(.bold))
                                .foregroundStyle(list.shortfall < 0 ? Color(hex: "#E11D48") : Color(hex: "#059669"))
                        }
                    }
                }

                Button {
                    showPostSheet = true
                } label: {
                    Label("一鍵彙整寫入民國 \(list.rocYear) 年帳本", systemImage: "arrow.right.doc.on.clipboard")
                }
                .disabled(list.totalAmount <= 0)
            }

            Section("明細項目（\(list.items.count) 筆）") {
                ForEach($list.items) { $item in
                    HStack(spacing: 10) {
                        Button {
                            item.isCompleted.toggle()
                            onUpdate(list)
                        } label: {
                            Image(systemName: item.isCompleted ? "checkmark.circle.fill" : "circle")
                                .foregroundStyle(item.isCompleted ? Color(hex: "#059669") : .secondary)
                        }
                        .buttonStyle(.plain)

                        VStack(alignment: .leading, spacing: 2) {
                            Text(item.name)
                                .font(.body.weight(.semibold))
                                .strikethrough(item.isCompleted, color: .secondary)
                            HStack(spacing: 6) {
                                if !item.itemDetail.isEmpty {
                                    Text(item.itemDetail)
                                }
                                Text("數量 \(Int(item.quantity)) × \(Formatters.twd(item.unitPrice))")
                                if !item.note.isEmpty {
                                    Text("· \(item.note)")
                                }
                            }
                            .font(.caption)
                            .foregroundStyle(.secondary)
                        }
                        Spacer()
                        Text(Formatters.twd(item.subtotal))
                            .font(.subheadline.weight(.bold))
                            .monospacedDigit()
                    }
                }
                .onDelete { offsets in
                    list.items.remove(atOffsets: offsets)
                    onUpdate(list)
                }
            }
        }
        .navigationTitle(list.title)
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItem(placement: .topBarTrailing) {
                Button {
                    showAddItem = true
                } label: {
                    Image(systemName: "plus")
                }
            }
        }
        .sheet(isPresented: $showAddItem) {
            AddSpecialItemSheet(kind: list.kind) { newItem in
                list.items.append(newItem)
                onUpdate(list)
            }
        }
        .sheet(isPresented: $showPostSheet) {
            NavigationStack {
                Form {
                    Picker("寫入月份", selection: $postMonth) {
                        ForEach(1...12, id: \.self) { m in
                            Text("民國 \(list.rocYear) 年 \(m) 月").tag(m)
                        }
                    }
                    Section {
                        Text("將以「\(list.kind.defaultExpenseCategory.displayName)」分類新增 1 筆 \(Formatters.twd(list.totalAmount)) 支出紀錄。")
                            .font(.subheadline)
                            .foregroundStyle(.secondary)
                    }
                }
                .navigationTitle("寫入年度帳本")
                .navigationBarTitleDisplayMode(.inline)
                .toolbar {
                    ToolbarItem(placement: .cancellationAction) { Button("取消") { showPostSheet = false } }
                    ToolbarItem(placement: .confirmationAction) {
                        Button("確認寫入") {
                            onPostToLedger(postMonth)
                            showPostSheet = false
                        }
                    }
                }
            }
            .presentationDetents([.medium])
        }
    }
}

private struct CreateSpecialListSheet: View {
    @Environment(\.dismiss) private var dismiss
    let defaultROCYear: Int
    let onCreate: (SpecialList) -> Void

    @State private var kind: SpecialListKind = .redEnvelope
    @State private var title: String = ""
    @State private var targetAmount: Double = 0

    var body: some View {
        NavigationStack {
            Form {
                Picker("清單類型", selection: $kind) {
                    ForEach(SpecialListKind.allCases) { k in
                        Label(k.rawValue, systemImage: k.systemImage).tag(k)
                    }
                }
                TextField("清單名稱（如：\(defaultROCYear) 年度春節紅包）", text: $title)
                if kind == .voucherReimburse {
                    HStack {
                        Text("補憑證目標額度")
                        Spacer()
                        TextField("0", value: $targetAmount, format: .number)
                            .keyboardType(.decimalPad)
                            .multilineTextAlignment(.trailing)
                            .frame(width: 120)
                    }
                }
            }
            .navigationTitle("建立專項清單")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("取消") { dismiss() } }
                ToolbarItem(placement: .confirmationAction) {
                    Button("建立") {
                        let finalTitle = title.trimmingCharacters(in: .whitespaces).isEmpty
                            ? "\(defaultROCYear) \(kind.rawValue)"
                            : title.trimmingCharacters(in: .whitespaces)
                        onCreate(SpecialList(rocYear: defaultROCYear, title: finalTitle, kind: kind, targetAmount: targetAmount))
                        dismiss()
                    }
                }
            }
        }
    }
}

private struct AddSpecialItemSheet: View {
    @Environment(\.dismiss) private var dismiss
    let kind: SpecialListKind
    let onAdd: (SpecialListItem) -> Void

    @State private var name: String = ""
    @State private var detail: String = ""
    @State private var quantity: Double = 1
    @State private var unitPrice: Double = 0
    @State private var note: String = ""

    var body: some View {
        NavigationStack {
            Form {
                TextField(kind == .redEnvelope ? "對象姓名" : "項目／對象名稱", text: $name)
                if kind == .springGift {
                    TextField("品名（例如：堅果禮盒）", text: $detail)
                }
                HStack {
                    Text("數量")
                    Spacer()
                    TextField("1", value: $quantity, format: .number)
                        .keyboardType(.decimalPad)
                        .multilineTextAlignment(.trailing)
                        .frame(width: 90)
                }
                HStack {
                    Text("單價／金額")
                    Spacer()
                    TextField("0", value: $unitPrice, format: .number)
                        .keyboardType(.decimalPad)
                        .multilineTextAlignment(.trailing)
                        .frame(width: 110)
                }
                TextField("備註（選填）", text: $note)
            }
            .navigationTitle("新增項目")
            .navigationBarTitleDisplayMode(.inline)
            .keyboardDoneToolbar()
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("取消") { dismiss() } }
                ToolbarItem(placement: .confirmationAction) {
                    Button("加入") {
                        onAdd(SpecialListItem(name: name, itemDetail: detail, quantity: quantity, unitPrice: unitPrice, note: note))
                        dismiss()
                    }
                    .disabled(name.trimmingCharacters(in: .whitespaces).isEmpty || unitPrice <= 0)
                }
            }
        }
    }
}
