// 全域變數。名稱含「__」者由 ink_bridge.gd 在每次執行前自遊戲狀態同步（attr__agility ← attr.agility）。
// 這些變數在 Ink 中只用來「讀」：要改變遊戲狀態一律用 # fx: 標籤，橋接會在套用後回寫同名變數。
// 預設值只在沒有遊戲狀態時（例如 inklecate -p 試玩）使用。

// 資質
VAR attr__constitution = 15
VAR attr__inner_power = 15
VAR attr__agility = 15
VAR attr__insight = 20
VAR attr__courage = 15
VAR attr__charm = 15
// 狀態與資源
VAR state__hp = 100
VAR state__mood = 50
VAR res__silver = 100
VAR time__month = 1
VAR time__week = 1
// 關係
VAR bond__master = 10
VAR favor__pei_jiuniang = 0
VAR favor__lei_zhenyue = 0
VAR favor__ye_tan = 0
VAR favor__lu_qingshan = 0
// 客棧設施（核心模組的唯讀衍生鍵 inn.facility.<id>）
VAR inn__facility__stable = false
VAR inn__facility__secret_cellar = false
// 旗標（見 docs/dev/story.md 的旗標表）
VAR flag__met_ye_tan = false
VAR flag__ch06_choice = 0

// 非狀態變數：由呼叫端以 extra_vars 傳入
VAR disciple_name = "燕歸"
VAR disciple_pronoun = "他"
VAR fight_won = false
