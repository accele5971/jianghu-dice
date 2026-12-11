// 日常事件：醉漢鬧事（04_養成系統「事件範例」）
// 觸發：打雜時段結束。
// 出手把人架出去：根骨 25 判定（成功：膽識 +3、剛毅 +2；失敗：氣血 −15、心境 −5）
// 好言相勸，端上一碗醒酒湯：需魅力 20（魅力 +1、沉靜 +2、銀兩 −5；醉漢成為熟客 flag.drunkard_regular）
// 在他酒裡多摻一瓢水，照價收錢：無條件（銀兩 +20、狡黠 +3、邪道值 +1）

=== daily_drunkard ===
大堂裡「砰」的一聲，酒碗被拍得跳了起來。
一名醉漢扯著嗓子罵：「這也叫酒？淡得跟馬尿似的！」
鄰桌的客人皺著眉，紛紛收拾東西要走。
* [出手把人架出去]
  {attr__constitution >= 25:
    {disciple_name}兩手扣住醉漢的胳膊，硬是把人拖出了門。 # fx:add attr.courage 3 # fx:add trait.steadfast 2
    醉漢在門外罵了幾句，自討沒趣地走了。
    幾個客人拍手叫好，又坐了回來。
  - else:
    {disciple_name}伸手去拉，卻被醉漢一把甩開。 # fx:add state.hp -15 # fx:add state.mood -5
    後腰撞上桌角，疼得眼淚直打轉。
    最後還是師父出來，一句話就把人請走了。
  }
* {attr__charm >= 20} [好言相勸，端上一碗醒酒湯]
  {disciple_name}端來一碗醒酒湯，陪著笑臉說了幾句軟話。 # fx:add attr.charm 1 # fx:add trait.calm 2 # fx:add res.silver -5 # fx:set flag.drunkard_regular true
  醉漢愣了半晌，咕嘟咕嘟喝個精光。
  「小鬼……挺會做人。」他丟下酒錢，搖搖晃晃地走了。
  {disciple_name}總覺得，這人還會再來。
* [在他酒裡多摻一瓢水，照價收錢]
  {disciple_name}轉身進了後廚，往酒罈裡多舀了一瓢水。 # fx:add res.silver 20 # fx:add trait.cunning 3 # fx:add align.evil 1
  醉漢越喝越淡，罵著罵著竟睡著了。
  酒錢一文不少，全進了櫃台。
- -> END
