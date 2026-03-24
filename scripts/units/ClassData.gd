## ClassData.gd — 職業資料資源（對應 GDD 4.2）
## 描述一個基礎職業的定位、核心屬性傾向與基礎技能庫。
## 數值與技能分配由 ClassDataLoader 從 class_data.csv 填入；
## 此 Resource 負責儲存非數值的身份資訊。

class_name ClassData
extends Resource

## 決定該職業的屬性傾向與可裝備門檻（GDD 4.1）
enum PrimaryStat {
	STR,   # 力量 — 重甲、位移、物理抗打
	DEX,   # 敏捷 — 輕甲、機動、AP 經濟
	INT,   # 智力 — 法袍、元素地表、異常狀態
}

# ── 基本識別 ──────────────────────────────────────────────────
@export var class_id: String = ""
@export var fallback_name: String = ""   # 本地化未就緒時顯示的備用名稱
@export var display_name_key: String = ""
@export var description_key: String = ""

# ── 屬性傾向 ──────────────────────────────────────────────────
@export var primary_stat: PrimaryStat = PrimaryStat.STR

# ── 視覺資源 ──────────────────────────────────────────────────
@export var icon: Texture2D

# ── 技能庫（由 ClassDataLoader 从 CSV 填入） ───────────────────
## 此職業起始擁有的技能；亦作為技能變體/裝備覆寫的基底。
@export var base_skills: Array = []   # Array[SkillData]

func get_display_name() -> String:
	return GameText.text(display_name_key, fallback_name)
