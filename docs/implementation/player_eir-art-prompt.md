# player_eir 美術生成 Prompt

請將以下內容複製給你的圖像生成 AI（Midjourney / DALL·E 3 / Stable Diffusion 等）。  
目標：為 **2D 斜向六角格戰棋遊戲** 產生角色 `player_eir`（戰士主角）的 **battle sprite** 與 **UI icon**。

---

## 角色設定

- **名字**：艾爾（Eir）
- **職業**：戰士（Warrior）——空間與碰撞的支配者
- **定位**：物理坦度、強制位移、封鎖前排
- **剪影重點**：厚重上半身、盾牌或重武、穩固站姿
- **風格**：2D 手繪／像素皆可；清晰剪影優先，避免依賴 1px 細線
- **配色建議**：冷色系描邊（玩家方），主色可選深藍／鐵灰／暗紅；高對比易讀

---

## A. Battle Sprite（戰場單位）

### 技術規格

| 項目 | 要求 |
|------|------|
| 視角 | **斜 3/4（isometric）**，與扁平 pointy-top hex 一致 |
| 畫布 | **96×96 px**（單幀）；透明背景 PNG |
| 錨點 | **腳底中心**（底部邊緣向上約 2–4 px） |
| 顯示高度 | 身體主體約 **36–48 px**；武器可略出格但不遮鄰格腳底 |
| 面向 | **六向**（對應 hex DIRS）：E, SE, SW, W, NW, NE |
| 動畫 | 先產 **idle** 靜態即可；若 AI 支援多幀，可加 2–4 幀呼吸循環 |
| 陰影 | 獨立橢圓 shadow 或畫進 sprite 底部（可分離更好） |
| 匯出格式 | PNG，Straight alpha；Filter Off（若像素風） |

### 六向排列方式（二擇一）

**方案 1：單一 spritesheet**

- 橫向 6 幀 × 縱向 1 行 = **576×96 px**
- 順序：E → SE → SW → W → NW → NE
- 檔名：`player_eir_battle_idle_6dir.png`

**方案 2：六張獨立 PNG**

- 每張 96×96 px
- 檔名：
  - `player_eir_battle_idle_e.png`
  - `player_eir_battle_idle_se.png`
  - `player_eir_battle_idle_sw.png`
  - `player_eir_battle_idle_w.png`
  - `player_eir_battle_idle_nw.png`
  - `player_eir_battle_idle_ne.png`

> 若 AI 無法精確控制六向角度，可先產 **三向**（E, SE, NE）+ 程式 flip_h 湊六向；但請在 prompt 中明確要求「至少三個不同角度」。

### Prompt 範例（英文，適合多數 AI）

```
A 2D isometric character sprite for a tactical hex-grid SLG game.
Character: male warrior named Eir, heavy upper body, carrying a large shield and one-handed sword.
Style: clean hand-drawn or pixel art, strong silhouette, high contrast, no fine 1px lines.
View: 3/4 isometric perspective matching flat pointy-top hexagons.
Canvas: 96x96 pixels per frame, transparent background, anchor at bottom center (feet).
Body height approximately 36-48 pixels; weapon may extend slightly beyond canvas but must not obscure adjacent unit foot positions.
Include six facing directions: East, Southeast, Southwest, West, Northwest, Northeast.
Add a subtle elliptical shadow under the feet (can be separate layer).
Color palette: cool-tone outline (blue team), main colors dark blue / iron gray / deep red.
Output as PNG with straight alpha. No text, no UI elements, no background scenery.
```

若使用 Midjourney，可追加：

```
--no text, watermark, ui, background --style raw --v 6
```

---

## B. UI Icon（小頭像）

### 技術規格

| 項目 | 要求 |
|------|------|
| 尺寸 | **64×64 px** |
| 內容 | 胸像或半身簡化版，保留盾牌／重武辨識度 |
| 背景 | 透明 PNG 或純色圓形底（交給 UI 裁切亦可） |
| 風格 | 與 battle sprite 一致；縮小到 32px 仍可辨職業 |
| 檔名 | `player_eir_icon.png`

### Prompt 範例

```
A 2D UI icon (64x64 pixels) of a warrior character named Eir.
Show bust or simplified half-body, clearly holding a shield and sword.
Style matches isometric tactical game: clean silhouette, high contrast, no fine details lost at small size.
Transparent background PNG. No text, no border, no UI chrome.
Color: cool-tone outline, dark blue / iron gray theme.
Readable even when scaled down to 32x32 pixels.
```

---

## C. Portrait（可選，後續補）

若同時想產 portrait（戰鬥左欄／對話用）：

| 項目 | 要求 |
|------|------|
| 尺寸 | **256×256** 或 **256×320** |
| 內容 | 半身胸像，表情 neutral |
| 檔名 | `player_eir_portrait.png`

Prompt 可參考 battle sprite，改為「portrait bust, 256x256, detailed face, neutral expression」。

---

## D. 交付檢查清單

生成後請確認：

- [ ] PNG 透明背景無白邊
- [ ] 腳底錨點對齊畫布底部中心
- [ ] 六向角度差異明顯（或至少三向 + 可 flip）
- [ ] 縮小到 32px 高仍可辨戰士剪影
- [ ] 檔名符合規範（見上）
- [ ] 無文字、水印、UI 框

---

## E. 放置路徑

生成完成後，將檔案放入：

```
assets/units/player_eir/battle/   ← battle sprite(s)
assets/units/player_eir/icon/     ← icon
assets/units/player_eir/portrait/ ← portrait（若有）
```

然後告訴我，我會接手接線到引擎並驗證顯示。
