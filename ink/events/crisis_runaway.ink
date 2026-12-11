// 危機事件：離家出走（04_養成系統「事件範例」）
// 觸發：心境連續 2 週低於 30（state.low_mood_weeks >= 2，由核心模組維護）。
// 立刻出門去找：無條件（下週功課全部取消、師徒情誼 +10、心境 +20）
// 請裴九娘幫忙打聽：需裴九娘好感 20（下週取消 2 個時段、師徒情誼 +5、裴九娘好感 +3、心境 +15）
// 等他自己回來：無條件（2 週後自行回來、師徒情誼 −5、灑脫 +3；期間觸發一則江湖事件，可能受傷）
// 取消時段與離家週數以旗標交給核心模組：flag.cancel_slots_next_week、flag.runaway_weeks、flag.runaway_jianghu_event

=== crisis_runaway ===
清晨，櫃台上壓著一張字條。
字寫得歪歪斜斜，墨還沒全乾：
「我自己去闖江湖，不用找我。」
樓上的房間空著，被褥疊得整整齊齊。
* [立刻出門去找]
  你連門都沒鎖，抓起斗笠就出了門。 # fx:set flag.cancel_slots_next_week 4 # fx:add bond.master 10 # fx:add state.mood 20
  從渡口找到沙丘，又從沙丘找回鎮口。
  第三天黃昏，在破廟裡找到了縮成一團的{disciple_name}。
  你什麼也沒罵，只把斗笠扣在那顆腦袋上。
* {favor__pei_jiuniang >= 20} [請裴九娘幫忙打聽]
  裴九娘把鐵鎚一扔：「等著，半天給你消息。」 # speaker:pei_jiuniang # fx:set flag.cancel_slots_next_week 2 # fx:add bond.master 5 # fx:add favor.pei_jiuniang 3 # fx:add state.mood 15
  不到傍晚，她就把人從商隊的貨車上拎了回來。
  「下回要走，先來鐵鋪跟我說一聲。」 # speaker:pei_jiuniang
  {disciple_name}低著頭，耳根都紅了。
* [等{disciple_pronoun}自己回來]
  你把字條折好，收進了櫃台的抽屜。 # fx:set flag.runaway_weeks 2 # fx:add bond.master -5 # fx:add trait.carefree 3 # fx:set flag.runaway_jianghu_event true
  大堂照常開張，酒照常溫。
  只是每天打烊前，門口的燈都多點一刻。
- -> END
