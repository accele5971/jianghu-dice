// 測試用小故事：ink_bridge 的單元測試使用。
VAR attr__agility = 0
VAR attr__courage = 0
VAR flag__met = false
VAR res__silver = 0
VAR fight_won = false
VAR disciple_name = "燕歸"

-> DONE

=== gate_test ===
{disciple_name}的身法是 {attr__agility}。
這一行帶兩個效果。 # fx:add attr.courage 3 # fx:set flag.met true
膽識現在是 {attr__courage}。
* [出手] 出手了。 # fx:add res.silver -5
  -> duel
* {attr__agility >= 30} [輕身上屋] 上了屋頂。
  -> DONE
* [離開]
  離開了。
  -> DONE

= duel
敵人撲來！ # fight:horse_bandit
{fight_won: 你贏了。 # fx:add res.silver 10|你輸了。}
-> DONE

=== screens_test ===
一二三四五六七八九十一二三四五六七八九十
第二行。
第三行。
第四行應該換畫面。
雷總鏢頭說話了。 # speaker:lei_zhenyue
他又說了一句。 # speaker:lei_zhenyue
旁白回來。
# break
強制換畫面。
-> DONE

=== bad_tag_test ===
壞標籤。 # fx:add attr.charm lots
-> DONE
