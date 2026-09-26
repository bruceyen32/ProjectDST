# 主選單視覺 · 02

依 2026-09-10 世界觀調整：冒險為主旋律，哲學不安作為低音。以暖金日光、鼠尾草綠、石灰岩與浮空世界碎片呈現縫界塔，移除龍影與以死亡重生為主的宣傳文案。正式名稱尚未決定，主選單與文件統一暫用「Project DST」，中英文介面皆使用相同名稱。

- 主入口：進入塔底 → 固定 2D 塔底前庭，與同伴歇腳並整備。
- 次入口：試煉場 → 原有開發測試關卡。
- 離開遊戲：結束應用程式。
- 支援滑鼠、鍵盤焦點，背景鋪滿並裁切，介面以 1600 × 900 等比置中。
- 0.8 秒介面淡入與 24 個慢速漂浮光點。
- 中文與英文依 Godot 目前語系顯示。

## 檔案

- 背景：../../assets/ui/main_menu/stitched_worlds.png（內建 imagegen 生成，原版 tower_expedition.png 保留但不再使用）
- 介面：../../scripts/ui/MainMenuScene.gd
- 裝飾與光點：../../scripts/ui/MainMenuAtmosphere.gd
- 實際遊戲截圖：main-menu-preview.png

文字、遮罩與互動元件獨立於插畫，方便後續換圖或調整文案。本版使用 SystemFont：中文標題優先思源宋體／新細明體，正文優先思源黑體／微軟正黑體，未打包商用系統字型；其他作業系統會依可用字型回退，正式跨平台發行時建議打包授權明確的字型。

## 驗證

Godot 4.6.1 專案載入檢查與 D3D12 實際畫面驗證；塔底互動、換人、核心技能、遺物介面、登塔及返回流程由 TowerBaseSceneSmokeTest.gd 驗證。環境仍有憑證讀取、使用者編輯器設定存檔及結束時資源未釋放訊息。

塔底設計及資料格式見 [tower-base-visual.md](tower-base-visual.md)。插畫生成方式與原始提示詞見 [tower-base-art-prompts.md](tower-base-art-prompts.md)。
