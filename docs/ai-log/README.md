# AI 使用紀錄 — group-agile

- 規範:[AI_LOGGING_RULES.md](AI_LOGGING_RULES.md)
- 個人紀錄:`log-<GitHub 帳號>.md`(從 [log-TEMPLATE.md](log-TEMPLATE.md) 複製)
- 統計:[stats.md](stats.md)

## 1. 工具揭露
工具、模型或自動化設定有變動時**新增一列**,不改舊的。

| 生效日 | 主要工具與版本 | 主要模型 | 啟用的自動化 | 其他工具 |
| --- | --- | --- | --- | --- |
| 2026-11-09 | eden2289:Claude Code 2.1.319 | `claude-sonnet-5-5` | 尚未啟用 CCGS;待 EJ 骨架完成後更新 | Godot 4.7.2.stable.official.ed1daf0bf(standard)、Python 3.14.5、git 2.55.0 |
| 2026-11-10 | eden2289:Claude Code 2.1.319 | `claude-opus-5-5` | 尚未啟用 CCGS;待 EJ 骨架完成後更新 | Godot 4.7.2.stable.official.ed1daf0bf(standard)、Python 3.11.9、git 2.49.0.windows.1 |
| 2026-11-11 | yichieh-chen:Claude Code 2.1.322 | `claude-opus-5-5` | CCGS v1.2.0 hooks(rigor: minimal);團隊流程 hook(`team.sh` session-start / hook-pretool)與 `/board`、`/claim-story`、`/ship-story`、`/publish-stories`;CI `process-check` | Godot 4.7.2.stable.official.ed1daf0bf(standard)、GitHub CLI |
| 2026-11-10 | anitaaa17:Claude Code 2.1.317 | `claude-opus-5-5`、`claude-sonnet-5-5` | CCGS v1.2.0 hooks(rigor: minimal);團隊流程 hook 與 `/board`(repo 內建,於 repo 根目錄開 Claude Code 時載入) | Godot 4.7.2.stable.official.ed1daf0bf(standard)、Python 3.14.5、git 2.56.0.windows.4、GitHub CLI、一般 Claude(聊天介面,不含 repo 存取) |
| 2026-12-23 | eden2289:Claude Code 2.1.356 | `claude-opus-5-6` | 從另一個資料夾開 session,CCGS 與團隊流程 hook 沒有載入,由 AI 手動照 PROCESS 執行;遠端控制(remote-control)期間由 AI 自主工作 | Meshy API(`meshy-7.1` 3D、`nano-banana-pro` 與 `gpt-image-2` 圖片、自動骨架與動作庫)、Blender 5.1、Godot 4.7.2.stable.official.ed1daf0bf(standard)、GitHub CLI |
