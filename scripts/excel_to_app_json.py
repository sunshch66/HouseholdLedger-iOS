#!/usr/bin/env python3
"""
Zero-dependency converter: 家用記帳 .xlsm -> HouseholdLedger iOS App JSON backup.

Usage:
    python scripts/excel_to_app_json.py "path/to/家用記帳-1151109.xlsm" "output_backup.json"

Then transfer output_backup.json to iPhone (AirDrop / iCloud Drive / Files app),
open「家庭理財記帳」-> 設定 ->「覆蓋還原 JSON（含 Excel 轉檔匯入）」即可一鍵匯入全部資料。
"""

import datetime
import json
import re
import sys
import uuid
import xml.etree.ElementTree as ET
import zipfile

NS = {
    "main": "http://schemas.openxmlformats.org/spreadsheetml/2006/main",
    "r": "http://schemas.openxmlformats.org/officeDocument/2006/relationships",
}

VALID_CATEGORIES = {
    "房貸", "生活費", "稅費", "保險", "教育", "旅遊活動", "年節", "還款", "其他"
}

EXCEL_EPOCH = datetime.datetime(1899, 12, 30, tzinfo=datetime.timezone.utc)


def excel_serial_to_iso(val, fallback_roc_year=115, fallback_month=1):
    if val is None or val == "":
        dt = datetime.datetime(fallback_roc_year + 1911, max(1, min(12, fallback_month)), 15, tzinfo=datetime.timezone.utc)
        return dt.strftime("%Y-%m-%dT00:00:00Z")
    s = str(val).strip()
    # Try YYYY-M-D or YYYY/M/D
    m = re.match(r"^(\d{4})[-/](\d{1,2})[-/](\d{1,2})$", s)
    if m:
        y, mo, d = int(m.group(1)), int(m.group(2)), int(m.group(3))
        try:
            return datetime.datetime(y, mo, d, tzinfo=datetime.timezone.utc).strftime("%Y-%m-%dT00:00:00Z")
        except ValueError:
            pass
    # Try ROC YY-MM-DD (e.g., 112-01-19 or 86-02-05)
    m_roc = re.match(r"^(\d{2,3})-(\d{1,2})?-?(\d{1,2})?$", s)
    if m_roc:
        y = int(m_roc.group(1)) + 1911
        mo = int(m_roc.group(2)) if m_roc.group(2) else 2
        d = int(m_roc.group(3)) if m_roc.group(3) else 1
        try:
            return datetime.datetime(y, max(1, min(12, mo)), max(1, min(28, d)), tzinfo=datetime.timezone.utc).strftime("%Y-%m-%dT00:00:00Z")
        except ValueError:
            pass
    # Try Excel serial float
    try:
        serial = float(s)
        if 20000 <= serial <= 70000:
            dt = EXCEL_EPOCH + datetime.timedelta(days=serial)
            return dt.strftime("%Y-%m-%dT00:00:00Z")
    except ValueError:
        pass
    dt = datetime.datetime(fallback_roc_year + 1911, max(1, min(12, fallback_month)), 15, tzinfo=datetime.timezone.utc)
    return dt.strftime("%Y-%m-%dT00:00:00Z")


def to_float(val, default=0.0):
    if val is None or val == "":
        return default
    try:
        return float(str(val).replace(",", "").strip())
    except ValueError:
        return default


def col_letter(cell_ref):
    return "".join(ch for ch in cell_ref if ch.isalpha())


def load_workbook_sheets(xlsm_path):
    sheets = {}
    with zipfile.ZipFile(xlsm_path, "r") as z:
        strings = []
        if "xl/sharedStrings.xml" in z.namelist():
            root = ET.fromstring(z.read("xl/sharedStrings.xml"))
            for si in root.findall("main:si", NS):
                strings.append("".join(t.text or "" for t in si.findall(".//main:t", NS)))

        wb = ET.fromstring(z.read("xl/workbook.xml"))
        rels = ET.fromstring(z.read("xl/_rels/workbook.xml.rels"))
        rel_map = {r.attrib["Id"]: r.attrib["Target"] for r in rels}

        for sh in wb.findall(".//main:sheet", NS):
            name = sh.attrib["name"].strip()
            rid = sh.attrib["{http://schemas.openxmlformats.org/officeDocument/2006/relationships}id"]
            target = "xl/" + rel_map[rid].lstrip("/")
            if target.startswith("xl/xl/"):
                target = target[3:]
            if target not in z.namelist():
                continue
            sroot = ET.fromstring(z.read(target))
            rows_dict = {}
            for row in sroot.findall(".//main:sheetData/main:row", NS):
                ridx = int(row.attrib["r"])
                rvals = {}
                for c in row.findall("main:c", NS):
                    ref = c.attrib.get("r", "")
                    col = col_letter(ref)
                    ctype = c.attrib.get("t")
                    v_el = c.find("main:v", NS)
                    is_el = c.find("main:is", NS)
                    val = None
                    if ctype == "s" and v_el is not None and v_el.text is not None:
                        idx = int(v_el.text)
                        val = strings[idx] if 0 <= idx < len(strings) else ""
                    elif ctype == "inlineStr" and is_el is not None:
                        val = "".join(t.text or "" for t in is_el.findall(".//main:t", NS))
                    elif v_el is not None and v_el.text is not None:
                        val = v_el.text
                    if val is not None and str(val).strip() != "":
                        rvals[col] = val
                if rvals:
                    rows_dict[ridx] = rvals
            sheets[name] = rows_dict
    return sheets


def infer_expense_category(title, raw_cat=None):
    if raw_cat and str(raw_cat).strip() in VALID_CATEGORIES:
        return str(raw_cat).strip()
    t = str(title or "")
    if "房貸" in t:
        return "房貸"
    if "生活費" in t or "零花" in t:
        return "生活費"
    if "稅" in t or "保費" in t:
        return "稅費"
    if "保險" in t:
        return "保險"
    if "學" in t or "書" in t or "住宿費" in t:
        return "教育"
    if "旅遊" in t or "日本" in t or "尾牙" in t or "球" in t:
        return "旅遊活動"
    if "過年" in t or "春節" in t or "紅包" in t:
        return "年節"
    if "還" in t:
        return "還款"
    return "其他"


def parse_annual_sheet(rows_dict, roc_year):
    entries = []
    current_month = 1
    for ridx in sorted(rows_dict.keys()):
        if ridx < 4:
            continue
        r = rows_dict[ridx]
        col_a = str(r.get("A", "")).strip()
        col_b = str(r.get("B", "")).strip()
        col_c = str(r.get("C", "")).strip()

        m_a = re.match(r"^(\d{1,2})\s*月$", col_a)
        if m_a:
            current_month = int(m_a.group(1))
        m_b = re.match(r"^(\d{1,2})\s*月$", col_b)
        if m_b:
            # Subtotal row (e.g., B12 = "1月", C12 = "小計")
            current_month = min(12, int(m_b.group(1)) + 1)
            continue

        if not col_c or "小計" in col_c or "合計" in col_c or "總計" in col_c:
            continue
        # Only parse numbered rows (B is numeric like 1, 2, 1.1)
        if not re.match(r"^\d+(\.\d+)?$", col_b):
            continue

        inc = to_float(r.get("D"))
        exp = to_float(r.get("E"))
        div = to_float(r.get("G")) if roc_year >= 116 else 0.0
        inv = to_float(r.get("H")) if roc_year >= 116 else 0.0
        raw_cat = r.get("K")
        date_raw = r.get("J") if roc_year >= 116 else r.get("I")
        note = str(r.get("I", "")).strip() if roc_year >= 116 else ""
        iso_date = excel_serial_to_iso(date_raw, roc_year, current_month)

        def push(kind, amount):
            if amount <= 0:
                return
            entries.append({
                "id": str(uuid.uuid4()).upper(),
                "rocYear": roc_year,
                "month": current_month,
                "date": iso_date,
                "title": col_c,
                "kind": kind,
                "amount": round(amount),
                "category": infer_expense_category(col_c, raw_cat) if kind == "expense" else "其他",
                "note": note,
                "isEstimate": roc_year >= 116,
            })

        push("income", inc)
        push("expense", exp)
        push("dividend", div)
        push("investment", inv)
    return entries


def parse_assumptions_116(rows_dict, roc_year=116):
    def get_o(r):
        return to_float(rows_dict.get(r, {}).get("O"))

    return {
        "rocYear": roc_year,
        "openingCashBalance": round(get_o(12)),
        "monthlySalary": round(to_float(rows_dict.get(5, {}).get("D"), 70000)),
        "salaryRaiseFromFeb": round(get_o(6)),
        "monthlyRentalIncome": round(get_o(5)),
        "monthlyMortgageTotal": round(get_o(4)),
        "monthlyLivingBudget": round(get_o(15)),
        "memberAllowanceA": round(get_o(16)),
        "memberAllowanceB": round(get_o(17)),
        "memberALabel": str(rows_dict.get(16, {}).get("N", "成員 A 生活費")),
        "memberBLabel": str(rows_dict.get(17, {}).get("N", "成員 B 生活費")),
    }


def parse_allowances(rows_dict, roc_year=115):
    result = []
    for ridx in range(5, 17):
        r = rows_dict.get(ridx, {})
        m = int(to_float(r.get("B"), ridx - 4))
        if not (1 <= m <= 12):
            continue
        cash = round(to_float(r.get("D")))
        card = round(to_float(r.get("E")))
        note = str(r.get("I", "")).strip()
        result.append({
            "rocYear": roc_year,
            "month": m,
            "cashAmount": cash,
            "cardAmount": card,
            "note": note,
        })
    return result


def parse_loan_sheet(rows_dict, title, bank_name):
    def get_l(r):
        return to_float(rows_dict.get(r, {}).get("L"))

    principal = round(get_l(7))
    total_months = int(get_l(13) or 360)

    prepayments = []
    rate_history = []
    last_period = 0
    last_rate = None

    for ridx, r in sorted(rows_dict.items()):
        if ridx < 6:
            continue
        b_raw = str(r.get("B", "")).strip()
        is_period_row = bool(re.match(r"^\d+$", b_raw))
        if is_period_row:
            p = int(b_raw)
            if 1 <= p <= total_months:
                last_period = p
                rate_val = to_float(r.get("C"), 0.0)
                if rate_val > 0 and (last_rate is None or abs(rate_val - last_rate) > 1e-6):
                    rate_history.append({
                        "id": str(uuid.uuid4()).upper(),
                        "fromPeriod": p,
                        "annualRate": round(rate_val, 6),
                    })
                    last_rate = rate_val

        # Stop before summary rows after final period (e.g., R376/R377 summary sums)
        extra = to_float(r.get("H"))
        if extra > 0 and 1 <= last_period <= total_months and extra < principal * 0.55:
            # Skip summary totals at the very end when there's no date AND period is already at total_months
            if last_period >= total_months and not r.get("D"):
                continue
            note_text = str(r.get("J", "")).strip()
            if not note_text and isinstance(r.get("I"), str) and not r.get("I").replace(".", "", 1).isdigit():
                note_text = r.get("I").strip()
            prepayments.append({
                "id": str(uuid.uuid4()).upper(),
                "periodNumber": max(1, last_period),
                "amount": round(extra),
                "note": note_text or "提前還本",
            })

    actual_rate = get_l(21) or (rate_history[-1]["annualRate"] if rate_history else get_l(12))

    return {
        "id": str(uuid.uuid4()).upper(),
        "name": title,
        "bankName": bank_name,
        "principal": principal,
        "originationFee": round(get_l(8)),
        "year1Rate": get_l(9) or actual_rate or 0.02,
        "year2Rate": get_l(10) or get_l(9) or actual_rate or 0.02,
        "year3PlusRate": round(actual_rate, 6) if actual_rate else (get_l(12) or 0.022),
        "totalMonths": total_months,
        "graceMonths": int(get_l(15) or 0),
        "startDate": excel_serial_to_iso(rows_dict.get(16, {}).get("L"), 113, 1),
        "passbookBalance": round(to_float(rows_dict.get(3, {}).get("F"))),
        "pendingTransfer": round(to_float(rows_dict.get(3, {}).get("G")) + to_float(rows_dict.get(3, {}).get("H"))),
        "extraPrepayments": prepayments,
        "rateHistory": rate_history,
        "note": str(rows_dict.get(2, {}).get("D", "")).strip(),
    }


def parse_etf_sheet(rows_dict, owner_label="ETF 帳戶"):
    r5 = rows_dict.get(5, {})
    ticker = str(r5.get("C", "")).strip()
    if not ticker:
        return []
    divs = []
    for ridx in sorted(rows_dict.keys()):
        if ridx < 6:
            continue
        r = rows_dict[ridx]
        amt = to_float(r.get("K"))
        if amt <= 0:
            continue
        note = str(r.get("O", "")).strip()
        divs.append({
            "id": str(uuid.uuid4()).upper(),
            "date": excel_serial_to_iso(r.get("L"), 114, 1),
            "shares": to_float(r.get("E"), to_float(r5.get("E"))),
            "dividendPerShare": to_float(r.get("F")),
            "actualAmount": round(amt),
            "isEstimate": "預估" in note,
            "note": note,
        })

    return [{
        "id": str(uuid.uuid4()).upper(),
        "ticker": ticker,
        "name": str(r5.get("D", ticker)).strip(),
        "ownerLabel": owner_label,
        "shares": to_float(r5.get("E")),
        "averageCost": to_float(r5.get("F")),
        "totalCost": round(to_float(r5.get("G"))),
        "currentPrice": to_float(r5.get("I")),
        "breakEvenPrice": to_float(r5.get("H")),
        "purchaseDate": excel_serial_to_iso(r5.get("L"), 114, 1),
        "dividends": divs,
        "note": str(r5.get("O", "")).strip(),
    }]


def parse_special_list(rows_dict, title, kind, roc_year, name_col="C", detail_col=None, qty_col=None, price_col="D", note_col="E"):
    items = []
    for ridx in sorted(rows_dict.keys()):
        if ridx < 5:
            continue
        r = rows_dict[ridx]
        name = str(r.get(name_col, "")).strip()
        if not name or "總計" in name or "合計" in name:
            continue
        qty = to_float(r.get(qty_col), 1.0) if qty_col else 1.0
        price = to_float(r.get(price_col), 0.0)
        if price <= 0 and not name:
            continue
        items.append({
            "id": str(uuid.uuid4()).upper(),
            "name": name,
            "itemDetail": str(r.get(detail_col, "")).strip() if detail_col else "",
            "quantity": qty if qty > 0 else 1.0,
            "unitPrice": round(price),
            "isCompleted": price > 0,
            "note": str(r.get(note_col, "")).strip(),
        })
    return {
        "id": str(uuid.uuid4()).upper(),
        "rocYear": roc_year,
        "title": title,
        "kind": kind,
        "targetAmount": 0,
        "items": items,
    }


def parse_bonus_history(rows_dict):
    records = []
    for ridx in sorted(rows_dict.keys()):
        if ridx < 5:
            continue
        r = rows_dict[ridx]
        b = str(r.get("B", "")).strip()
        if "小計" in b or "合計" in b:
            continue
        gross = to_float(r.get("D"))
        if gross <= 0:
            continue
        date_raw = r.get("C")
        iso = excel_serial_to_iso(date_raw, 115, 2)
        greg_year = int(iso[:4])
        records.append({
            "id": str(uuid.uuid4()).upper(),
            "rocYear": greg_year - 1911,
            "date": iso,
            "grossAmount": round(gross),
            "withholdingRate": 0.05,
            "note": str(r.get("G", "")).strip(),
        })
    return records


def parse_tax_116(rows_dict):
    def get_d(r): return to_float(rows_dict.get(r, {}).get("D"))
    def get_f(r): return to_float(rows_dict.get(r, {}).get("F"))
    def get_g(r): return to_float(rows_dict.get(r, {}).get("G"))

    return {
        "rocYear": 116,
        "yearEndBonusIncome": round(get_d(5)),
        "annualMonthlySalary": round(get_d(6)),
        "unusedLeaveBonus": round(get_d(7)),
        "interestIncome": round(get_d(8) + get_d(9)),
        "rentalNetIncome": round(get_d(10)),
        "businessIncome": round(get_d(11)),
        "dividendSeparateIncome": round(get_f(16)),
        "exemptionCount": 4,
        "exemptionPerPerson": round(get_f(5) or 101000),
        "salarySpecialDeduction": round(abs(get_d(12)) or 227000),
        "standardDeductionMarried": round(get_f(19) or 272000),
        "insuranceDeduction": round(get_f(9)),
        "healthInsuranceDeduction": round(get_f(10)),
        "medicalDeduction": round(get_f(11)),
        "rawMortgageInterest": round(get_g(12) or get_f(12)),
        "withheldBonusTaxRate": 0.05,
        "properties": [
            {"id": str(uuid.uuid4()).upper(), "label": "住家（自住持分1）", "usageType": "自住", "assessedValue": round(to_float(rows_dict.get(26, {}).get("C"))), "taxRatePercent": to_float(rows_dict.get(27, {}).get("C"), 1.2), "ownershipShare": 0.5},
            {"id": str(uuid.uuid4()).upper(), "label": "非住家營業（持分1）", "usageType": "營業", "assessedValue": round(to_float(rows_dict.get(26, {}).get("E"))), "taxRatePercent": to_float(rows_dict.get(27, {}).get("E"), 3.0), "ownershipShare": 0.5},
            {"id": str(uuid.uuid4()).upper(), "label": "住家（自住持分2）", "usageType": "自住", "assessedValue": round(to_float(rows_dict.get(31, {}).get("C"))), "taxRatePercent": to_float(rows_dict.get(32, {}).get("C"), 1.2), "ownershipShare": 0.5},
            {"id": str(uuid.uuid4()).upper(), "label": "非住家營業（持分2）", "usageType": "營業", "assessedValue": round(to_float(rows_dict.get(31, {}).get("E"))), "taxRatePercent": to_float(rows_dict.get(32, {}).get("E"), 3.0), "ownershipShare": 0.5},
            {"id": str(uuid.uuid4()).upper(), "label": "營業店面", "usageType": "營業", "assessedValue": round(to_float(rows_dict.get(36, {}).get("E"))), "taxRatePercent": to_float(rows_dict.get(37, {}).get("E"), 3.0), "ownershipShare": 1.0},
            {"id": str(uuid.uuid4()).upper(), "label": "非自住住宅", "usageType": "非自住", "assessedValue": round(to_float(rows_dict.get(41, {}).get("D"))), "taxRatePercent": to_float(rows_dict.get(42, {}).get("D"), 1.2), "ownershipShare": 1.0},
        ],
        "landParcels": [
            {
                "id": str(uuid.uuid4()).upper(),
                "ownerLabel": "Brian",
                "usageType": "一般土地",
                "areaSquareMeters": round(to_float(rows_dict.get(48, {}).get("C")), 2),
                "assessedLandValue": round(to_float(rows_dict.get(49, {}).get("C"))),
                "taxRatePercent": to_float(rows_dict.get(50, {}).get("C"), 1.0),
                "note": str(rows_dict.get(52, {}).get("C", "")).strip(),
            },
            {
                "id": str(uuid.uuid4()).upper(),
                "ownerLabel": "Brian",
                "usageType": "自用住宅用地",
                "areaSquareMeters": round(to_float(rows_dict.get(48, {}).get("D")), 2),
                "assessedLandValue": round(to_float(rows_dict.get(49, {}).get("D"))),
                "taxRatePercent": to_float(rows_dict.get(50, {}).get("D"), 0.2),
                "note": str(rows_dict.get(52, {}).get("C", "")).strip(),
            },
            {
                "id": str(uuid.uuid4()).upper(),
                "ownerLabel": "Jany",
                "usageType": "自用住宅用地",
                "areaSquareMeters": round(to_float(rows_dict.get(55, {}).get("D")), 2),
                "assessedLandValue": round(to_float(rows_dict.get(56, {}).get("D"))),
                "taxRatePercent": to_float(rows_dict.get(57, {}).get("D"), 0.2),
                "note": str(rows_dict.get(59, {}).get("C", "")).strip(),
            },
        ],
    }


def parse_retirement(rows_dict):
    r3 = rows_dict.get(3, {})
    r6 = rows_dict.get(6, {})
    return {
        "birthDate": excel_serial_to_iso(r3.get("C"), 60, 6),
        "laborInsuranceStartDate": excel_serial_to_iso(r3.get("H"), 86, 11),
        "newSystemStartDate": excel_serial_to_iso(r3.get("P"), 94, 7),
        "selfContributionStartDate": excel_serial_to_iso(r3.get("T"), 113, 3),
        "insuranceBreakMonths": int(to_float(r3.get("J"), 0)),
        "insuredSalary": round(to_float(r6.get("D"), 45800)),
        "currentMonthlySalary": round(to_float(r6.get("E"), 74700)),
        "contributionWage": round(to_float(r6.get("F"), 150000)),
        "employerContributionRate": 0.06,
        "selfContributionRate": 0.06,
        "existingEmployerPrincipal": round(to_float(r6.get("M"), 1409562)),
        "existingSelfPrincipal": round(to_float(r6.get("N"), 189000)),
        "existingEmployerReturn": round(to_float(r6.get("Q"), 1195973)),
        "existingSelfReturn": round(to_float(r6.get("P"), 26018)),
        "expectedAnnualReturnRate": to_float(rows_dict.get(2, {}).get("Q"), 0.0585),
        "targetRetirementAge": 65,
        "annualSalaryGrowth": 2000,
    }


def convert_workbook(xlsm_path):
    sheets = load_workbook_sheets(xlsm_path)
    entries = []
    if "115" in sheets:
        entries.extend(parse_annual_sheet(sheets["115"], 115))
    if "116" in sheets:
        entries.extend(parse_annual_sheet(sheets["116"], 116))

    assumptions = []
    if "116" in sheets:
        assumptions.append(parse_assumptions_116(sheets["116"], 116))
    assumptions.append({
        "rocYear": 115,
        "openingCashBalance": 0,
        "monthlySalary": 67028,
        "salaryRaiseFromFeb": 0,
        "monthlyRentalIncome": 28000,
        "monthlyMortgageTotal": 79188,
        "monthlyLivingBudget": 45000,
        "memberAllowanceA": 12000,
        "memberAllowanceB": 0,
        "memberALabel": "成員 A 生活費",
        "memberBLabel": "成員 B 生活費",
    })

    allowances = parse_allowances(sheets.get("115年每月零花", {}), 115)

    loans = []
    if "貸款明細" in sheets:
        loans.append(parse_loan_sheet(sheets["貸款明細"], "主房屋貸款", "貸款銀行"))
    if "三信增貸" in sheets:
        loans.append(parse_loan_sheet(sheets["三信增貸"], "三信增貸", "三信商業銀行"))

    etfs = []
    if "ETF_Mandy" in sheets:
        etfs.extend(parse_etf_sheet(sheets["ETF_Mandy"], "ETF_Mandy"))
    if "116" in sheets:
        s116 = sheets["116"]
        lots_981 = to_float(s116.get(7, {}).get("O"), 0)
        div_981 = to_float(s116.get(8, {}).get("O"), 0.63)
        price_981 = to_float(s116.get(9, {}).get("O"), 27.49)
        if lots_981 > 0:
            shares_981 = lots_981 * 1000
            etfs.append({
                "id": str(uuid.uuid4()).upper(),
                "ticker": "00981A",
                "name": "主動統一台股增長 (116主力)",
                "ownerLabel": "家庭主力帳戶",
                "shares": shares_981,
                "averageCost": price_981,
                "totalCost": round(shares_981 * price_981),
                "currentPrice": price_981,
                "breakEvenPrice": price_981,
                "purchaseDate": "2026-01-01T00:00:00Z",
                "dividends": [
                    {"id": str(uuid.uuid4()).upper(), "date": "2027-01-13T00:00:00Z", "shares": shares_981, "dividendPerShare": div_981, "actualAmount": round(shares_981 * div_981), "isEstimate": True, "note": "116 Q1 預估季配"},
                ],
                "note": f"116 假設參數：持有 {int(lots_981)} 張、每股季配 {div_981}、加碼買價 {price_981}",
            })
        lots_830 = to_float(s116.get(10, {}).get("O"), 0)
        div_830 = to_float(s116.get(11, {}).get("O"), 1.5)
        if lots_830 > 0:
            shares_830 = lots_830 * 1000
            etfs.append({
                "id": str(uuid.uuid4()).upper(),
                "ticker": "00830",
                "name": "國泰費城半導體",
                "ownerLabel": "家庭主力帳戶",
                "shares": shares_830,
                "averageCost": 45.0,
                "totalCost": round(shares_830 * 45.0),
                "currentPrice": 45.0,
                "breakEvenPrice": 45.0,
                "purchaseDate": "2026-01-01T00:00:00Z",
                "dividends": [
                    {"id": str(uuid.uuid4()).upper(), "date": "2027-02-16T00:00:00Z", "shares": shares_830, "dividendPerShare": div_830, "actualAmount": round(shares_830 * div_830), "isEstimate": True, "note": "116 年度預估配息"},
                ],
                "note": f"116 假設參數：持有 {int(lots_830)} 張、每股配息 {div_830}（均價可於 App 內修改）",
            })

    special_lists = []
    if "115過年紅包" in sheets:
        special_lists.append(parse_special_list(sheets["115過年紅包"], "115年度春節紅包", "過年紅包", 115, name_col="C", price_col="D", note_col="E"))
    if "115 春節送禮" in sheets:
        special_lists.append(parse_special_list(sheets["115 春節送禮"], "115年度春節送禮", "春節送禮", 115, name_col="C", detail_col="D", qty_col="E", price_col="F", note_col="G"))
    if "115過年支出" in sheets:
        special_lists.append(parse_special_list(sheets["115過年支出"], "115過年支出", "過年支出", 115, name_col="C", qty_col="D", price_col="E", note_col="G"))
    if "116補憑證" in sheets:
        voucher_list = parse_special_list(sheets["116補憑證"], "116補憑證一覽表", "補憑證清單", 116, name_col="C", qty_col="D", price_col="E", note_col="G")
        # Extract target shortfall from R9 (E9 = -16219, G9 = 目前缺額)
        shortfall = to_float(sheets["116補憑證"].get(9, {}).get("E"), 0)
        if shortfall < 0:
            items_sum = sum(i["quantity"] * i["unitPrice"] for i in voucher_list["items"])
            voucher_list["targetAmount"] = round(items_sum + abs(shortfall))
        special_lists.append(voucher_list)

    tax_sheet = sheets.get("116繳稅預估") or sheets.get("115繳稅預估") or {}
    tax_estimate = parse_tax_116(tax_sheet)
    bonuses = parse_bonus_history(sheets.get("年終獎金統計表", {}))
    retirement = parse_retirement(sheets.get("勞工退休金", {}))

    return {
        "version": 1,
        "exportedAt": datetime.datetime.now(datetime.timezone.utc).strftime("%Y-%m-%dT%H:%M:%SZ"),
        "selectedROCYear": 115 if "115" in sheets else 116,
        "entries": entries,
        "assumptions": assumptions,
        "allowances": allowances,
        "loans": loans,
        "etfs": etfs,
        "specialLists": special_lists,
        "taxEstimate": tax_estimate,
        "bonusHistory": bonuses,
        "retirementPlan": retirement,
    }


def main():
    if len(sys.argv) < 3:
        print("Usage: python scripts/excel_to_app_json.py <input.xlsm> <output.json>")
        sys.exit(1)
    src, dst = sys.argv[1], sys.argv[2]
    snapshot = convert_workbook(src)
    with open(dst, "w", encoding="utf-8") as f:
        json.dump(snapshot, f, ensure_ascii=False, indent=2)
    print(
        f"Converted successfully -> {dst}\n"
        f"  Entries: {len(snapshot['entries'])}\n"
        f"  Allowances: {len(snapshot['allowances'])}\n"
        f"  Loans: {len(snapshot['loans'])}\n"
        f"  ETFs: {len(snapshot['etfs'])}\n"
        f"  Special Lists: {len(snapshot['specialLists'])}\n"
        f"  Bonus History: {len(snapshot['bonusHistory'])}"
    )


if __name__ == "__main__":
    main()
