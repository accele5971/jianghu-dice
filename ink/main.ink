// 《江湖客棧記》劇情主檔。編譯：inklecate -o ink/build/main.json ink/main.ink（或 sh ink/build.sh）
// 每個主線章節、事件都是一個 knot，由 ink_bridge.gd 依 knot 名稱啟動；主檔本身不輸出任何內容。
INCLUDE globals.ink
INCLUDE act1/act1_ch06.ink
INCLUDE events/daily_drunkard.ink
INCLUDE events/bond_ye_tan_1.ink
INCLUDE events/crisis_runaway.ink
INCLUDE events/daily_officer_inspection.ink

-> DONE
