namespace Jianghu
{
    public sealed class Unit
    {
        public int id;
        public string name, cls;
        public int team; // 0 我方、1 敵方
        public Look look;
        public int[] stats;
        public int hp, maxHp, qi, maxQi;
        public int armor, move, jump;   // 由裝備算出來的現值（見 RefreshGear）
        public int baseMove, baseJump;  // 不含裝備的基礎值
        public Skill[] skills;          // 第 0 個永遠是手上兵器的基本攻擊，其後是自己的武學
        public Skill[] arts = new Skill[0]; // 自己的武學（不含基本攻擊）

        // 裝備與行囊
        public readonly Gear[] gear = new Gear[Gears.SlotCount];
        public readonly System.Collections.Generic.List<ItemStack> bag = new System.Collections.Generic.List<ItemStack>();
        public Outfit baseOutfit;       // 原本穿的衣服款式（脫掉鎧甲時換回這個）
        public int dexCap = 99;         // 護甲對身法加值的上限
        public bool noisy;              // 身上有會發出聲響或沉重的裝備：潛行有劣勢
        public int gearStealth, gearPerception;

        public Gear Weapon { get { return gear[(int)Slot.MainHand]; } }
        public WeaponClass WeaponClass { get { return Weapon != null ? Weapon.cls : WeaponClass.Fist; } }
        /// <summary>行囊格數：基本 6 格，腰間的囊袋可以再加。</summary>
        public int BagSize { get { int n = 6 + (origin != null ? origin.bag : 0); foreach (var g in gear) if (g != null) n += g.bag; return n; } }

        /// <summary>裝備對某項技能檢定的加成。</summary>
        public int GearSkill(Talent t)
        {
            int n = 0;
            foreach (var g in gear) if (g != null && (g.skill & t) != 0) n += g.skillBonus;
            return n;
        }

        /// <summary>
        /// 裝備有變動時呼叫：重算防禦、移動、輕功、潛行與警覺加成，
        /// 並依手上的兵器產生基本攻擊（種類決定範圍、會心、傷害，個別兵器可再增減）。
        /// </summary>
        public void RefreshGear()
        {
            armor = 0; dexCap = 99; noisy = false; gearStealth = 0; gearPerception = 0;
            move = baseMove; jump = baseJump;
            // 熟練度的特性：兵器看手上那一類，護甲看上身那一件與副手的盾
            wp = new Perk(); ap = new Perk();
            Perk upPerk = new Perk(), shPerk = new Perk();
            AddPerks(WeaponKey, wp);
            var upper = gear[(int)Slot.Upper]; var offhand = gear[(int)Slot.OffHand];
            if (upper != null && upper.armorClass != ArmorClass.None) AddPerks(Mastery.Key(upper.armorClass), upPerk);
            if (offhand != null && !offhand.IsWeapon && offhand.armorClass != ArmorClass.None) AddPerks(Mastery.Shield, shPerk);
            ap.ac = upPerk.ac + shPerk.ac; ap.stealth = upPerk.stealth; ap.move = upPerk.move; ap.jump = upPerk.jump; ap.dexCap = upPerk.dexCap; ap.steady = upPerk.steady + shPerk.steady;
            foreach (var g in gear)
            {
                if (g == null) continue;
                armor += g.armor;
                if (g.dexCap < dexCap) dexCap = g.dexCap;
                // 上身那一類練到不再有聲響：同一類的每一件（裙甲、鐵靴、頭盔）都算；盾另外看盾的熟練度
                bool shield = g == offhand && !g.IsWeapon;
                bool quiet = shield ? (shPerk.knack & Knack.Quiet) != 0
                                    : upper != null && g.armorClass == upper.armorClass && (upPerk.knack & Knack.Quiet) != 0;
                if ((g.noisy && !quiet) || g.heavy) noisy = true;
                move += g.move; jump += g.jump;
                gearStealth += g.stealth; gearPerception += g.perception;
            }
            if (Has(Feat.Fleet)) move++;
            if (Has(Feat.Nimble)) jump++;
            move += ap.move; jump += ap.jump;
            if (dexCap < 99) dexCap += ap.dexCap;
            if (move < 1) move = 1;

            var w = Weapon;
            var cls = w != null ? w.cls : WeaponClass.None; // 沒拿兵器就是空手
            var info = Gears.Info(cls);
            int mod = w != null ? w.reachMod : 0;
            var strike = new Skill
            {
                name = w != null ? w.name : "空手", kind = SkillKind.Attack, basic = true,
                melee = info.range == 0 && (w == null || w.range == 0),
                range = w != null && w.range > 0 ? w.range + wp.range : info.range > 0 ? System.Math.Max(2, info.range + mod + wp.range) : 0,
                reach = info.range == 0 ? System.Math.Max(1, info.reach + mod + wp.reach) : 1,
                fx = w != null ? w.fx : GearFx.None,
                ability = info.ability, dmg = w != null && w.dmg.n > 0 ? w.dmg : info.dmg,
                critMin = info.critMin - (Has(Feat.Keen) ? 1 : 0) - wp.crit, critDice = info.critDice + wp.critDice, sweep = info.sweep,
            };
            strike.desc = Gears.Summary(w) + (info.note.Length > 0 ? "。" + info.note : "") + (w != null && w.Named ? " ★" + Gears.FxText[(int)w.fx] + "。" : "");
            var list = new Skill[arts.Length + 1];
            list[0] = strike;
            System.Array.Copy(arts, 0, list, 1, arts.Length);
            skills = list;
        }

        public int x, y, z;
        public int fx = 1, fy; // 面向（八方位）：決定視野扇形，也決定哪一邊算背後
        public bool alive = true;
        public int init;

        // 本回合資源
        public int moveLeft;
        public bool actionLeft, bonusLeft;

        // 狀態
        public bool guard; // 金鐘罩
        public bool light; // 梯雲縱
        public bool stun;  // 定身

        // 駐守位置與面向：沒有敵蹤時回到這裡張望
        public int homeCell = -1, homeFx, homeFy;
        public int scan; // 張望的節拍

        // 對方陣營對這個單位的掌握（同陣營共享）
        public int knownCell = -1; // 對方最後一次確知的位置；-1 表示行蹤不明
        public int knownAt;        // 那是第幾輪的事
        public bool inSight;       // 此刻正被對方某人看著

        // 潛行、突襲、借機攻擊
        public bool sneak;               // 擅長潛行（潛行檢定加熟練）
        public int stealth;              // 本回合的潛行擲骰（自己回合開始時擲）
        public bool stealthTold;         // 本回合已在戰報提過潛行成功
        public bool surprised;           // 措手不及：跳過下一個回合
        public bool ambushed;            // 已被偷襲過（措手不及每場只發生一次）
        public bool reactionLeft = true; // 反應：每輪一次借機攻擊

        // 技能、互動、士氣
        public Talent talents;         // 技能熟練
        public bool boss;              // 頭目：不會投降、不受士氣影響
        public bool freeLeft = true;   // 每回合一次的隨手互動（開箱）
        public int fright;             // 膽寒：大於 0 時攻擊有劣勢，每逢自己回合開始減 1
        public bool fled;              // 已投降或潰逃（離開戰場，不算陣亡）
        public int defied;             // 哪些人的喝令對他已經無效（依喝令者 id 的位元）

        // 狀態（數字是剩餘回合，每逢自己回合開始減 1）
        public int blind;   // 目盲：攻擊劣勢、被攻擊有優勢、只看得到身邊一格
        public int poison;  // 中毒：每回合開始受 1d4，再擲根骨豁免，成功則解除
        public int bleed;   // 流血：每回合開始受 1d4
        public int tangle;  // 纏繞：攻擊劣勢
        public int bless;   // 祈福：命中 +2
        public bool ran;    // 自由行動時上一次移動是用跑的：潛行 −5
        public bool venom;  // 兵器上抹了毒：下一次命中使對方中毒
        public int burn;    // 燒傷：每回合開始受 1d4
        public bool down;   // 重傷倒地：還沒死，可以救（此時 alive 為 false）
        public int downOk, downFails; // 撐住檢定的成功與失敗次數
        public int wounds, woundLoss; // 傷勢的處數，以及因此扣掉的氣血上限（治好時加回來）
        public int hone;    // 兵器磨利過：傷害 +hone（鐵匠鋪）
        public int mend;    // 衣甲縫補加襯：防禦 +mend（繡坊）

        // 成長（我方用）：等級是全隊共用的，這裡存一份方便計算
        public int level = 1;
        public Origin origin;        // 出身；null 表示沿用原本的設定
        public Talent bornTalents;   // 原本的技能熟練（改回「沒有出身」時還原）
        public Feat feats;           // 已學的專長
        public int picks;            // 還沒用掉的升級獎勵（專長或屬性 2 點）
        public int statPoints;       // 還沒分配的屬性點
        public bool custom;          // 屬性是自己分配的（出戰前可以繼續調）
        public int xpValue;          // 被擊敗時給對方的歷練（敵人用）

        /// <summary>熟練加值：1～4 級 +2，5～8 級 +3，9 級以上 +4。</summary>
        public int Prof { get { return 2 + (level - 1) / 4; } }
        public bool Has(Feat f) { return (feats & f) != 0; }

        // 熟練度（見 Mastery）：鍵 → 點數
        public readonly System.Collections.Generic.Dictionary<string, int> mastery = new System.Collections.Generic.Dictionary<string, int>();
        public readonly System.Collections.Generic.Dictionary<string, int> masteryCarry = new System.Collections.Generic.Dictionary<string, int>(); // 各條還沒湊滿 1 點的零頭（百分之一點），不存檔
        public Perk wp = new Perk(), ap = new Perk(); // 手上兵器、身上護甲與盾目前生效的熟練度特性加總（RefreshGear 算出來）
        public bool surged;          // 本回合已經拿過「命中後多 2 點移動」

        /// <summary>某一條熟練度的階級（0 生疏～4 宗師）。敵人沒有紀錄的一律當入門：沒有加成也沒有減值。</summary>
        public int MRank(string key) { int p; return mastery.TryGetValue(key, out p) ? Mastery.RankOf(p) : team == 0 ? 0 : 1; }
        public int MPoints(string key) { int p; mastery.TryGetValue(key, out p); return p; }
        public int Grandmasteries { get { int n = 0; foreach (var kv in mastery) if (Mastery.RankOf(kv.Value) >= 4) n++; return n; } }
        public string WeaponKey { get { return Mastery.Key(WeaponClass); } }

        // 把 key 這一條已解鎖的特性加進 sum
        void AddPerks(string key, Perk sum)
        {
            int r = MRank(key);
            for (int k = 2; k <= r; k++)
            {
                var p = Mastery.PerkAt(key, k);
                if (p == null) continue;
                sum.hit += p.hit; sum.dmg += p.dmg; sum.crit += p.crit; sum.reach += p.reach; sum.range += p.range; sum.critDice += p.critDice;
                sum.ac += p.ac; sum.stealth += p.stealth; sum.move += p.move; sum.jump += p.jump; sum.dexCap += p.dexCap; sum.steady += p.steady;
                sum.knack |= p.knack;
            }
        }

        /// <summary>手上的兵器還很生疏（命中 −2）。</summary>
        public bool RawWeapon { get { return MRank(WeaponKey) == 0; } }
        /// <summary>身上有穿不慣的中甲、重甲或盾（命中 −1）。</summary>
        public bool RawArmor
        {
            get
            {
                var up = gear[(int)Slot.Upper]; var off = gear[(int)Slot.OffHand];
                return (up != null && up.armorClass >= ArmorClass.Medium && MRank(Mastery.Key(up.armorClass)) == 0)
                    || (off != null && !off.IsWeapon && off.armorClass != ArmorClass.None && MRank(Mastery.Shield) == 0);
            }
        }

        // 性情與逃跑（敵人用）
        public AiKind ai;
        public int silver;      // 身上的銀兩
        public bool shaken;     // 已經因為傷重檢定過一次膽氣（每人一次）
        public bool fleeing;    // 正在逃跑：自己的回合只顧著往外跑，跑出視線或地圖邊緣就離開戰場
        public int fleeTurns;   // 已經逃了幾個回合

        /// <summary>攀爬上限（層）：穿著重甲爬不了岩壁，其餘的人可以攀上 8 層以內的壁面。</summary>
        public int Climb { get { var up = gear[(int)Slot.Upper]; return up != null && up.armorClass == ArmorClass.Heavy ? 0 : 8; } }

        /// <summary>被動警覺：10 + 定力調整值。</summary>
        public int Passive { get { return 10 + Mod(Stat.Wis) + (team == 0 ? Mastery.TalentBonus(MRank(Mastery.Key(Talent.Perception)), Prof) : (talents & Talent.Perception) != 0 ? Prof : 0) + (Has(Feat.Alert) ? 2 : 0) + (origin != null ? origin.perception : 0) + gearPerception; } }
        /// <summary>潛行加值：身法調整值，擅長者再加熟練。</summary>
        public int StealthBonus { get { return Mod(Stat.Dex) + (sneak ? Prof : 0) + (origin != null ? origin.stealth : 0) + gearStealth + ap.stealth; } }
        /// <summary>身上有重甲、鐵器或沉重的兵器：潛行有劣勢。</summary>
        public bool Clanky { get { return noisy; } }

        public int Mod(Stat s) { return Dice.Mod(stats[(int)s]); }
        public int Ac { get { return 10 + System.Math.Min(Mod(Stat.Dex), dexCap) + armor + mend + ap.ac + (guard ? 4 : 0); } }
        public int Jump { get { return jump + (light ? 3 : 0); } }
    }
}
