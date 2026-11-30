using System;
using System.Collections.Generic;

namespace Jianghu
{
    /// <summary>熟練度特性裡不是單純加數字的那些效果。</summary>
    [Flags]
    public enum Knack
    {
        None = 0,
        MoveOnHit = 1,    // 每回合第一次命中後多 2 點移動
        SweepFull = 2,    // 波及的傷害不減半
        OaKeen = 4,       // 借機攻擊命中 +2
        Unaware = 8,      // 對還沒發現自己的人多 1d4 傷害
        CritPush = 16,    // 會心時把對方震退 1 格
        CritTangle = 32,  // 會心時纏住對方（攻擊劣勢）
        CoverPierce = 64, // 無視 2 點掩蔽
        Quiet = 128,      // 這類護甲不再讓潛行有劣勢
    }

    /// <summary>某一項熟練度在某個階級給的加成。兵器與護甲共用這個結構，用不到的欄位留 0。</summary>
    public sealed class Perk
    {
        public string text;
        public int hit, dmg, crit, reach, range, critDice;   // 兵器：命中、傷害、會心門檻（正數表示更容易）、觸及、射程、會心骰倍數
        public int ac, stealth, move, jump, dexCap, steady;  // 護甲：防禦、潛行、移動、輕功、身法上限、被擊退少幾格
        public Knack knack;
    }

    /// <summary>
    /// 熟練度：凡是「做」的事都有一條，做得多就進階。
    /// 兵器十類（用它命中）、護甲四類與盾（穿著它挨打）、六項處世技能（做檢定）。武學與生活技能之後接上同一套。
    /// 每條五個階級：生疏、入門、熟練、精通、宗師；熟練以上每一階解鎖一個特性。
    /// </summary>
    public static class Mastery
    {
        public static readonly string[] RankNames = { "生疏", "入門", "熟練", "精通", "宗師" };
        /// <summary>升到各階級所需的熟練度。</summary>
        public static readonly int[] Need = { 0, 20, 80, 250, 700 };
        /// <summary>每個人最多幾項宗師。</summary>
        public const int MaxGrand = 3;
        /// <summary>生疏的減值：兵器命中、技能檢定各 −2；穿不慣的護甲命中 −1。</summary>
        public const int RawPenalty = 2;

        public static int RankOf(int pts)
        {
            int r = 0;
            for (int i = 1; i < Need.Length; i++) if (pts >= Need[i]) r = i;
            return r;
        }

        // ── 鍵 ──
        public static string Key(WeaponClass c) { return "W:" + (c == WeaponClass.None ? WeaponClass.Fist : c); } // 空手算拳腳
        public static string Key(ArmorClass c) { return "A:" + c; }
        public const string Shield = "A:Shield";
        public static string Key(Talent t) { return "T:" + t; }

        public static readonly WeaponClass[] Weapons = { WeaponClass.Sword, WeaponClass.Blade, WeaponClass.Polearm, WeaponClass.Dagger, WeaponClass.Blunt,
                                                          WeaponClass.Fist, WeaponClass.Flexible, WeaponClass.Thrown, WeaponClass.Bow, WeaponClass.Exotic };
        public static readonly ArmorClass[] Armors = { ArmorClass.Cloth, ArmorClass.Light, ArmorClass.Medium, ArmorClass.Heavy };
        public static readonly Talent[] Talents = { Talent.Athletics, Talent.Sleight, Talent.Persuade, Talent.Intimidate, Talent.Deceive, Talent.Perception };

        /// <summary>這一條的名稱（面板用）。</summary>
        public static string Name(string key)
        {
            if (key == Shield) return "盾";
            if (key.StartsWith("W:")) return Gears.Info((WeaponClass)Enum.Parse(typeof(WeaponClass), key.Substring(2))).name;
            if (key.StartsWith("A:")) return Gears.ArmorNames[(int)(ArmorClass)Enum.Parse(typeof(ArmorClass), key.Substring(2))];
            if (key.StartsWith("T:")) return Gears.TalentName((Talent)Enum.Parse(typeof(Talent), key.Substring(2)));
            return key;
        }

        // ── 特性表：每條三個，依序是熟練、精通、宗師 ──
        static readonly Dictionary<string, Perk[]> perks = new Dictionary<string, Perk[]>();

        static void W(WeaponClass c, Perk a, Perk b, Perk g) { perks[Key(c)] = new[] { a, b, g }; }
        static void A(string key, Perk a, Perk b, Perk g) { perks[key] = new[] { a, b, g }; }

        static Mastery()
        {
            W(WeaponClass.Sword, new Perk { crit = 1, text = "會心門檻 −1" }, new Perk { hit = 1, text = "命中 +1" }, new Perk { knack = Knack.MoveOnHit, text = "每回合第一次命中後多 2 點移動" });
            W(WeaponClass.Blade, new Perk { dmg = 1, text = "傷害 +1" }, new Perk { knack = Knack.SweepFull, text = "橫掃波及的傷害不減半" }, new Perk { critDice = 1, text = "會心時傷害骰再多一倍" });
            W(WeaponClass.Polearm, new Perk { hit = 1, text = "命中 +1" }, new Perk { knack = Knack.OaKeen, text = "借機攻擊命中 +2" }, new Perk { reach = 1, text = "觸及 +1 格" });
            W(WeaponClass.Dagger, new Perk { crit = 1, text = "會心門檻 −1" }, new Perk { knack = Knack.Unaware, text = "對還沒發現你的人多 1d4 傷害" }, new Perk { crit = 1, text = "會心門檻再 −1" });
            W(WeaponClass.Blunt, new Perk { dmg = 1, text = "傷害 +1" }, new Perk { knack = Knack.CritPush, text = "會心時把對方震退 1 格" }, new Perk { hit = 1, dmg = 1, text = "命中 +1、傷害 +1" });
            W(WeaponClass.Fist, new Perk { dmg = 1, text = "傷害 +1" }, new Perk { hit = 1, text = "命中 +1" }, new Perk { knack = Knack.CritPush, dmg = 1, text = "傷害 +1；會心時把對方震退 1 格" });
            W(WeaponClass.Flexible, new Perk { hit = 1, text = "命中 +1" }, new Perk { reach = 1, text = "觸及 +1 格" }, new Perk { knack = Knack.CritTangle, text = "會心時纏住對方（攻擊劣勢）" });
            W(WeaponClass.Thrown, new Perk { crit = 1, text = "會心門檻 −1" }, new Perk { range = 1, text = "射程 +1" }, new Perk { dmg = 1, hit = 1, text = "命中 +1、傷害 +1" });
            W(WeaponClass.Bow, new Perk { hit = 1, text = "命中 +1" }, new Perk { range = 1, text = "射程 +1" }, new Perk { knack = Knack.CoverPierce, text = "無視 2 點掩蔽" });
            W(WeaponClass.Exotic, new Perk { hit = 1, text = "命中 +1" }, new Perk { dmg = 1, text = "傷害 +1" }, new Perk { crit = 1, text = "會心門檻 −1" });

            A(Key(ArmorClass.Cloth), new Perk { stealth = 1, text = "潛行 +1" }, new Perk { jump = 1, text = "輕功 +1" }, new Perk { ac = 1, text = "防禦 +1" });
            A(Key(ArmorClass.Light), new Perk { stealth = 1, text = "潛行 +1" }, new Perk { ac = 1, text = "防禦 +1" }, new Perk { move = 1, text = "移動 +1" });
            A(Key(ArmorClass.Medium), new Perk { dexCap = 1, text = "身法上限 +1" }, new Perk { ac = 1, text = "防禦 +1" }, new Perk { knack = Knack.Quiet, text = "中甲不再讓潛行有劣勢" });
            A(Key(ArmorClass.Heavy), new Perk { move = 1, text = "移動 +1（抵銷重甲的遲緩）" }, new Perk { steady = 1, text = "被擊退少 1 格" }, new Perk { knack = Knack.Quiet, text = "重甲不再讓潛行有劣勢" });
            A(Shield, new Perk { knack = Knack.Quiet, text = "盾不再讓潛行有劣勢" }, new Perk { ac = 1, text = "防禦 +1" }, new Perk { steady = 1, text = "被擊退少 1 格" });
        }

        /// <summary>這一條在第 rank 階（2 熟練、3 精通、4 宗師）解鎖的特性；沒有回傳 null。</summary>
        public static Perk PerkAt(string key, int rank)
        {
            Perk[] list;
            return rank >= 2 && rank <= 4 && perks.TryGetValue(key, out list) ? list[rank - 2] : null;
        }

        /// <summary>各階級的技能檢定加值：生疏 −2、入門 0、熟練 +熟練加值、精通再 +2、宗師再 +4。</summary>
        public static int TalentBonus(int rank, int prof)
        {
            return rank == 0 ? -RawPenalty : rank == 1 ? 0 : prof + (rank - 2) * 2;
        }

        /// <summary>
        /// 一個人開局的底子：常見的六類兵器入門；軟兵、暗器、弓弩、奇門沒練過是生疏；門派擅長的離熟練只差一點。
        /// 布衣、輕甲誰都穿得慣；中甲、重甲、盾看門派。原本就有熟練的技能從「熟練」起，其餘入門。
        /// </summary>
        public static void Init(Unit u)
        {
            u.mastery.Clear();
            var sect = Sect.Of(u);
            foreach (var c in Weapons)
            {
                bool rare = c == WeaponClass.Flexible || c == WeaponClass.Thrown || c == WeaponClass.Bow || c == WeaponClass.Exotic;
                u.mastery[Key(c)] = sect.Favors(c) ? 60 : rare ? 0 : Need[1];
            }
            foreach (var a in Armors) u.mastery[Key(a)] = a <= sect.armor ? (a == sect.armor && a >= ArmorClass.Medium ? 60 : Need[1]) : 0;
            u.mastery[Shield] = sect.armor >= ArmorClass.Medium ? Need[1] : 0;
            InitTalents(u);
        }

        /// <summary>依目前的技能熟練（出身可能改過）重設六項處世技能的起點。只在出戰前呼叫。</summary>
        public static void InitTalents(Unit u)
        {
            foreach (var t in Talents) u.mastery[Key(t)] = (u.talents & t) != 0 ? Need[2] : Need[1];
        }
    }

    public sealed partial class Battle
    {
        /// <summary>做事會不會累積熟練度（需要固定數值的測試可以關掉）。</summary>
        public bool training = TrainingDefault;
        /// <summary>新開的戰局預設會不會累積熟練度（自動測試裡要固定數值的情境先關掉）。</summary>
        public static bool TrainingDefault = true;

        /// <summary>
        /// u 的某一條熟練度增加 amount（悟性每點調整值 ±5%，門派擅長的 +25%）。
        /// 只有我方會累積。跨過門檻就進階：戰報提示，並重算裝備帶來的數值。
        /// </summary>
        public void Train(Unit u, string key, int amount)
        {
            if (!training || u == null || u.team != 0 || amount <= 0 || !u.alive) return;
            int pct = 100 + u.Mod(Stat.Int) * 5 + (key.StartsWith("W:") && Sect.Of(u).Favors((WeaponClass)Enum.Parse(typeof(WeaponClass), key.Substring(2))) ? 25 : 0);
            int carry;
            u.masteryCarry.TryGetValue(key, out carry);
            carry += amount * pct;
            int gain = carry / 100;
            u.masteryCarry[key] = carry - gain * 100;
            if (gain <= 0) return;
            int before;
            u.mastery.TryGetValue(key, out before);
            int after = before + gain;
            // 宗師最多三項：名額滿了就停在宗師的門檻前
            if (Mastery.RankOf(before) < 4 && Mastery.RankOf(after) >= 4 && u.Grandmasteries >= Mastery.MaxGrand) after = Mastery.Need[4] - 1;
            u.mastery[key] = after;
            int r0 = Mastery.RankOf(before), r1 = Mastery.RankOf(after);
            if (r1 <= r0) return;
            var perk = Mastery.PerkAt(key, r1);
            Log("<color=#FFE08A>" + N(u) + " 的「" + Mastery.Name(key) + "」進到" + Mastery.RankNames[r1] + "！</color>" + (perk != null ? perk.text + "。" : ""));
            Emit(new Ev { type = EvType.Buff, a = u, text = Mastery.Name(key) + Mastery.RankNames[r1] });
            u.RefreshGear();
        }
    }
}
