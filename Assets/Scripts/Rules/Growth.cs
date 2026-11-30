using System;
using System.Collections.Generic;

namespace Jianghu
{
    /// <summary>專長：升到第 4、8 級時可以選一個（或改拿屬性 2 點）。</summary>
    [Flags]
    public enum Feat { None = 0, IronBones = 1, Alert = 2, Nimble = 4, Fleet = 8, Tough = 16, QuickHands = 32, Keen = 64, Herbalist = 128 }

    /// <summary>出身：入江湖以前是做什麼的。給兩項技能熟練、一件隨身物品、一個小長處。</summary>
    public sealed class Origin
    {
        public string name, desc, perk;
        public Talent talents;
        public Item item;                 // 開局多帶的一件東西
        public int silver;                // 開局多帶的銀兩
        public int bag, stealth, perception, heal, xpPct; // 長處：行囊格數、潛行、警覺、用藥回復、歷練加成（%）

        public static readonly Origin Escort = new Origin { name = "鏢師", desc = "走南闖北押過鏢。", talents = Talent.Athletics | Talent.Intimidate, item = Item.Salve, bag = 1, perk = "行囊多 1 格" };
        public static readonly Origin Healer = new Origin { name = "郎中", desc = "懸壺濟世的遊方郎中。", talents = Talent.Perception | Talent.Persuade, item = Item.Antidote, heal = 2, perk = "用藥多回復 2 點氣血" };
        public static readonly Origin Hunter = new Origin { name = "獵戶", desc = "在深山裡追過虎豹。", talents = Talent.Perception | Talent.Athletics, item = Item.Caltrops, perception = 1, perk = "警覺 +1" };
        public static readonly Origin Scholar = new Origin { name = "書生", desc = "讀過幾年書，屢試不第。", talents = Talent.Persuade | Talent.Deceive, item = Item.QiPill, xpPct = 10, perk = "全隊歷練 +10%" };
        public static readonly Origin Beggar = new Origin { name = "乞兒", desc = "街頭巷尾討生活。", talents = Talent.Sleight | Talent.Deceive, item = Item.Lime, stealth = 1, perk = "潛行 +1" };
        public static readonly Origin Noble = new Origin { name = "世家子弟", desc = "家道中落的名門之後。", talents = Talent.Persuade | Talent.Intimidate, item = Item.QiPill, silver = 30, perk = "開局多 30 兩銀子" };

        public static readonly Origin[] All = { Escort, Healer, Hunter, Scholar, Beggar, Noble };

        public static Origin Find(string name)
        {
            foreach (var o in All) if (o.name == name) return o;
            return null;
        }
    }

    /// <summary>門派：決定每升一級加多少氣血與內力。</summary>
    public sealed class Sect
    {
        public string name, desc;
        public int hp, qi;

        public WeaponClass[] favored = new WeaponClass[0];  // 擅長的兵器：熟練度起點高、長得快
        public ArmorClass armor = ArmorClass.Light;          // 穿得慣的最重護甲

        public bool Favors(WeaponClass c) { return Array.IndexOf(favored, c) >= 0; }

        public static readonly Sect Sword = new Sect { name = "劍宗", desc = "以劍為宗，身法靈動。", hp = 6, qi = 2, favored = new[] { WeaponClass.Sword }, armor = ArmorClass.Light };
        public static readonly Sect Outer = new Sect { name = "外家", desc = "橫練筋骨，以力破巧。", hp = 8, qi = 1, favored = new[] { WeaponClass.Fist, WeaponClass.Blunt }, armor = ArmorClass.Heavy };
        public static readonly Sect Hidden = new Sect { name = "暗器門", desc = "袖裡乾坤，出手無聲。", hp = 5, qi = 2, favored = new[] { WeaponClass.Thrown, WeaponClass.Dagger }, armor = ArmorClass.Light };
        public static readonly Sect None = new Sect { name = "無門無派", desc = "", hp = 5, qi = 1 };

        public static Sect Of(Unit u) { return u.cls == "劍客" ? Sword : u.cls == "力士" ? Outer : u.cls == "暗器" ? Hidden : None; }
    }

    /// <summary>等級、歷練、專長的表。</summary>
    public static class Growth
    {
        public const int MaxLevel = 10;
        /// <summary>升到第 n 級需要的累計歷練（索引 n − 1）。</summary>
        public static readonly int[] XpFor = { 0, 100, 250, 450, 700, 1000, 1400, 1900, 2500, 3200 };
        /// <summary>完成一個任務的歷練。</summary>
        public const int QuestXp = 50;
        /// <summary>自訂屬性時的總點數；自訂時單項最高 15，之後加點最高 20。</summary>
        public const int BuyPoints = 27, BuyCap = 15, StatCap = 20;

        public static readonly Feat[] Feats = { Feat.IronBones, Feat.Alert, Feat.Nimble, Feat.Fleet, Feat.Tough, Feat.QuickHands, Feat.Keen, Feat.Herbalist };
        public static readonly string[] FeatNames = { "鐵骨", "眼觀六路", "輕身", "健步", "強韌", "快手", "破綻", "藥理" };
        public static readonly string[] FeatNotes =
        {
            "摔傷減半；摔死的高度多 2 層。",
            "不會措手不及；警覺 +2。",
            "輕功 +1。",
            "移動 +1。",
            "每一級多 2 點氣血（已有的等級也算）。",
            "取用道具只花附加動作。",
            "手上兵器的基本攻擊更容易打出會心（門檻 −1）。",
            "用藥多回復 2 點氣血。",
        };

        public static int IndexOf(Feat f) { return Array.IndexOf(Feats, f); }
        public static string Name(Feat f) { return FeatNames[IndexOf(f)]; }
    }

    /// <summary>人物的成長：歷練、升級、專長、加點、出身。歷練與等級是全隊共用的。</summary>
    public sealed partial class Battle
    {
        /// <summary>全隊累計的歷練。</summary>
        public int xp;
        /// <summary>全隊的等級。</summary>
        public int level = 1;
        readonly List<string> questPaid = new List<string>();
        bool originsApplied;

        /// <summary>再升一級還差多少歷練；已經滿級回傳 0。</summary>
        public int XpToNext { get { return level >= Growth.MaxLevel ? 0 : Growth.XpFor[level] - xp; } }

        /// <summary>全隊得到歷練；夠了就升級（可能連升）。</summary>
        public void GainXp(int n, string why)
        {
            if (n <= 0) return;
            int pct = 0;
            foreach (var u in units) if (u.team == 0 && u.origin != null && u.origin.xpPct > pct) pct = u.origin.xpPct;
            n = n * (100 + pct) / 100;
            xp += n;
            Log("<color=#9FE0C0>歷練 +" + n + "（" + why + "）" + (level < Growth.MaxLevel ? "，再 " + Math.Max(0, XpToNext) + " 升級" : "") + "。</color>");
            while (level < Growth.MaxLevel && xp >= Growth.XpFor[level]) LevelUp();
        }

        void LevelUp()
        {
            level++;
            bool pick = level == 4 || level == 8;
            Log("<color=#FFE08A>全隊升到第 " + level + " 級！</color>" + (pick ? "每人可以選一個專長，或屬性加 2 點（按 C 開人物面板）。" : ""));
            foreach (var u in units)
            {
                if (u.team != 0) continue;
                var s = Sect.Of(u);
                int hp = Math.Max(1, s.hp + u.Mod(Stat.Con)) + ((u.feats & Feat.Tough) != 0 ? 2 : 0);
                u.level = level;
                u.maxHp += hp; u.maxQi += s.qi;
                if (u.alive) { u.hp += hp; u.qi += s.qi; }
                if (pick) u.picks++;
                u.RefreshGear();
                if (u.alive) Emit(new Ev { type = EvType.Buff, a = u, text = "升級" });
            }
        }

        /// <summary>已完成的任務發放歷練（每個任務一次）。畫面層在每次事件播完後呼叫。</summary>
        public void PayQuests()
        {
            if (Indoors) return;
            foreach (var q in Quests())
                if (q.Done && !questPaid.Contains(q.title)) { questPaid.Add(q.title); GainXp(Growth.QuestXp, "完成「" + q.title + "」"); }
        }

        // ───────── 出身 ─────────

        /// <summary>現在還能不能改出身與重新分配屬性（出戰之前）。</summary>
        public bool CanReroll { get { return !started; } }

        /// <summary>設定出身（null 表示維持原本的設定）。出戰前才能改；技能熟練改成出身給的那兩項。</summary>
        public bool SetOrigin(Unit u, Origin o)
        {
            if (!CanReroll || u.team != 0) return false;
            u.origin = o;
            u.talents = o != null ? o.talents : u.bornTalents;
            Mastery.InitTalents(u);
            return true;
        }

        // 出戰時：出身帶來的隨身物品與銀兩（只發一次）
        void ApplyOrigins()
        {
            if (originsApplied) return;
            originsApplied = true;
            foreach (var u in units)
            {
                if (u.team != 0 || u.origin == null) continue;
                if (u.origin.item != null) Give(u, u.origin.item);
                silver += u.origin.silver;
            }
        }

        // ───────── 屬性 ─────────

        // 根骨調整值變了：每一級補上（或扣掉）差額的氣血
        void SetStat(Unit u, int s, int v)
        {
            int before = u.Mod(Stat.Con);
            u.stats[s] = v;
            int diff = (u.Mod(Stat.Con) - before) * u.level;
            if (diff != 0) { u.maxHp = Math.Max(1, u.maxHp + diff); u.hp = Math.Max(1, Math.Min(u.maxHp, u.hp + diff)); }
        }

        /// <summary>把屬性重設為全 8，另給 27 點自行分配（出戰前才行）。</summary>
        public bool ResetStats(Unit u)
        {
            if (!CanReroll || u.team != 0) return false;
            for (int i = 0; i < 6; i++) SetStat(u, i, 8);
            u.statPoints = Growth.BuyPoints;
            u.custom = true;
            return true;
        }

        /// <summary>這項屬性加 1 要花幾點；不能再加回傳 0。自訂時 13 以上每點要 2 點，最高 15；之後加點最高 20。</summary>
        public int StatCost(Unit u, Stat s)
        {
            int v = u.stats[(int)s];
            bool buying = u.custom && !started;
            if (v >= (buying ? Growth.BuyCap : Growth.StatCap)) return 0;
            int cost = buying && v >= 13 ? 2 : 1;
            return u.statPoints >= cost ? cost : 0;
        }

        public bool RaiseStat(Unit u, Stat s)
        {
            int cost = StatCost(u, s);
            if (cost <= 0 || u.team != 0) return false;
            u.statPoints -= cost;
            SetStat(u, (int)s, u.stats[(int)s] + 1);
            u.RefreshGear();
            return true;
        }

        // ───────── 升級獎勵 ─────────

        /// <summary>用一次升級獎勵換屬性 2 點。</summary>
        public bool TakeStatPoints(Unit u)
        {
            if (u.picks <= 0 || u.team != 0) return false;
            u.picks--;
            u.statPoints += 2;
            Log(N(u) + " 選了屬性加 2 點。");
            return true;
        }

        /// <summary>用一次升級獎勵學一個專長。</summary>
        public bool TakeFeat(Unit u, Feat f)
        {
            if (u.picks <= 0 || u.team != 0 || (u.feats & f) != 0 || Growth.IndexOf(f) < 0) return false;
            u.picks--;
            u.feats |= f;
            if (f == Feat.Tough) { u.maxHp += 2 * u.level; if (u.alive) u.hp += 2 * u.level; }
            u.RefreshGear();
            if (u.moveLeft > 0 && f == Feat.Fleet && active == u) u.moveLeft++;
            Log(N(u) + " 學會專長「" + Growth.Name(f) + "」：" + Growth.FeatNotes[Growth.IndexOf(f)]);
            Emit(new Ev { type = EvType.Buff, a = u, text = Growth.Name(f) });
            return true;
        }
    }
}
