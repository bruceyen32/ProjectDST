# 戰鬥地形 AI 暫代美術 v2

依回饋重新生成八種地形：減少照片式細節，改用簡化水粉插畫、大色塊、粗筆觸和有限色盤。
每張僅保留少量主要形狀，讓原始 40 px 寬六角格縮小後仍能看出人工繪製的筆觸。

本版由內建 imagegen 生成；完整提示記錄於 `generation_prompts.json`。
原圖保留完整尺寸，Godot 匯入限制至 512 px 並開啟 mipmaps。

目前地形素材表：`resources/visual/terrain/terrain_visual_catalog.csv`。
平原、草叢、沙地、沼澤、深水、深淵、石牆、山地的頂面均指向本目錄。
崖壁與障礙共用本版山岩／石牆材質，保持筆觸一致。
背景仍由 HexGrid 的 background_texture 指定。
舊版 `ai_v1` 保留供比較或回復。

正式版可改素材表路徑，維持 terrain_id 即可；不必修改戰鬥邏輯。
頂面為滿版正方形俯視材質，六角裁切由引擎完成。
請避免把輪廓、側面或透視畫進頂面，並避免增加縮小後變成雜訊的細節。

`preview.png` 為放大檢視，`preview_actual_size.png` 為 hex_size=20 的引擎畫面。
