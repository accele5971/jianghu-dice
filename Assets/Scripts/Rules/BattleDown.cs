using System;
using System.Collections.Generic;

namespace Jianghu
{
    /// <summary>
    /// 戰鬥的第二批規則：戰後續玩、重傷倒地與救治、傷勢、燒傷、反應動作（招架、接暗器）、難度。
    /// 這些都由開關控制，預設關閉（純規則的情境測試沿用舊行為），實際遊玩時由畫面層打開。
    /// </summary>
    public sealed partial class Battle
    {
        // ───────── 開關 ─────────

        /// <summary>戰後續玩：主地圖上的敵人清空後不結束遊戲，回到自由行動。</summary>
        public bool playOn;
        /// <summary>手下留情：我方氣血歸零先重傷倒地，可以被救起，而不是當場死亡。</summary>
        public bool mercy;
        /// <summary>反應動作：招架與接暗器。</summary>
        public bool reactions;
        /// <summary>主地圖的敵人已經清空過（戰後續玩時代替 over == 1）。</summary>
        public bool cleared;

        /// <summary>難度：0 簡單、1 普通、2 困難。影響之後出場的敵人的氣血（×0.8／×1／×1.3）與命中（−1／0／+1）。</summary>
        public static int Difficulty = 1;
        public static readonly string[] DifficultyNames = { "簡單", "普通", "困難" };

        bool killing; // 這一下是直接致死的（摔死），不走重傷倒地

        // ───────── 重傷倒地 ─────────

        // 我方氣血歸零：倒地而不是死亡
        void GoDown(Unit t)
        {
            t.alive = false;
            t.down = true;
            t.downOk = t.downFails = 0;
            t.burn = t.bleed = t.poison = 0; // 倒地之後這些不再發作，免得剛被救起又倒下
            world.occ[CellOf(t)] = -1;
            UpdateVision();
            Log(N(t) + " <color=#D9534F>重傷倒地！</color>旁邊的人用一個動作可以救起；每回合擲一次撐住（10 以上），三次失敗就不治。");
            Emit(new Ev { type = EvType.Down, b = t });
            AddWound(t, "重傷倒地");
            CheckOver();
        }

        // 倒地的人輪到時：擲一次撐住
        void DeathSave(Unit u)
        {
            if (!u.down || u.downOk >= 3 || over != 0) return;
            int r = Dice.Die(20);
            if (r == 20) { Revive(u, 1, "一口氣緩了過來，掙扎著站起（撐住擲出 20）"); return; }
            if (r >= 10)
            {
                u.downOk++;
                Log("　" + N(u) + " 撐住 " + r + "：成功（" + u.downOk + " / 3）" + (u.downOk >= 3 ? "，傷勢穩住了，但還醒不過來。" : "。"));
            }
            else
            {
                u.downFails++;
                Log("　" + N(u) + " 撐住 " + r + "：<color=#D9534F>失敗</color>（" + u.downFails + " / 3）。");
                if (u.downFails >= 3)
                {
                    u.down = false;
                    Log(N(u) + " <color=#D9534F>傷重不治。</color>");
                    Emit(new Ev { type = EvType.Death, b = u });
                }
            }
            Emit(new Ev { type = EvType.Wait, n = 300 });
        }

        // 站起來：回到倒下的那一格，被佔了就找旁邊的空地
        void Revive(Unit t, int hp, string how)
        {
            if (!t.down) return;
            var w = world;
            int cell = CellOf(t);
            if (w.occ[cell] >= 0 || w.blocked[cell])
            {
                int best = -1;
                for (int r = 1; r < 5 && best < 0; r++)
                    for (int dy = -r; dy <= r && best < 0; dy++)
                        for (int dx = -r; dx <= r && best < 0; dx++)
                        {
                            if (Math.Max(Math.Abs(dx), Math.Abs(dy)) != r) continue;
                            for (int z = Math.Min(w.H - 2, t.z + 2); z >= Math.Max(1, t.z - 2); z--)
                            {
                                if (!w.Standable(t.x + dx, t.y + dy, z)) continue;
                                int c = w.Idx(t.x + dx, t.y + dy, z);
                                if (w.occ[c] < 0 && !w.blocked[c]) best = c;
                                break;
                            }
                        }
                if (best < 0)
                {
                    Log("　" + N(t) + " 身邊擠得沒有地方站，還起不來。");
                    return;
                }
                cell = best;
            }
            Place(t, cell);
            w.occ[cell] = (short)t.id;
            t.alive = true;
            t.down = false;
            t.hp = Math.Max(1, Math.Min(t.maxHp, hp));
            t.moveLeft = 0;
            t.actionLeft = t.bonusLeft = false;
            Log(N(t) + " " + how + "，氣血 " + t.hp + "。");
            Emit(new Ev { type = EvType.Rise, b = t, hp = t.hp });
            UpdateVision();
            Observe();
        }

        /// <summary>u 身邊倒著的隊友（相鄰、高度差 2 層內）；沒有回傳 null。</summary>
        public Unit FallenBeside(Unit u)
        {
            foreach (var t in units)
                if (t.down && t.team == u.team && t != u && Math.Max(Math.Abs(t.x - u.x), Math.Abs(t.y - u.y)) <= 1 && Math.Abs(t.z - u.z) <= 2) return t;
            return null;
        }

        /// <summary>現在能不能救起 t；可以回傳 null。</summary>
        public string WhyNotRescue(Unit u, Unit t)
        {
            if (over != 0 || !u.alive || t == null || !t.down || t.team != u.team) return "無法救治";
            if (Math.Max(Math.Abs(t.x - u.x), Math.Abs(t.y - u.y)) > 1 || Math.Abs(t.z - u.z) > 2) return "要先走到他身邊";
            return u.actionLeft ? null : "需要一個動作";
        }

        /// <summary>
        /// 救起倒地的隊友（一個動作）。身上有金創藥就用掉一瓶，必定救起並回復藥效；
        /// 沒有藥就靠定力檢定 DC 10，成功救起、氣血 1，失敗只是白費這個動作。
        /// </summary>
        public bool Rescue(Unit u, Unit t)
        {
            if (WhyNotRescue(u, t) != null) return false;
            u.actionLeft = false;
            SetFacing(u, t.x - u.x, t.y - u.y);
            if (BagCount(u, Item.Salve) > 0)
            {
                for (int i = 0; i < u.bag.Count; i++)
                    if (u.bag[i].item == Item.Salve) { if (--u.bag[i].n <= 0) u.bag.RemoveAt(i); break; }
                int extra = (u.Has(Feat.Herbalist) ? 2 : 0) + (u.origin != null ? u.origin.heal : 0);
                Revive(t, Dice.Roll(Item.Salve.amount) + extra, "被 " + N(u) + " 餵下金創藥救起");
            }
            else
            {
                int v = Dice.Die(20) + u.Mod(Stat.Wis);
                if (v >= 10) Revive(t, 1, "被 " + N(u) + " 推拿救醒（定力 " + v + " 對 10）");
                else
                {
                    Log(N(u) + " 手忙腳亂，沒能把 " + N(t) + " 救醒（定力 " + v + " 對 10）。");
                    Emit(new Ev { type = EvType.Buff, a = u, text = "沒救起來" });
                }
            }
            AfterAction();
            return true;
        }

        // 打完了：還倒著的人被扶起來，氣血 1
        void RaiseFallen()
        {
            foreach (var t in units) if (t.down && t.team == 0) Revive(t, 1, "被同伴扶了起來");
        }

        // ───────── 傷勢 ─────────

        /// <summary>
        /// 留下一處傷勢：氣血上限少一成，直到治好為止（食樓請郎中、之後的醫術）。
        /// 重傷倒地一定留傷；一次摔掉超過一半氣血也會。
        /// </summary>
        void AddWound(Unit t, string why)
        {
            if (t.team != 0) return;
            int loss = Math.Max(1, t.maxHp / 10);
            t.wounds++;
            t.woundLoss += loss;
            t.maxHp = Math.Max(1, t.maxHp - loss);
            if (t.hp > t.maxHp) t.hp = t.maxHp;
            Log("　" + N(t) + " 因" + why + "留下傷勢：氣血上限 −" + loss + "（共 " + t.wounds + " 處，要找郎中治）。");
        }

        /// <summary>治好所有傷勢，氣血上限恢復。</summary>
        public bool TreatWounds(Unit t)
        {
            if (t.wounds <= 0) return false;
            t.maxHp += t.woundLoss;
            t.wounds = 0;
            t.woundLoss = 0;
            return true;
        }

        // ───────── 反應動作 ─────────

        // t 能不能招架 u 的這一擊：有反應、看得到來勢、手上是劍、刀、長兵或有盾
        bool CanParry(Unit t, Unit u, bool unaware)
        {
            if (!reactions || !t.reactionLeft || t.stun || t.surprised || unaware || !(t.team == 0 || t.boss)) return false;
            var c = t.WeaponClass;
            var off = t.gear[(int)Slot.OffHand];
            return c == WeaponClass.Sword || c == WeaponClass.Blade || c == WeaponClass.Polearm || (off != null && !off.IsWeapon && off.armorClass != ArmorClass.None);
        }

        /// <summary>
        /// 反應：被命中之後、結算傷害之前。回傳 true 表示這一擊被化解了。
        /// 招架——近戰，防禦臨時 +2，剛好能擋下才會用掉反應。
        /// 接暗器——對方用暗器的基本攻擊，身法豁免 DC 15，試了就用掉反應。
        /// </summary>
        bool React(Unit u, Skill sk, Unit t, int total, int ac, int natural, bool unaware)
        {
            if (natural == 20) return false; // 擲出 20 擋不住
            if (sk.melee && total < ac + 2 && CanParry(t, u, unaware))
            {
                t.reactionLeft = false;
                Log("　" + N(t) + " <color=#9FE0C0>招架</color>！（防禦臨時 +2，擋下這一擊）");
                Emit(new Ev { type = EvType.Buff, a = t, text = "招架" });
                return true;
            }
            if (!sk.melee && sk.basic && u.WeaponClass == WeaponClass.Thrown && reactions && t.reactionLeft && !t.stun && !t.surprised && !unaware && (t.team == 0 || t.boss))
            {
                t.reactionLeft = false;
                int sv = Dice.Die(20) + t.Mod(Stat.Dex);
                if (sv >= 15)
                {
                    Log("　" + N(t) + " <color=#9FE0C0>接暗器</color>！身法 " + sv + " 對 15，兩指一夾接了下來。");
                    Emit(new Ev { type = EvType.Buff, a = t, text = "接暗器" });
                    return true;
                }
                Log("　" + N(t) + " 伸手去接：身法 " + sv + " 對 15，沒接住。");
            }
            return false;
        }
    }

    /// <summary>
    /// 狀態一覽：名稱、效果、怎麼結束。規則各自寫在用到的地方，這張表給介面與文件用；
    /// 加新狀態時在這裡補一列。
    /// </summary>
    public static class StatusInfo
    {
        public static readonly string[,] All =
        {
            { "定身", "跳過下一個回合。", "過一個回合" },
            { "措手不及", "跳過下一個回合；每場只會發生一次。", "過一個回合" },
            { "膽寒", "攻擊有劣勢。", "兩個回合" },
            { "目盲", "攻擊有劣勢、被攻擊有優勢、只看得到身邊一格。", "兩個回合，或用水沖洗" },
            { "纏繞", "攻擊有劣勢。", "兩個回合" },
            { "中毒", "每回合開始受 1d4，再擲根骨豁免 DC 12，成功就解。", "豁免成功、解毒丹、食樓的湯麵" },
            { "流血", "每回合開始受 1d4。", "三個回合" },
            { "燒傷", "每回合開始受 1d4。", "兩個回合，或用水沖洗" },
            { "祈福", "命中 +2。", "五個回合" },
            { "逃跑", "只顧往外跑，跑出視線或地圖邊緣就離開戰場。", "無路可逃時回頭拚命" },
            { "重傷倒地", "不能行動；每回合擲撐住，三次成功穩住、三次失敗不治。", "隊友用一個動作救起，或打完之後自動被扶起" },
            { "傷勢", "每一處讓氣血上限少一成。", "食樓請郎中治療" },
        };

        /// <summary>某個狀態的說明；找不到回傳空字串。</summary>
        public static string Note(string name)
        {
            for (int i = 0; i < All.GetLength(0); i++) if (All[i, 0] == name) return All[i, 1] + "（" + All[i, 2] + "）";
            return "";
        }
    }
}
