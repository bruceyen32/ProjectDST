# 📜 遊戲設計文件 (GDD)：Project DST
**(暫用名稱：Project DST；正式名稱未定)**

本目錄為拆分後的 GDD 章節索引。各章內容已獨立成檔，方便逐章維護、討論與擴寫。

## 章節索引
1. [01-overview.md](01-overview.md)
2. [02-core-gameplay-loop.md](02-core-gameplay-loop.md)
3. [03-core-combat-system.md](03-core-combat-system.md)
4. [04-classes-and-equipment.md](04-classes-and-equipment.md)
5. [05-world-and-narrative.md](05-world-and-narrative.md)
6. [06-defeat-and-recovery.md](06-defeat-and-recovery.md)
7. [07-enemy-and-pacing.md](07-enemy-and-pacing.md)
8. [08-endgame-async-pvp.md](08-endgame-async-pvp.md)
9. [09-technical-guidelines.md](09-technical-guidelines.md)
10. [10-level-data-editing.md](10-level-data-editing.md)
11. [11-random-map-generator.md](11-random-map-generator.md)
12. [12-terrain-tile-design.md](12-terrain-tile-design.md)
13. [14-skill-pool-concrete-design.csv](14-skill-pool-concrete-design.csv)
14. [15-element-status-system-design.md](15-element-status-system-design.md)
15. [25-warrior-core-skill-iteration.md](25-warrior-core-skill-iteration.md)
16. [26-mage-core-skill-iteration.md](26-mage-core-skill-iteration.md)
17. [27-skill-architecture-policy.md](27-skill-architecture-policy.md)
18. [28-shaman-core-skill-iteration.md](28-shaman-core-skill-iteration.md)
19. [29-rogue-core-skill-iteration.md](29-rogue-core-skill-iteration.md)
20. [30-cleric-core-skill-iteration.md](30-cleric-core-skill-iteration.md)
21. [skill-creation-sop.md](skill-creation-sop.md)
22. [skill-implementation-status.md](skill-implementation-status.md)
23. [31-enemy-archetype-and-implementation-plan.md](31-enemy-archetype-and-implementation-plan.md)
24. [24-implementation-code-changes.md](24-implementation-code-changes.md)
25. [32-battle-dialogue-system-plan.md](32-battle-dialogue-system-plan.md)

## 當前構築規格的權威來源

技能取得、改造、遺物、短局節奏與局外發現，以 [02-core-gameplay-loop.md](02-core-gameplay-loop.md) 與 [04-classes-and-equipment.md](04-classes-and-equipment.md) 為準；其優先於仍保留 runtime 遷移歷史的職業迭代文件。實作順序以 [24-implementation-code-changes.md](24-implementation-code-changes.md) 為準。

戰鬥節點中的戰前、戰中與戰後角色短對話，其資料格式、流程接入與實作階段以 [32-battle-dialogue-system-plan.md](32-battle-dialogue-system-plan.md) 為準。

世界前提、敘事調性、對話寫作風格、初始四人開場、團滅歸返、世界遺物、三存檔與真實結局，以 [05-world-and-narrative.md](05-world-and-narrative.md) 與 [06-defeat-and-recovery.md](06-defeat-and-recovery.md) 為準。
