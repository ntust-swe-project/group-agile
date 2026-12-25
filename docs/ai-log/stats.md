# 統計

每天或每個里程碑由角色 C 更新。來源為各 `log-*.md`。

**這次截至**：2026-12-23，`main` @ `1fae533`（PR #48 merge 後），只算已 merge 進 `main` 的列。
上次截至 2026-11-12（`447772a`，65 筆、27.5h）；這段期間新增 11 筆、5.75h。

| 項目 | yichieh-chen | anitaaa17 | eden2289 | 合計 |
| --- | --- | --- | --- | --- |
| 紀錄筆數 | 42 | 10 | 24 | 76 |
| 接受 | 26 | 4 | 14 | 44 |
| 修正後接受 | 13 | 3 | 7 | 23 |
| 部分接受 | 3 | 3 | 3 | 9 |
| 拒絕 | 0 | 0 | 0 | 0 |
| `API` 筆數 | 0 | 0 | 0 | 0 |
| `INV` 筆數(含 `DUP`) | 0 | 0 | 0 | 0 |
| 累計工時 | 19.75h | 5.5h | 8h | 33.25h |

- 修正或部分採用（`修正後接受`＋`部分接受`）共 32 筆，占 42%；完全原樣採用 44 筆，占 58%。比例和上次相同。
- 工時含 review 與修正 AI 產出的時間（規範第 3 節）。

## 怎麼算的

- 每個 `log-*.md` 中以 `| 數字 |` 開頭的列算一筆；結果欄照字面計數；標記欄出現 `API`／`INV`／`DUP` 就各算一次；工時欄的數字加總。
- 三個檔共 76 列，欄位數都是 8，工時都有填，沒有格式錯誤的列。
- 用同一個算法重算 `447772a`，結果和上次的表一致。

### 還沒算進來的

| 在哪裡 | 筆 | 原因 |
| --- | --- | --- |
| PR #69（S10 房間背景） | eden2289 第 25、26 筆 | `1fae533` 之後才 merge |
| PR #70（S12 開始選單） | yichieh-chen 第 56 筆 | 還沒 merge |
| PR #50（WorkTask 封裝） | yichieh-chen 第 42 筆 | 還沒 merge，結果與工時未填 |
| `chore/52-playable-prototype` | eden2289 第 25～30 筆（和 PR #69 的編號重複） | 原型 branch 不 merge，結果與工時未填；第 27、28、30 筆標了 `INV`，其中第 28 筆也標 `DUP` |
| 本 PR | eden2289 第 27 筆 | 留到下次更新 |

## 交叉核對（規範第 6 節）

用 `git log main` 找有 `Co-Authored-By`／`Assisted-by` 的 commit，對照各人的 ai-log：

| 帳號 | `main` 上的 AI commit | 對應 |
| --- | --- | --- |
| yichieh-chen（作者名 `EJChen`） | 52 / 72 | 上次之後新增的 4 個都是 merge commit，沒有新的 AI commit |
| yichieh-chen（作者名 `Claude`） | 31 / 31 | 雲端 session 的 commit。上次之後的 6 個（PR #45、#68）對應第 40、41、55 筆；更早的 25 個沒有逐一比對 |
| anitaaa17 | 17 / 21 | 上次之後的 9 個（PR #42、#48 與 ai-log）對應第 6～10 筆，其中 3 個見下方「已由本人確認」 |
| eden2289 | 37 / 37 | 上次之後的 5 個（PR #40、#55）對應第 22～24 筆 |

- 更正：上次的表漏了作者名是 `Claude` 的 25 個 commit。它們都有 footer，內容是流程工具、骨架與 yichieh-chen 的 ai-log。
- 另有 7 個沒有 AI footer 的 commit：6 個是 eden2289 在網頁上按 merge（作者名 `伊零`），1 個是建立 repo 的初始 commit。
- 沒有 AI footer 的 commit 是 merge commit 與手動操作（例如 `Merge pull request`），不需要記。
- 筆數差距大（42／10／24）主要是工作量分配：EJ 兼 PO（拆 story、看板、提案流程、review）。

### 已由本人確認

核對時找到的缺口，本人都已回覆。補記的列在這次的截止點之後才 merge，留到下次統計再算。

- **yichieh-chen**：PR #42 的兩次 review（2026-11-15 退回、2026-12-23 approve）與 PR #48 的 approve 是漏記，已補在第 57～59 筆（PR #74）。編號 43～54 是 HW5 Part B 的紀錄，記在作業繳交的那份 ai-log，不屬於這個 repo；PR #50 的第 42 筆會在 merge 前改號。
- **anitaaa17**：PR #45 的 review（2026-11-19）與 2026-12-23 依 review 修改 Retro 的 3 個 commit（`8cb67b2`、`68571a7`、`b59dbca`）有用 AI，已補在第 13、14 筆（PR #73）。

## `API`／`INV` 為什麼都是 0

- **`API`**：沒有 AI 給出 4.7 不存在或過時的 API。最接近的是 yichieh-chen 第 26 筆：`draw_dashed_line` 等繪圖 API 沒收在 repo 的 `docs/engine-reference/`，標了 `unverified`；但 4.7 線上文件查得到，依規範不算 `API`。
- **`INV`**：依 PR #5 定案的標準，「把 VISION 方向具體化」不算 `INV`，各列理由都有寫「AI 具體化 §x」。曾經討論過、最後沒標的候選：
  - eden2289 第 3 筆：brief 與 story 的 ⚠ 機制是否算 `INV`，交給 PO 判定，最後沒標。
  - yichieh-chen 第 18 筆：AI 自己提醒「正式美術在 VISION §6 範圍外」。美術提案 #22～#25 源自 eden 的美術回饋，由 PO 依提案流程判定收成 story 007～009，所以沒標 `INV`。
- 這次新增的 11 筆也沒有標記。S10～S17 的提案由 PO 判定後才寫成 story；原型裡的機制還沒進 `main`，S11 之後 merge 時要重新看標記。
- 這個結果本身就是可以比較的證據：在「先寫 VISION、再用 `/brainstorm`、`/create-stories` 照 VISION 拆」的流程下，目前 `main` 上沒有記到 AI 加入 VISION 以外的機制。

## 拒絕或修正 AI 的例子(報告用,挑 2~3 個)

1. **AI 誤讀 VISION，被人對照原文改正**（eden2289 第 12 筆，部分接受）：評估美術方向時，Claude 起初說 Meshy 不適合，且以為地圖必須俯視；對照 VISION 後發現沒有規定視角，改成側視＋Meshy 預渲染（提案 #25，後來成為 story 008、009）。
2. **AI 的工程建議與專案設定衝突**（eden2289 第 8 筆，部分接受）：Godot 專家 agent 說 `.godot/global_script_class_cache.cfg` 不該 commit；對照 `.gitignore`，這個檔本來就有被追蹤，團隊也一直 commit 它。這條建議不收，其餘 review 建議照收。
3. **AI 產出要看畫面才抓得到的錯**（eden2289 第 21 筆，修正後接受）：S08 初版程式的樓梯被房間底色蓋住，殖民者走樓梯看起來像浮在空中；測試全過，是看截圖才發現。同一筆裡，AI 把預設字型授權寫成 MIT，改成 OFL 1.1。
4. **測試全過，但人看了不能用**（eden2289 第 24 筆，修正後接受）：S09 第一版是寫實太空人，放進場景後不好看，被否決；改成 AI 出六種二次元風格由人選。Q 版第一次烘焙又有瀏海遮眼、躺下看不到臉的問題，調整角度後才收。
5. **沒有照字面收 review 意見，先驗證理由**（anitaaa17 第 9 筆，修正後接受）：review 要求設定值「只接受整數」，AI 改成接受整數值的 float，因為 JSON 會把所有數字解析成 float。anitaaa17 驗證這個理由，也確認拿掉修正後新測試會失敗，才採用。

**其他可選**：
- anitaaa17 第 10 筆：AI 整理 Retro 時把 PR #42 被退回的日期寫成 11/11，實際是 11/14，由人改正。
- yichieh-chen 第 26 筆：Godot 自動改寫 `project.godot`，刪了註解與 vulkan 設定，已還原、不採用。
- yichieh-chen 第 33 筆：整合試跑時 AI 以為完整度沒扣血，追查後是 AI 自己的輸出過濾條件寫錯。
