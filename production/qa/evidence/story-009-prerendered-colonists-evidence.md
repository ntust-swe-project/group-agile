# Story 009 證據：預渲染殖民者動畫

> **Story**：`production/epics/orbit-shift/story-009-prerendered-colonists.md`（Issue #29）
> **Type**：Visual/Feel　**截圖日期**：2026-12-23　**引擎**：Godot 4.7.2，1920×1080 視窗

## 過程與決定

| 步驟 | 結果 | 決定 |
| --- | --- | --- |
| 試做 1 名角色（Ava）走路 | Meshy → Blender → Godot 全程可行，在 2 小時限制內 | 繼續做 3 名 |
| 第一版：寫實太空人（`00-first-version-rejected.png`） | 縮到場景大小後灰、糊，臉看不到 | 不採用（eden2289 看截圖後否決） |
| 六種二次元風格（`00-style-options.png`） | A～F 並排比較 | 選 B（長大衣科幻制服） |
| B 的頭身比 | 放進場景臉太小，長大衣走路容易穿模 | 場景改用 B 的 Q 版，大衣縮到大腿 |
| Q 版第一次烘焙 | 瀏海遮眼、躺下只看到後腦、黑衣糊成一團 | 轉向鏡頭 58 度、躺下往鏡頭滾 55 度、貼圖提亮後重做 |
| 待機動作 | Meshy 動作 0 會大幅轉頭，12 會伸懶腰，11 手貼肚子 | 用 243（只有呼吸） |

## 對照驗收條件

| 驗收條件 | 證據 |
| --- | --- |
| 先試做 1 名角色 1 個動作 | 見上表第一列 |
| 3 名風格一致，從同一張參考圖生成 | 三人的 Q 版都從選定的 B 圖裁切生成；03 |
| 站、走、躺三個動作，透明背景 sprite sheet，`AnimatedSprite2D` 播放 | `assets/art/colonists/`；`src/ui/colonist_figure.gd` |
| 狀態對應動作，累垮加 `!` | 01（走、站、躺）、02（累垮 `!`）；`tests/unit/core/colonist_figure_test.gd` |
| 遊戲內沒有 3D 節點；3D 原始檔不在 `res://` | `.glb` 不進 repo；`tools/colonist_bake/` 有 `.gdignore` |
| Meshy 記 ai-log、揭露、commit footer | `docs/ai-log/README.md`、`log-eden2289.md` |
| `godot --path .` 看得到 3 名殖民者 | 01、02 是開 `src/main.tscn` 拍的 |

## 怎麼重現

- 截圖：用 `story-008-side-view-station-evidence.md` 裡的 `states_s08.gd`，模式 `A` 得到 01，`C` 得到 02。
- sprite：`tools/colonist_bake/bake.py`（Blender 5.1）算圖，`pack.py` 打包，指令寫在檔頭。

## 已知限制

- 截圖是靜態的；走路節奏好不好看要在試玩時判斷。
- 工作時是站著，看不出在修東西（驗收條件寫「工作＝站」）。
- 站位間距 90 px，兩人在同一間房並排躺下時會稍微重疊。

## 簽核

| 角色 | 簽核 | 誰 | 日期 |
| --- | --- | --- | --- |
| 美術／畫面負責人 | [x] Approved | eden2289（看過截圖後同意；尚未記錄實際試玩） | 2026-12-23 |
