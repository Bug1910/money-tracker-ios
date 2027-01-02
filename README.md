# 金錢盤點（iOS）

一個只給自己用的記帳 App。電腦端程式把帳本算成 `snapshot.json`，放在雲端硬碟資料夾；
手機 App 讀它、顯示數字，並把手動記帳寫進同資料夾的 `entries.json`，電腦端再配對進帳本。

## 它在做什麼（v23，2027-01-03）

v23（2027-01-03）更新：
- **記帳更省事**：打開記帳畫面預設就是「餐飲・現金」，上面一排快捷分類（常用的幾類＋「更多」列出全部分類）、一排常用金額（同一分類記過的金額，點一下就填好）、「現金｜刷卡」切換，下面是數字鍵與寫著金額的「儲存 N」。常見的一筆按 3 下（記帳 → 常用金額 → 儲存）。
- **記位置**：今天的記帳會把當下的街道寫進記帳檔既有的 `place` 欄位（金額下面的膠囊顯示「定位中／地點 ○○／不記錄位置／未取得位置」，點一下這筆就不記）。存檔當下街道還沒查到就先存，查到後只補那一筆。補記舊日期不帶位置。
- **不用打開 App 也能記**：新的捷徑動作「記帳」（`AddEntryIntent`，輸入金額，存成餐飲・現金，可由捷徑把地點傳進來）；網址 `moneytracker://add` 與長按 App 圖示的「記帳」直接開到記帳畫面。
- **支出頁三個畫面重新設計**：「本月」（合計與較上月同期、各分類橫條）、「近三個月」（每月合計與分類對比）、「固定扣款」（每月合計卡＋已扣／待扣進度條、待扣與已扣兩組、金額或日期對不上的標「待核對」，點開看明細）。同一個分類在首頁與支出頁用同一個顏色。
- **首頁重排**：扣卡後餘額大字；今日花費與發薪前可使用並排兩張小卡；今日記帳列；儲蓄進度環；支出分析（單日｜單週｜單月）與資產走勢變矮。
- **共用規格**：全 App 的金額字級、卡片圓角與內距、標籤、分段切換、動畫時間收進 `Components.swift` 的 `Spec`／`Motion`。
- **新 App 圖示**：深藍底的皮夾、錢幣與走勢線（向量原稿 `Config/AppIcon.svg`）。

v22（2027-01-02）更新：只修實機看到的用字與排版（手機記帳三處標示一致、分類明細分行並顯示時間、店名不再自動縮小、列高一致、短提示不蓋住清單、支出頁月份分頁字樣、「已記錄」時按鍵變淡、店名提示用字）。

v22 第二輪（同一版號）：
- 手機記帳列三處（分類明細、記帳紀錄、首頁當日明細）改用同一套排法：標題＋金額一行，下面最多兩行副標（第一行「時間・付款方式・狀態」，退款另標「退款」；第二行「地點・卡片」，放不下加刪節號）；排法寫在 `Components.swift` 的 `PhoneEntryLines`。記帳紀錄不再另外放付款方式膠囊。
- 金額待補的筆金額欄顯示「—」。首頁「今日花費」下、首頁當日明細、記帳紀錄面板都寫同一句「金額待補 N 筆，未計入合計」（沒有就不寫）；記帳紀錄面板多一句「請刪除後重新記帳」（App 沒有改金額的功能）。
- 同一筆在三處用同一個標題：店名 → 自己打的備註 → 分類 → 「手機記帳」。
- 記帳紀錄的「今日　合計」是清單第一列，捲到舊帳時換成「先前紀錄」置頂。最上面只有在金額待補或待同步時才有說明，「左滑刪除」在清單最下面。
- 首頁當日明細：手機記帳列的時間跟帳本列一樣放在左邊時間欄（大字級放在最上面一行），副標不再重複。
- 支出頁分類列：有待對帳時寫「已對帳 N 筆・待對帳 N 筆」；分類明細頁首分兩行寫「已對帳 N 筆」「待對帳 N 筆」。
- 事項頁與固定扣款清單的「不符 N 項」改成「待核對 N 項」。
- 分類明細裡整串沒有空格的英數店名維持一行加刪節號，不從字中間折開。
- 副標放不下時只在「・」處換行；金額待補與待同步的說明只在「，」後換行。
- 待對帳的說明改成完整句子；記帳畫面金額前改「NT$」。
- 修三個畫面瑕疵：「已記錄」畫面露出按鈕框線、儲存店名時「儲存」鈕蓋到「還原帳單名稱」、6 秒內連刪兩筆時第二筆的「復原」立刻消失。

v21 更新：店名命名。明細裡電腦端認不出的筆可點一下自己打店名，同一家店自動套用（新檔 `MerchantNames.swift` 是「帳單名稱 → 店名」的名冊，`MerchantNameSheet.swift` 是編輯畫面）；對照寫進同資料夾的 `merchant_names.json` 給電腦端讀。

v20 更新：支出頁「本月」的分類可點進去看該月每一筆（新檔 `CategoryDetail.swift` 負責挑出並排好該分類的資料、`CategoryDetailView.swift` 負責畫面）；記帳時可選「現金｜刷卡」，刷卡的筆算進信用卡應繳、不扣存款合計。

v12 更新：首頁最大的數字改成「目前餘額」，下面的小字點一下可在「發薪前還可使用」與「今日已花」之間切換（下次打開維持上次選的）。

四個分頁，前三頁底部都有一顆大大的「記帳」：

| 分頁 | 內容 |
|---|---|
| 首頁 | 標題列（資料不是今天時右側標「資料日期 MM/DD」）；扣卡後餘額（大字，存款合計減信用卡應繳）；今日花費與發薪前可使用兩張小卡；「今日記帳」列，點開是記帳紀錄面板（左滑可刪除、可復原）；儲蓄進度環；支出分析（單日｜單週｜單月，點某一天看逐筆明細）；資產走勢 |
| 支出 | 切換「本月」（合計、較上月同期、各分類橫條，分類可點進明細）／「近三個月」（每月合計與分類對比）／「固定扣款」（每月合計、已扣與待扣、待核對的項目）；沒有分類的顯示「未分類」 |
| 事項 | 待處理、近期帳單（逾期不用紅色，以「逾期 N 天」標示）、待確認、訂閱、帳戶更新 |
| 設定 | 選資料來源（一個資料夾，或分別選資料檔與記帳檔）、資料更新時間、補寫還沒進雲端的記帳、版本、紀錄（預設收合） |

記帳＝只打金額：按「記帳」→ 點常用金額或用大數字鍵盤輸入 → 按「儲存 N」。預設餐飲・現金・今天・當下位置；要改分類點快捷分類或「更多」，要改付款方式點「現金｜刷卡」，備註、日期、必要支出在右上角「備註・日期」。
存下去先進手機本機佇列，再補寫雲端資料夾的 `entries.json`（寫不進去也不會丟，之後自動補）。
App 只寫 `entries.json` 與 `merchant_names.json`，**絕不改 `snapshot.json`**。

## 資料不在這裡

這個 repo 是公開的，**只有程式碼**。真實的金額、帳戶、明細都在使用者自己的雲端資料夾，
`.gitignore` 已排除所有 `.json`／`.csv`／`.pdf` 與 `data/`。程式碼與測試資料不得出現真實金額、店名、帳號。

## 檔案角色

| 檔案 | 角色 |
|---|---|
| `project.yml` | XcodeGen 設定，雲端編譯時用它產生 Xcode 專案檔 |
| `Config/Info.plist` | App 基本資料（顯示名、版本） |
| `Sources/MoneyTrackerApp.swift` | App 大門 |
| `Sources/Models/Snapshot.swift` | 看懂 `snapshot.json`（寬鬆讀法，缺欄位不當掉） |
| `Sources/Models/Entry.swift` | 手動記帳一筆的格式＋金額／日期格式化工具 |
| `Sources/Models/BudgetCalc.swift` | 把未入帳的手動記帳先扣進「目前餘額」「可動用金額」（只做加減） |
| `Sources/Models/FolderStore.swift` | 記住資料來源（資料夾模式或檔案模式）、讀快照、記帳先進本機佇列再補寫 entries.json、刪除／復原 |
| `Sources/Models/CardPayment.swift` | 刷卡紀錄的翻譯員：把捷徑丟來的「NT$1,234.00」之類文字整理成金額與單行文字 |
| `Sources/Intents/AddCardPaymentIntent.swift` | 給「捷徑」App 的收單窗口：感應付款當下把金額、店家、卡片、地點交進來，App 不用打開就記好 |
| `Sources/Intents/AddEntryIntent.swift` | 另一個收單窗口：捷徑動作「記帳」，只交金額（地點可由捷徑帶進來），存成餐飲・現金，App 不用打開 |
| `Sources/Models/QuickPicks.swift` | 記帳畫面的小抄：從記過的帳挑出常用分類與各分類的常用金額，並給每個分類一個圖示 |
| `Sources/Models/LocationProvider.swift` | 問路的人：記帳時向系統要目前位置、換成街道名；查不到或沒授權就說「未取得」，不擋記帳 |
| `Sources/Models/LaunchRouter.swift` | 門口的引導員：從網址 `moneytracker://add`、長按圖示「記帳」進來時，通知畫面直接開記帳 |
| `Sources/Models/HomeTrend.swift` | 首頁圖表的量尺：算縱軸範圍（差幾元時線不會從頂掉到底）與迷你走勢線的點 |
| `Sources/Models/AppLog.swift` | App 自己的日誌（Documents/logs，留 7 天，不記金額店名帳號） |
| `Sources/Views/RootView.swift` | 四分頁骨架、底部「記帳」按鈕、刪除後的「復原」、從外面進來時開記帳畫面 |
| `Sources/Views/HomeView.swift` | 首頁 |
| `Sources/Views/HomeParts.swift` | 首頁的小零件（迷你走勢線、並排兩張小卡、今日記帳列、儲蓄進度環） |
| `Sources/Views/HomeSpendSection.swift` | 首頁「支出分析」（單日｜單週｜單月）與當日逐筆明細 |
| `Sources/Views/HomeTrendSection.swift` | 首頁「資產走勢」折線 |
| `Sources/Models/CategoryDetail.swift` | 分類明細的整理員：挑出某月某分類的每一筆與尚未配對的手機記帳（只讀不寫） |
| `Sources/Views/CategoryDetailView.swift` | 分類明細頁（合計、日期方塊清單、手機記帳） |
| `Sources/Models/MerchantNames.swift` | 店名名冊：帳單名稱對到自己打的店名，含合併規則、輸入檢查、手機本機存檔 |
| `Sources/Views/MerchantNameSheet.swift` | 命名膠囊與編輯店名的底部面板 |
| `Sources/Views/SpendView.swift` | 支出頁（本月／近三個月／固定扣款切換與各卡片） |
| `Sources/Views/SpendCharts.swift` | 支出頁的圖（本月累計線、分類佔比橫條、近三個月直條與分類對比）與分類顏色的唯一來源 `SpendPalette` |
| `Sources/Views/RecentEntriesView.swift` | 首頁「今日記帳」列、記帳紀錄面板（左滑刪除、復原） |
| `Sources/Views/FixedChargesView.swift` | 固定扣款頁（合計卡、進度條、待扣與已扣兩組；支出頁第三個切換） |
| `Sources/Views/FixedChargeRows.swift` | 固定扣款的每一列與展開明細（放不下時自動換排法） |
| `Sources/Views/ItemsView.swift` | 事項頁 |
| `Sources/Views/AddEntryView.swift` | 記帳畫面（快捷分類、常用金額、位置膠囊、現金｜刷卡、大數字鍵盤；版面依螢幕高度與字級分配） |
| `Sources/Views/SettingsView.swift` | 設定頁（第四個分頁） |
| `Sources/Views/Components.swift` | 共用小零件＋色票 `Theme`（名字對應 Assets 的 Color Set）＋共用規格 `Spec`（字級、圓角、內距）與 `Motion`（動畫時間） |
| `Config/AppIcon.svg` | App 圖示的向量原稿（皮夾、錢幣、走勢線；沒有文字與貨幣符號） |
| `Sources/Assets.xcassets` | App 圖示（1024×1024，由上面的原稿輸出）＋ `mt_*` 顏色組（名字對應 `Theme`）：早期 11 組的 WCAG 實算見 DESIGN_v2 第 8 節 |
| `.github/workflows/build_ipa.yml` | 雲端 Mac 編譯出 IPA |

## 怎麼編譯

沒有 Mac 也行：推一個 `v` 開頭的標籤（例如 `v2`），或到 GitHub Actions 手動按 Run workflow。
跑完在該次執行的 Artifacts 下載 `MoneyTracker-<sha>.ipa`，用側載工具裝到 iPhone。
IPA 沒有簽名，側載工具會用你自己的 Apple ID 簽。
