// 第 6 章「鏢隊過境」（第一幕・春）
// 抉擇：出手／報信／幫忙藏貨，影響雷震岳好感；三條路都會遇上第一場真正的過招（馬賊 horse_bandit）。
// 旗標 flag.ch06_choice：1 出手、2 報信、3 藏貨。flag.ch06_won_duel：過招獲勝。
// 已建馬廄（inn.facility.stable）時：震遠鏢局成為常客（flag.zhenyuan_regular，見 05_客棧經營「與主線的連動」）。
// 寫作規範：一行盡量不超過 20 字（手機一行），每 3–5 個畫面一次選擇或過招。

=== act1_ch06 ===
# chapter:6
暮春。風沙渡颳了一整天的黃風。
日頭偏西，鎮口響起一串銅鈴。
四輛大車、十幾匹馬，蹄聲雜沓。
車頭插著黑底金字的鏢旗：震遠。
領頭的漢子翻身下馬，虯髯如戟。
一雙黑鐵護腕，擦得發亮。
「掌櫃的！十六個人、十六匹馬！」 # speaker:lei_zhenyue
「有酒有肉，儘管往上端！」 # speaker:lei_zhenyue
師父從櫃台後抬眼，只應了聲「好」。
{disciple_name}看著滿院子的馬，手心發癢。
* [跑去後院幫忙牽馬]
  {disciple_name}接過韁繩，一匹匹拴好。 # fx:add trait.steadfast 1
  {inn__facility__stable:
    新蓋的馬廄一下子住滿，馬兒直打響鼻。
  - else:
    後院太窄，馬只能擠在草棚下。
  }
  老鏢師拍拍肩膀：「手腳俐落。」
* [湊到桌邊聽鏢師們說話]
  鏢師們劃拳喝酒，說的全是走鏢的事。 # fx:add trait.carefree 1
  哪條山道有狼，哪座寨子收買路錢。
  {disciple_name}聽得入神，抹布都忘了擰。
- -> scout

= scout
角落裡坐著一個瘦漢。 # break
一碗陽春麵，吃了大半個時辰。
一雙眼睛，老往後院的大車上瞟。
{disciple_name}過去添茶，他壓低聲音問：
「這鏢，押的是什麼好東西？」
* [「客官，這我可不知道。」]
  瘦漢嘿嘿一笑，丟下幾文錢就走。 # fx:add trait.cunning 1
  那笑聲，聽得人背脊發涼。
* (told) [悄悄告訴師父]
  師父聽完，只往角落瞥了一眼。 # fx:add trait.calm 1
  「記住他的臉。」 # speaker:master
- -> night_talk

= night_talk
夜深了。雷震岳獨坐櫃台前，與師父對飲。 # break
「北邊禿鷲寨，這陣子不太平。」 # speaker:lei_zhenyue
「這趟押的是西涼城的貨。」 # speaker:lei_zhenyue
「明早就走，但願別出事。」 # speaker:lei_zhenyue
師父替他斟滿酒，沒有接話。
雷震岳瞥見樓梯口的{disciple_name}，咧嘴一笑。
「小傢伙，偷聽大人說話？過來！」
* [大大方方走過去行禮]
  {disciple_name}學著鏢師的樣子抱了抱拳。 # fx:add trait.steadfast 1
  雷震岳拍桌大笑：「好！有膽色！」
  「你師父教你什麼功夫？」
  師父替{disciple_name}答了兩個字：「劈柴。」
* [一溜煙跑回樓上裝睡]
  {disciple_name}三步併作兩步逃上了樓。 # fx:add trait.cunning 1
  樓下傳來大嗓門：「倒像隻小耗子！」
  師父難得地笑了一聲。
- -> raid

= raid
三更。風停了，四下靜得出奇。 # break
{disciple_name}被極輕的馬蹄聲驚醒。
窗縫外，院牆邊有火把在晃。
七、八條黑影翻過牆頭。
彎刀映著月光——是馬賊。
鏢師們白天喝多了，鼾聲如雷。
大車離賊人，不過十來步。
* [出手：抄起門閂，衝出去攔人]
  -> strike
* [報信：奔上樓叫醒雷總鏢頭]
  -> warn
* [藏貨：趁亂把貨箱拖進柴房]
  -> hide

= strike
{disciple_name}抄起門閂，從後門衝進院子。 # fx:set flag.ch06_choice 1 # fx:add favor.lei_zhenyue 5 # fx:add attr.courage 2 # fx:add trait.steadfast 2
「有賊——！」這一聲又尖又亮。
樓上的鼾聲停了，有人罵了一句。
正在解繩索的馬賊，猛地回過頭。
-> duel

= warn
{disciple_name}光著腳奔上樓，猛拍房門。 # fx:set flag.ch06_choice 2 # fx:add favor.lei_zhenyue 2 # fx:add trait.calm 2
「雷總鏢頭！馬賊進院子了！」
門內一聲暴喝，像睡夢裡劈下一道雷。
轉身時，樓梯口已堵著一條黑影。
-> duel

= hide
{disciple_name}貼著牆根溜到車旁。 # fx:set flag.ch06_choice 3 # fx:add favor.lei_zhenyue 3 # fx:add trait.cunning 2
貨箱沉得出奇，一口口拖進柴房。
再拿乾柴往上一堆，誰也看不出來。
第三口剛拖進門，迎面撞上一雙眼睛。
-> duel

= duel
那馬賊咧著黃牙，彎刀轉了個圈。
「哪來的小崽子？找死！」
刀光當頭劈下，勢大力沉。 # fight:horse_bandit
{fight_won:
  -> duel_won
- else:
  -> duel_lost
}

= duel_won
{disciple_name}側身讓過刀鋒，搶進一步。 # break # fx:add favor.lei_zhenyue 2 # fx:add inn.fame 1 # fx:set flag.ch06_won_duel true
這一步，是師父教劈柴時的步子。
彎刀噹啷落地。{disciple_name}的手，卻抖個不停。
-> aftermath

= duel_lost
刀背重重撞上肩頭，{disciple_name}摔倒在地。 # break
馬賊高舉彎刀——「住手！」
雷震岳一刀架開：「欺負孩子算什麼本事！」
-> aftermath

= aftermath
雷震岳大刀一出，馬賊再不敢戀戰。 # break
一聲呼哨，火把四散，蹄聲遠去。
{flag__ch06_choice == 3:柴房裡的貨箱，連封條都沒破。|鏢師們清點貨物，一件不少。}
牆根下，有人撿到一塊破布。
布上繡著一隻禿鷲。
「禿鷲寨。」雷震岳啐了一口。
{scout.told:
  晚飯時那個瘦漢，正是馬賊的探子。
  師父那句「記住他的臉」，原來是這個意思。
}
師父不知何時已站在廊下，提著燈。
他的目光，在{disciple_name}肩上停了停。
只說了三個字：「回去睡。」
* [挺起胸膛：「我沒給客棧丟臉。」]
  師父沒說好，也沒說不好。 # fx:add trait.steadfast 1
  只把燈塞進{disciple_name}手裡，轉身走了。
* [低頭應了聲「是」，乖乖回房]
  {disciple_name}抱膝坐在床上，一夜沒睡。 # fx:add trait.calm 1
  窗外那盞燈，也一直亮到天明。
* [追問：「師父，你剛才怎麼不出手？」]
  「掌櫃的只管收錢。」 # speaker:master # fx:add trait.carefree 1
  師父把右手攏進袖子，吹熄了燈。
- -> farewell

= farewell
天亮後，鏢隊整裝上路。 # break
雷震岳翻身上馬，朝{disciple_name}招手。
{flag__ch06_choice:
- 1: 「昨夜那一嗓子，有幾分膽色。」 # speaker:lei_zhenyue
- 2: 「機靈！不然老子還在夢裡砍人。」 # speaker:lei_zhenyue
- 3: 「貨保住了，算你一功。」 # speaker:lei_zhenyue
}
「想不想跟老子走鏢，見見世面？」 # speaker:lei_zhenyue
* [「想！」]
  雷震岳哈哈大笑，笑聲震得馬都退了一步。 # fx:add trait.carefree 1
  「好！等你再長高一個頭，來找我！」
* [轉頭去看師父]
  師父倚著門框，慢慢喝了一口酒。 # fx:add trait.calm 1
  「先把柴劈完。」
  雷震岳一愣，隨即放聲大笑。
  「你這師父，嘴比刀還硬！」
- {inn__facility__stable:
  「你家馬廄不錯，往後震遠的人就住這兒！」 # speaker:lei_zhenyue # fx:set flag.zhenyuan_regular true
}
銅鈴聲漸漸遠了。 # break
師父站在門口，望著北邊的山口。
很久，都沒有回頭。
那是禿鷲寨的方向。
-> END
