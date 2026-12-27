# TESTLOG（金錢盤點 iOS）

## 已測過（沒改到就不重測）
| 項目 | 版本 | 結果 |
|---|---|---|
| v7 雲端編譯（資料來源加檔案模式） | v7（2026-12-27，45b6c51） | CI 成功（run 52083481496，0 個 Swift 警告）。獨立審查（code-reviewer）：編譯問題 0、資料夾模式退步 0、存取權限配對 0；點出 2 個會出事的（檔案模式下缺檔／空檔會寫出一份新的、資料檔沒檢查檔名）＋4 項建議 → 全部照改後才編這一版。實機沒測 |
| v6 第一次實機測試（2026-12-27，iPhone 17 Pro Max／iOS 27.2.1 與 iPhone XS Max／iOS 18.7.12，電腦簽名後安裝） | v6（e435f91） | 通過：啟動；下方分頁列實機畫得出來（模擬器畫不出來是虛擬機問題）；記一筆 → 存 → 自動關閉；沒選資料夾時進本機佇列（設定頁「等待寫入 1 筆」）；選資料夾後讀 snapshot.json，首頁今日可花／總共可花／距發薪日與電腦端快照同數字；花費頁、事項頁；記一筆寫進 entries.json（整數金額、matched false）並立刻反映在首頁；花費頁「最近記帳」清單；左滑刪除後 entries.json 回到 0 筆。**沒過：資料夾選擇器裡 Google 雲端硬碟與 OneDrive 是灰色、選不了**（iCloud 雲碟、我的 iPhone 可選）→ 其餘項目改用手機本機資料夾驗。沒驗：從雲端硬碟讀資料、刪除後的「復原」、電腦端讀到手機記的帳並配對、動畫手感、大字體、VoiceOver、淺色 |
| v6 模擬器實跑（2026-12-26，SHUN macOS 虛擬機，iPhone 17 Pro／iOS 26.3，用 swiftc 直接編模擬器版） | v6（e435f91） | 編譯 0 錯誤 0 警告；啟動 → 首頁「尚未選擇資料夾」→ 記一筆 → 輸入 150 → 存 →「已記下」→ 自動關閉 → 設定頁「等待寫入 1 筆」；四分頁切換、深色畫面正常。下方分頁列在模擬器截圖裡畫不出來（輔助功能讀得到、點得到；推論為虛擬機無顯示卡，待實機確認）。沒驗：選資料夾後的畫面、補寫 entries.json、左滑刪除與復原、動畫手感、VoiceOver、大字體 |
| 階段 1：CI 編譯、選資料夾、讀 snapshot、寫 entries | v1（0e67583） | CI 成功；實機讀寫未測 |
| v2 雲端編譯 | v2 | CI 成功（run 41712081933） |
| v3 雲端編譯 | v3 | CI 成功（run 41712617877） |
| v5 雲端編譯（首頁第二版） | v5（dc2e161） | CI 成功（run 42567163604，44 秒，0 個 Swift 警告） |
| v6 雲端編譯（新視覺＋只打金額記帳） | v6（e435f91） | CI 成功（run 44625021609，50 秒，一輪過，編譯警告 0） |

## 還沒測過
| 項目 | 備註 |
|---|---|
| v7 檔案模式實機 | 在雲端硬碟選 snapshot.json 選不選得到；選 entries.json（電腦端先建好，內容是空陣列）；重開 App 後還讀得到；電腦端更新快照後手機讀到的是不是新的；手機記一筆後電腦端看不看得到；沒網路時的提示；選錯檔名的提示；從檔案模式切回資料夾模式 |
| v2 四分頁實機畫面 | 需側載後看 |
| v5 首頁第二版實機畫面 | 三態（有資料／過期／對帳失敗）、算式點列捲動是否到位（id 放在區塊標題上）、深色模式色票、Dynamic Type AX 尺寸大數字換行；側載 MoneyTracker-v5.ipa 後看 |
| v5 退路畫面 | 舊快照（沒有 liquid、cards、fixed_outflows、actions）→ 本月剩餘在最上面＋「設定」列；對帳失敗精簡 JSON（只有 generated_at／generated_time／reconcile_ok／reconcile_issues）→ 大數字「—」；未實測 |
| v6 全部畫面與手感 | 只驗到編譯成功，沒在模擬器／實機看過：首頁圓環與圓餅進場動畫、數字跳動、數字鍵盤手感與觸覺回饋、存完打勾動畫與自動關閉、左滑刪除與「復原」、深淺色、Dynamic Type、VoiceOver、減少動態效果 |
| v6 記帳佇列 | 沒選資料夾／雲端寫不進去時先存本機、之後補寫、以 id 去重；entries.json 舊格式讀入；整數金額寫法被電腦端讀到；實機＋電腦端驗 |
| v6 新欄位 | 快照 liquid.today_*、compo、recent3 的實際長相對照電腦端產出；缺欄位舊快照退路（無環、圓餅退回清單、近三個月退回三月合計） |
| 手動記帳寫入 entries.json 並被電腦端讀到 | 實機＋電腦端配對 |
| 空資料、缺欄位、entries.json 不存在 | 程式已容錯，未實測 |

## 測試紀錄
| 日期 | 版本 | 測了什麼 | 結果 | 因此改了什麼 |
|---|---|---|---|---|
| 2026-11-04 | v2 | 本機無 Mac／swiftc，只能逐行檢查；已對照真實 snapshot.json 的欄位結構（只看欄位型別，未抄任何數值）核對 Snapshot 模型 | CI run 41712081933 編譯成功（1m37s），一輪過 | 閉包與泛型處全寫明型別 |
| 2026-11-04 | v3 | UX 審查七點（可信度／對比／字級／算式／帳款頁／三態空狀態）；逐行檢查＋CI | CI run 41712617877 編譯成功（1m44s） | 見 commit；實機仍未測 |
| 2026-11-04 | v4 | matched_entry_ids：Snapshot 缺欄位→空陣列（lenient 讀法）；Snapshot.isMatched = entry.matched 或 id 在清單；BudgetFigures 只扣 isMatched=false 的本月記帳；帳款頁標籤用同一函式。App 日誌 AppLog。無測試 target、本機無 Swift，驗證方式＝逐行推演三情境（舊快照無欄位／id 在清單／id 不在清單）＋CI 編譯 | CI run 41713324862 編譯成功（1m49s） | — |
| 2026-11-09 | v5 | 依 DESIGN_v2 重做首頁：Snapshot 新增 liquid／cards／fixed_outflows／actions／accounts[].available／generated_time／reconcile_issues／stale_days（全 optional）；LiquidFigures 扣全部未配對手動記帳；HomeView 七區塊＋直式算式可點捲動＋待處理六種標籤；三態與對帳失敗；色票 9 組 Color Set（淺／深）；RootView 分頁 selection 綁定。本機無 Swift，驗證方式＝逐行推演三情境（新快照全欄位／舊快照缺新欄位／對帳失敗精簡 JSON）＋括號配對計數＋CI 編譯；隱私 grep（4 位以上數字、銀行名、人名）全 repo 0 命中 | CI run 42567163604 編譯成功（44 秒、0 警告）；IPA 重壓為 `C:\Tools\Installers\MoneyTracker\MoneyTracker-v5.ipa`（224,537 bytes，舊 v1 IPA 已刪） | — |
| 2026-11-20 | v6 | 依「只打金額」重做：記帳畫面（自製數字鍵盤、存＝成功觸覺＋打勾動畫＋自動關閉、更多＝分類／必要／備註／日期）；記帳先進本機佇列再補寫 entries.json（以 id 去重、寫失敗不丟）；左滑刪除＋復原；首頁三塊（今天還能花＋圓環、距發薪日＋總共可花、錢花去哪圓餅，Swift Charts）；分頁改 首頁／花費／事項／設定；色票改單一藍色重點色＋bg／card；Snapshot 新增 liquid.today_*、compo、recent3（全 optional）；TodayFigures＝今日額度扣今天手記（App 只做加減）；版本 6.0（build 6）。部署目標維持 iOS 17.0（Charts SectorMark、numericText 皆 17 起可用，不需 #available）。本機無 Swift，驗證＝逐檔檢查＋CI 編譯；隱私 grep（4 位以上數字、銀行／卡片／店名）全 repo 0 命中 | CI run 44625021609 編譯成功（50 秒、0 修正輪）；IPA 已放 `C:\Tools\Installers\MoneyTracker\MoneyTracker-v6.ipa`（280,888 bytes）；畫面與手感沒實測 | — |
| 2026-12-27 | v6 | 第一次實機（iPhone 17 Pro Max／iOS 27.2.1、iPhone XS Max／iOS 18.7.12）：啟動、分頁列、記一筆、佇列、讀快照、寫 entries.json、最近記帳、左滑刪除 | 都通過；資料夾選擇器裡雲端硬碟（Google）與 OneDrive 是灰色、選不了，改用手機本機資料夾驗 | v7 加檔案模式 |
| 2026-12-27 | v7 | 資料來源加檔案模式（資料檔、記帳檔分別選取，各存一份 bookmark；資料夾模式保留）。本機無 Swift，驗證＝獨立審查＋CI 編譯 | 審查點出的 2 個會出事的＋4 項建議全改；CI run 52083481496 成功、0 警告；IPA 放 `C:\Tools\Installers\MoneyTracker\MoneyTracker-v7.ipa`；實機沒測 | 檔案模式缺檔／空檔不寫、資料檔與記帳檔都檢查檔名、重讀看得到的才移出佇列、無可寫位置時刪除放回畫面 |
