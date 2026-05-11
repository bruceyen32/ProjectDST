# ProjectDST 文件規範

## 文件類型選擇標準

### 使用 Markdown (.md)
適用於**計劃、設計思路、操作指南、技術文檔**等具有**敘述性**與**邏輯流**的內容。

**範例**：
- 敵人實裝計劃 → `.md`
- 代碼修改清單 → `.md`
- 戰鬥系統設計文檔 → `.md`
- 規範與準則 → `.md`

**優勢**：
- 便於版本控制與 diff 檢查
- 支援標題層級、程式碼塊、表格等豐富格式
- 易於在 GitHub/文件瀏覽中閱讀

---

### 使用 CSV (.csv)
適用於**數據清單、映射表、未來會大量新增設計的數據集**。

**範例**：
- 敵人實裝映射表（新敵人 ID 對應舊敵人）→ `.csv`
- 敵人機制清單（REL 與敵人對應）→ `.csv`
- 技能列表（數百招技能的定義） → `.csv`
- Roguelite 節點配置（11+ 節點設定）→ `.csv`

**優勢**：
- 易於程式碼讀取與資料庫匯入
- 結構化與可視化查詢
- 支援自動化工具處理

---

### 使用 JSON (.json)
適用於**嵌套結構、動態數據、外部系統整合**。

**範例**：
- 複雜的技能組合配置 → `.json`
- 遺物詞綴系統的聯動關係 → `.json`
- API 或外部工具的配置 → `.json`

---

## 判斷流程圖

```
文件是計劃或文檔？
├─ YES → 用 .md
└─ NO  → 是資料映射或大量新增的數據？
         ├─ YES → 用 .csv
         └─ NO  → 是嵌套或複雜結構？
                  ├─ YES → 用 .json
                  └─ NO  → 根據場景選擇（通常 .md）
```

---

## 實踐示例

### ❌ 不推薦：計劃用 CSV
```csv
優先級,任務,工時,難度
P0,擴展CSV欄位,1小時,低
P1,轉移舊敵人,3小時,低
```
→ 應改為 `.md`，更易閱讀與編輯

### ✅ 推薦：映射表用 CSV
```csv
敵人ID,家族,對應ENM,核心考題
enemy_warrior,壓迫型,ENM-001,REL-001
enemy_goblin_shieldbearer,防禦型,ENM-004,REL-005
```
→ 清晰的數據結構，易於程式碼查詢

### ✅ 推薦：計劃用 Markdown
```markdown
## Phase 1：CSV 擴展與舊敵人轉用

### P0 準備工作
- 確認 UnitDataCsvLoader 可讀取新欄位
- 向 unit_data.csv 新增欄位
```
→ 層級分明，敘述邏輯清晰

---

## 已調整的文件

| 原檔案 | 新檔案 | 原因 |
|--------|--------|------|
| 23-enemy-implementation-plan.csv | 23-enemy-implementation-plan.md | 計劃內容應用 .md |
| 24-implementation-code-changes.csv | 24-implementation-code-changes.md | 代碼修改指南應用 .md |
| 22-enemy-implementation-mapping.csv | 保留 | 敵人映射表適合 CSV 結構 |

---

## 總結

- **計劃 / 流程 / 文檔** → `.md`
- **映射 / 清單 / 大數據** → `.csv`
- **複雜結構 / 嵌套** → `.json`

此規範自即日起適用於 ProjectDST GDD 與相關文件更新。
