// 情誼事件：夜曇第 1 段「屋頂上的人」（04_養成系統「事件範例」）
// 觸發：第一年冬季、外出結交時段、身法 25。
// 大喊抓賊：無條件（夜曇好感 −5、俠義值 +2；下週陸青衫來訪 flag.lu_qingshan_visit_pending）
// 悄悄跟上屋頂：需身法 30（夜曇好感 +5、膽識 +2；得知她在找雁形玉珮 flag.knows_jade_search）
// 假裝沒看見，回去告訴師父：無條件（師徒情誼 +3、沉靜 +1；夜曇第 2 段延後一季 flag.ye_tan_bond2_after_month）

=== bond_ye_tan_1 ===
夜裡，{disciple_name}踏著積雪回客棧。
走到院牆外，忽然停住了腳步。
屋頂上伏著一個人。
黑紅的衣裙，臉上垂著銀鈴面紗，一動也不動。
那是個少女，正往院子裡張望。
* [大喊抓賊]
  「有賊啊——！」{disciple_name}扯開嗓子大喊。 # fx:add favor.ye_tan -5 # fx:add align.chivalry 2 # fx:set flag.lu_qingshan_visit_pending true
  銀鈴一響，少女回頭狠狠瞪了一眼。
  下一瞬，人已翻過屋脊，沒入夜色。
  隔天，鎮上就傳開了：六扇門要派人來查。
* {attr__agility >= 30} [悄悄跟上屋頂]
  {disciple_name}攀著屋簷，悄無聲息地翻上屋頂。 # fx:add favor.ye_tan 5 # fx:add attr.courage 2 # fx:set flag.knows_jade_search true # fx:set flag.met_ye_tan true
  少女猛地轉身，指間扣著三枚銀針。
  「輕功不錯嘛。」她瞇起眼，「我在找一塊玉珮。」
  「雁形的，斷成兩半。見過嗎？」 # speaker:ye_tan
  {disciple_name}下意識按住胸口。再抬頭，屋頂上只剩月光。
* [假裝沒看見，回去告訴師父]
  {disciple_name}低著頭進了門，把看見的事告訴師父。 # fx:add bond.master 3 # fx:add trait.calm 1 # fx:set flag.ye_tan_bond2_after_month {time__month + 3}
  師父沒說什麼，提了一壺酒走到院裡。
  那一夜，他就坐在院中的石凳上，直到天亮。
  屋頂上的人，再也沒有出現。
- -> END
