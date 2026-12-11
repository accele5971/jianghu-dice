// 日常事件（客人事件）：官差盤查（05_客棧經營「客人事件範例」）
// 觸發：打雜時段結束、店規為江湖規矩（inn.policy = jianghu_rules）、本月有邪道中人住店（inn.guest.evil_guest）。
// 照實指認：無條件（俠義值 +1、陸青衫好感 +3、名聲 −3；邪道中人一季內不再上門 flag.evil_guest_banned_until_month）
// 替客人遮掩：魅力 30 判定（成功：狡黠 +2、邪道值 +1、銀兩 +50；失敗：銀兩 −30、陸青衫好感 −5）
// 帶客人從地窖離開：需已建地窖密室 inn.facility.secret_cellar（灑脫 +2、名聲 +2；已結識夜曇時夜曇好感 +2）

=== daily_officer_inspection ===
兩名官差推門進來，手裡攤著一張通緝畫像。
「這人見過沒有？」
{disciple_name}瞄了一眼，心頭一跳。
畫上的人，此刻就住在二樓的客房裡。
* [照實指認]
  {disciple_name}抬手指了指樓上。 # fx:add align.chivalry 1 # fx:add favor.lu_qingshan 3 # fx:add inn.fame -3 # fx:set flag.evil_guest_banned_until_month {time__month + 3}
  官差衝上樓，一陣乒乓過後，把人押了下來。
  大堂裡的客人交頭接耳，有幾桌結了帳就走。
* [替客人遮掩]
  {attr__charm >= 30:
    {disciple_name}笑著給官差斟茶，一面說畫上的人往西涼城去了。 # fx:add trait.cunning 2 # fx:add align.evil 1 # fx:add res.silver 50
    官差喝完茶，罵罵咧咧地出門往西追。
    當夜，二樓的客人悄悄在櫃台上留下一包銀子。
  - else:
    {disciple_name}說話結結巴巴，眼睛直往樓上飄。 # fx:add res.silver -30 # fx:add favor.lu_qingshan -5
    官差冷笑一聲，搜了二樓，人早已跳窗跑了。
    「窩藏要犯，罰銀三十兩！」
  }
* {inn__facility__secret_cellar} [帶客人從地窖離開]
  {disciple_name}上樓叩門，領著客人從後廚的地窖鑽了出去。 # fx:add trait.carefree 2 # fx:add inn.fame 2
  官差搜遍整間客棧，連根頭髮都沒找著。
  {flag__met_ye_tan:
    幾天後，屋頂上傳來一聲銀鈴，窗台上多了一枝紅梅。 # fx:add favor.ye_tan 2
  }
- -> END
