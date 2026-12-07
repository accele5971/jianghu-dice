using System;
using System.Collections.Generic;
using System.IO;
using System.Reflection;
using System.Text;
using UnityEditor;
using UnityEngine;

namespace Jianghu.EditorTools
{
    /// <summary>
    /// 自動試玩：進入 Play、實際操作幾步、讓 AI 把整場打完，途中截圖並記錄所有錯誤。
    /// 無視窗執行：
    ///   Unity.exe -batchmode -projectPath . -executeMethod Jianghu.EditorTools.SmokeTest.Run
    /// 也可在編輯器選單「江湖骰 / 自動試玩」執行。結果寫到 Tests~/shots/。
    /// 規則快測（不進 Play、不截圖，只跑規則情境）：
    ///   Unity.exe -batchmode -projectPath . -executeMethod Jianghu.EditorTools.SmokeTest.Quick
    /// 也可在選單「江湖骰 / 規則快測」執行。結果寫到 Tests~/shots/quick/。
    /// </summary>
    [InitializeOnLoad]
    static class SmokeTest
    {
        const string Key = "Jianghu.SmokeTest", StartKey = "Jianghu.SmokeTest.Start";
        const BindingFlags Any = BindingFlags.Instance | BindingFlags.Public | BindingFlags.NonPublic;

        static readonly List<string> problems = new List<string>();
        static readonly StringBuilder report = new StringBuilder();
        static string outDir;
        static int step;
        static float stepAt;
        static bool midShot, underCover, speedUp, creatorDone;
        static float seenAt, prepAt;
        static int loadedFrom = -1;
        static bool playOnRules;
        static string playOnNote = "";
        static int prepPhase;
        static UnitView sampleView;
        static Vector3 samplePos;
        static Quaternion sampleRot;
        static int sampleFrame, samplePath;
        static readonly List<float> samples = new List<float>(), turns = new List<float>();

        static SmokeTest()
        {
            if (SessionState.GetBool(Key, false)) Hook();
        }

        [MenuItem("江湖骰/自動試玩")]
        public static void Run()
        {
            SessionState.SetBool(Key, true);
            SessionState.SetFloat(StartKey, (float)EditorApplication.timeSinceStartup);
            Hook();
        }

        static void Hook()
        {
            outDir = Path.Combine(Directory.GetCurrentDirectory(), "Tests~", "shots");
            Directory.CreateDirectory(outDir);
            Application.logMessageReceived -= OnLog;
            Application.logMessageReceived += OnLog;
            EditorApplication.update -= Tick;
            EditorApplication.update += Tick;
        }

        static void OnLog(string msg, string stack, LogType type)
        {
            if (type == LogType.Log || type == LogType.Warning) return;
            string first = stack != null ? stack.Split('\n')[0] : "";
            problems.Add(type + ": " + msg + "  @ " + first);
        }

        static void Note(string s) { report.AppendLine(s); Debug.Log("[SmokeTest] " + s); }

        // ───────── 規則情境：自動試玩與規則快測共用同一份清單 ─────────

        /// <summary>只碰規則層的情境測試（不需要畫面，也不需要進 Play）。新的規則情境加在這裡，兩個入口都會跑到。</summary>
        static readonly (string name, Action run)[] Scenarios =
        {
            ("ai", AiScenarios), ("rule", RuleScenarios), ("prop", PropScenarios), ("move", MoveScenarios), ("gear", GearScenarios),
            ("fx", FxScenarios), ("explore", ExploreScenarios), ("save", SaveScenarios), ("prop2", Props2Scenarios), ("prop3", Props3Scenarios),
            ("foe", FoeScenarios), ("growth", GrowthScenarios), ("mastery", MasteryScenarios), ("map", MapScenarios), ("combat", CombatScenarios),
        };

        /// <summary>
        /// 跑完整份清單。情境要固定的數值，所以先不累積熟練度（熟練度自己有一組測試）。
        /// timed：各組分開計時，而且某一組丟出例外時記成問題、其餘照跑（快測用）；自動試玩維持原本「一出例外就整個中止」。
        /// </summary>
        static void RunScenarios(bool timed)
        {
            Battle.TrainingDefault = false;
            try
            {
                foreach (var s in Scenarios)
                {
                    if (!timed) { s.run(); continue; }
                    var sw = System.Diagnostics.Stopwatch.StartNew();
                    try { s.run(); }
                    catch (Exception e) { problems.Add("TEST DRIVER (" + s.name + " scenarios): " + (e.InnerException ?? e)); }
                    Note("  [" + s.name + " scenarios took " + sw.ElapsedMilliseconds + " ms]");
                }
            }
            finally { Battle.TrainingDefault = true; }
        }

        /// <summary>
        /// 規則快測：不進 Play、不建畫面、不截圖，只建規則層的戰局把情境清單跑一遍，
        /// 結果與各情境的文字戰報寫到 Tests~/shots/quick/（result.txt 的最後一段同樣是 RESULT: OK 或問題清單）。
        /// </summary>
        [MenuItem("江湖骰/規則快測")]
        public static void Quick()
        {
            var sw = System.Diagnostics.Stopwatch.StartNew();
            outDir = Path.Combine(Directory.GetCurrentDirectory(), "Tests~", "shots", "quick");
            Directory.CreateDirectory(outDir);
            problems.Clear();
            report.Length = 0;
            foeLog.Length = 0;
            Application.logMessageReceived -= OnLog;
            Application.logMessageReceived += OnLog;
            int difficulty = Battle.Difficulty;
            Battle.Difficulty = 1; // 情境裡的數值都以「普通」為準
            Note("Rule quick test: " + Scenarios.Length + " scenario groups, rules only (no Play mode, no screenshots), playing " + EditorApplication.isPlaying);
            try { RunScenarios(true); }
            finally
            {
                Battle.Difficulty = difficulty;
                Application.logMessageReceived -= OnLog;
            }
            report.AppendLine();
            report.AppendLine("TIME: scenarios ran in " + (sw.ElapsedMilliseconds / 1000f).ToString("0.0") + " s");
            report.AppendLine(problems.Count == 0 ? "RESULT: OK, no errors or exceptions" : "RESULT: " + problems.Count + " problem(s)");
            foreach (var p in problems) report.AppendLine("  " + p);
            File.WriteAllText(Path.Combine(outDir, "result.txt"), report.ToString(), Encoding.UTF8);
            Debug.Log("[SmokeTest] quick test " + (problems.Count == 0 ? "OK" : problems.Count + " problem(s)") + ", see " + Path.Combine(outDir, "result.txt"));
            if (Application.isBatchMode) EditorApplication.Exit(problems.Count == 0 ? 0 : 1);
        }

        static object Get(object o, string name)
        {
            var t = o.GetType();
            var f = t.GetField(name, Any);
            if (f != null) return f.GetValue(o);
            var p = t.GetProperty(name, Any);
            if (p != null) return p.GetValue(o, null);
            throw new Exception("no member " + name);
        }

        static void Set(object o, string name, object v) { o.GetType().GetField(name, Any).SetValue(o, v); }
        static void Call(object o, string name, params object[] args) { o.GetType().GetMethod(name, Any).Invoke(o, args); }
        static object CallR(object o, string name, params object[] args) { return o.GetType().GetMethod(name, Any).Invoke(o, args); }

        // 我方三人目前的位置、氣血、兵器（存檔前後比對用）
        static string HeroState(Battle b)
        {
            var sb = new StringBuilder();
            foreach (var u in b.units)
                if (u.team == 0) sb.Append(u.name).Append('@').Append(u.x).Append(',').Append(u.y).Append(',').Append(u.z).Append(" hp").Append(u.hp)
                    .Append(' ').Append(u.Weapon != null ? u.Weapon.name : "空手").Append(" bag").Append(u.bag.Count).Append("; ");
            return sb.ToString();
        }
        static string savedState = "";
        static int boughtSalves;

        static void Tick()
        {
            float elapsed = (float)EditorApplication.timeSinceStartup - SessionState.GetFloat(StartKey, 0);
            if (elapsed > 520) { problems.Add("TIMEOUT at step " + step); Finish(); return; }

            if (!EditorApplication.isPlaying)
            {
                if (!EditorApplication.isPlayingOrWillChangePlaymode && !EditorApplication.isCompiling) EditorApplication.EnterPlaymode();
                return;
            }

            try { Drive(); }
            catch (Exception e)
            {
                problems.Add("TEST DRIVER: " + (e.InnerException ?? e));
                Finish();
            }
        }

        static void Next() { step++; stepAt = Time.realtimeSinceStartup; }

        // 地形切成了幾塊（名字是 "Terrain 0"、"Terrain 1"…）
        static int TerrainPieces()
        {
            int n = 0;
            foreach (var mf in UnityEngine.Object.FindObjectsByType<MeshFilter>(FindObjectsSortMode.None)) if (mf.name.StartsWith("Terrain ")) n++;
            return n;
        }

        static void Drive()
        {
            var gc = UnityEngine.Object.FindFirstObjectByType<GameController>();
            if (gc == null) return;
            var battle = (Battle)Get(gc, "battle");
            bool playing = (bool)Get(gc, "playing");
            bool myTurn = (bool)Get(gc, "MyTurn");
            float since = Time.realtimeSinceStartup - stepAt;

            // 讀檔之後換了一個新的場景：等它建好，檢查是不是存檔當時的樣子，再試走一步
            if (step == 8)
            {
                if (since < 2.0f) return;
                bool prep = (bool)Get(gc, "preparing"), wasLoaded = (bool)Get(gc, "loaded");
                string now = HeroState(battle);
                Note("Loaded game: from save " + wasLoaded + ", skipped the creator " + !prep + ", exploring " + battle.exploring + ", round " + battle.round + ", state matches the save " + (now == savedState));
                if (!wasLoaded || prep) problems.Add("load: the game did not resume from the save file");
                if (now != savedState) problems.Add("load: hero state differs from the save (" + now + " vs " + savedState + ")");
                if (!battle.exploring) problems.Add("load: the save was made while exploring, the loaded game should still be exploring");
                Shot("M4-loaded");
                ShotWorld("M5-loaded-world", 1600, 900);
                // 讀回來的戰局要能繼續玩：走一步
                battle.ComputeReach(battle.active);
                if (battle.pf.reach.Count > 0)
                {
                    loadedFrom = battle.CellOf(battle.active);
                    Set(gc, "hover", battle.pf.reach[0]);
                    Call(gc, "Click");
                }
                Next();
                return;
            }
            if (step == 9)
            {
                if (since < 1.5f) return;
                bool movedOn = battle.CellOf(battle.active) != loadedFrom || battle.active.team != 0;
                Note("Loaded game: a move after loading worked " + movedOn + ", the move's animation has finished " + !(bool)Get(gc, "playing"));
                if (!movedOn) problems.Add("load: could not move after loading");
                Next();
                return;
            }
            // 換場景：走進食樓（整個畫面重建成室內）
            if (step == 10)
            {
                if (since < 1.0f || playing) return;
                Prop inn = null;
                foreach (var p in battle.props) if (p.kind == PropKind.Building && !p.keeper && p.shop == ShopKind.Inn) inn = p;
                int at = inn != null ? Orth(battle, inn.cell) : -1;
                if (at < 0 || !battle.exploring) { problems.Add("scene: cannot reach the inn to enter it (exploring " + battle.exploring + ")"); Finish(); return; }
                Teleport(battle, battle.active, at);
                savedState = HeroState(battle);
                battle.silver = 80;
                Call(gc, "TryInteract", inn);
                Next();
                return;
            }
            if (step == 11)
            {
                if (since < 2.0f) return;
                Prop host = FirstProp(battle, PropKind.Building), exit = FirstProp(battle, PropKind.Door);
                bool ok = battle.Indoors && battle.place == "inn" && battle.exploring && host != null && exit != null && battle.silver == 80 && !(bool)Get(gc, "preparing");
                Note("Scene switch: inside the inn " + ok + " (place '" + battle.place + "', map " + battle.world.W + "x" + battle.world.D + ", heroes " + battle.units.Count + ")");
                if (!ok) { problems.Add("scene: entering the inn did not switch to the indoor scene"); Finish(); return; }
                Shot("N1-inn");
                ShotWorld("N2-inn-world", 1600, 900);
                var u = battle.active;
                Teleport(battle, u, Orth(battle, host.cell));
                Good salve = battle.Goods(host).Find(g => g.item == Item.Salve);
                boughtSalves = battle.BagCount(u, Item.Salve) + 1;
                if (!battle.Buy(u, host, salve)) problems.Add("scene: could not buy from the host inside the inn");
                Teleport(battle, u, Orth(battle, exit.cell));
                Call(gc, "TryInteract", exit);
                Next();
                return;
            }
            if (step == 12)
            {
                if (since < 2.0f) return;
                var u = battle.active;
                string now = HeroState(battle);
                // 回來之後人在原地，只多了一瓶金創藥（行囊格數可能因此加一）
                bool same = !battle.Indoors && battle.exploring && battle.BagCount(u, Item.Salve) == boughtSalves && battle.silver == 80 - Battle.Price(Item.Salve)
                    && now.Split(' ')[0] == savedState.Split(' ')[0];
                Note("Scene switch: back outside " + !battle.Indoors + ", at the same spot with the purchase and the silver spent " + same + ", props " + battle.props.Count);
                if (!same) problems.Add("scene: leaving the inn did not restore the valley with the party's new state (" + now + " vs " + savedState + ")");
                Shot("N3-back-outside");
                Next();
                return;
            }
            // 戰後續玩：這一局用的是實際遊玩的規則（GameController.Awake 打開的 playOn、mercy、reactions）。
            // 開戰、倒一個自己人、再把群匪清空：不該跳勝利畫面，而是回到自由行動並跳出戰後小結
            if (step == 13)
            {
                if (since < 1.0f || playing) return;
                bool real = battle.playOn && battle.mercy && battle.reactions && !battle.Away && battle.exploring && !battle.cleared;
                battle.nerves = false;
                Call(battle, "BeginCombat");
                bool fought = !battle.exploring && battle.round > 0;
                Unit fallen = null;
                foreach (var u in battle.units) if (u.team == 0 && u.alive && u != battle.active) fallen = u;
                if (fallen != null) Call(battle, "Damage", fallen, 999, false);
                bool wentDown = fallen != null && fallen.down && !fallen.alive;
                foreach (var u in battle.units) if (u.team == 1 && u.alive) Call(battle, "Damage", u, 9999, false);
                int foesLeft = 0;
                foreach (var u in battle.units) if (u.team == 1 && u.alive) foesLeft++;
                playOnRules = real && fought && wentDown && foesLeft == 0 && battle.over == 0 && battle.cleared && battle.exploring && battle.round == 0
                    && fallen.alive && !fallen.down && fallen.hp == 1 && fallen.wounds >= 1;
                playOnNote = "real rules on " + real + ", combat began " + fought + ", a hero went down " + wentDown + ", foes left " + foesLeft + ", over " + battle.over
                    + ", cleared " + battle.cleared + ", exploring " + battle.exploring + ", the fallen stands again with a wound " + (fallen != null && fallen.alive && fallen.wounds >= 1);
                Call(gc, "Flush");
                Next();
                return;
            }
            if (step == 14)
            {
                // 等戰報播完（開戰後敵人的行動、倒下、扶起、小結）；播太久就當作卡住
                if (since < 1.5f || (playing && since < 60f)) return;
                var hudP = (Hud)Get(gc, "hud");
                bool summary = !playing && hudP.SheetOpen && Get(gc, "sheet").ToString() == "Message";
                Shot("6b-play-on");
                Call(gc, "OnSheetPick", 1); // 返回遊戲
                bool resumed = !hudP.SheetOpen && (bool)Get(gc, "MyTurn") && battle.exploring && battle.over == 0;
                ShotWorld("6c-play-on-world", 1600, 900);
                Note("Play-on in the valley: " + playOnNote + " => " + playOnRules + "; the after-battle summary is shown instead of the victory screen " + summary + ", closing it returns to free roam " + resumed);
                if (!playOnRules) problems.Add("play-on: clearing the valley under the real rules should raise the fallen and return to free roam, not end the game");
                if (!summary) problems.Add("play-on: the after-battle summary did not appear (still playing " + playing + ")");
                if (!resumed) problems.Add("play-on: closing the summary should leave the party free to act");
                Finish();
                return;
            }

            // 一開始停在創角畫面：先拍照檢查，再按「出戰」
            if ((bool)Get(gc, "preparing"))
            {
                if (seenAt == 0) seenAt = Time.realtimeSinceStartup;
                if (Time.realtimeSinceStartup - seenAt < 1.5f) return;
                if (!creatorDone) { creatorDone = true; CreatorShots(gc, battle); return; }
                // 戰前整備：開面板、等鏡頭移到定位再截圖，然後關掉、出戰
                if (prepPhase == 0) { prepPhase = 1; prepAt = Time.realtimeSinceStartup; Call(gc, "ToggleGear"); return; }
                if (prepPhase == 1)
                {
                    if (Time.realtimeSinceStartup - prepAt < 1.2f) return;
                    prepPhase = 2; prepAt = Time.realtimeSinceStartup;
                    var hud0 = (Hud)Get(gc, "hud");
                    if (!hud0.GearOpen) problems.Add("prep: gear panel did not open before battle");
                    Shot("0d-prep");
                    Call(gc, "OnGearSlot", 0);
                    Shot("0e-prep-weapons");
                    // 在整備畫面換一把兵器、切到另一位俠客，確認都不出錯
                    var hero0 = battle.units[0];
                    Call(gc, "OnGearOption", 1);
                    Note("Prep: swapped " + hero0.name + "'s weapon to " + (hero0.Weapon != null ? hero0.Weapon.name : "none") + ", icons baked so far " + Icons.Count);
                    if (hero0.Weapon == Gears.QingFeng) problems.Add("prep: clicking a weapon in the panel did not equip it");
                    for (int i = 0; i < 12; i++)
                    {
                        var ch = (List<Gear>)Get(gc, "gearChoices");
                        int at = ch.IndexOf(Gears.QingFeng);
                        if (at >= 0) { Call(gc, "OnGearOption", at); break; }
                        Call(gc, "OnGearOption", (int)Get(gc, "gearPageRow"));
                    }
                    if (hero0.Weapon != Gears.QingFeng) problems.Add("prep: could not page through the list and re-equip the original sword");
                    Call(gc, "OnGearTab", 1);
                    return;
                }
                if (prepPhase == 2)
                {
                    if (Time.realtimeSinceStartup - prepAt < 1.0f) return;
                    prepPhase = 3; prepAt = Time.realtimeSinceStartup;
                    Shot("0f-prep-second-hero");
                    Call(gc, "CloseGear");
                    return;
                }
                if (Time.realtimeSinceStartup - prepAt < 0.6f) return;
                Call(gc, "BeginBattle");
                return;
            }

            // 行走取樣：每一幀記下行動者模型的位移，用來檢查走路有沒有中途停頓
            if (sampleView != null && Time.frameCount != sampleFrame)
            {
                sampleFrame = Time.frameCount;
                Vector3 p = sampleView.root.position;
                if (playing) { samples.Add((p - samplePos).magnitude); turns.Add(Quaternion.Angle(sampleRot, sampleView.root.rotation)); }
                samplePos = p; sampleRot = sampleView.root.rotation;
            }

            switch (step)
            {
                case 0: // 等開場事件播完、輪到玩家
                    if (Time.timeScale == 1 && !speedUp) { speedUp = true; Time.timeScale = 4; }
                    if (!myTurn) { stepAt = Time.realtimeSinceStartup; return; } // 輪到玩家後再等一下，讓介面穩定
                    if (since < 0.8f) return;
                    Time.timeScale = 1;
                    Note("Screen " + Screen.width + "x" + Screen.height + ", lit shader: " + Mats.Lit.name + ", unlit shader: " + Mats.Unlit.name
                        + ", color space: " + QualitySettings.activeColorSpace + ", graphics: " + SystemInfo.graphicsDeviceType);
                    Note("Renderers: " + UnityEngine.Object.FindObjectsByType<Renderer>(FindObjectsSortMode.None).Length
                        + ", terrain pieces: " + TerrainPieces());
                    Note("Cover structures: " + battle.world.coverCount + ", unit shader: " + (Shader.Find("Jianghu/UnitLit") != null) + ", silhouette shader: " + (Shader.Find("Jianghu/Silhouette") != null));
                    Note("First player turn: " + battle.active.name + " round " + battle.round + ", reachable cells " + battle.pf.reach.Count);
                    {
                        var mm = GameObject.Find("Markers").GetComponent<MeshFilter>().sharedMesh;
                        Note("Markers: " + mm.vertexCount + " verts, hover " + Get(gc, "hover") + ", reachSet " + ((System.Collections.Generic.HashSet<int>)Get(gc, "reachSet")).Count + ", playing " + playing);
                        Note("Exploring at start: " + battle.exploring + ", round " + battle.round + ", move available " + battle.active.moveLeft);
                        if (!battle.exploring) problems.Add("the game should start in free exploration");
                        if (mm.vertexCount != 0 && battle.exploring && (int)Get(gc, "hover") < 0) problems.Add("no move-range grid should be drawn while exploring");
                    }
                    Shot("1-turn-start");
                    ShotWorld("W1-start", 1600, 900);
                    {
                        // 自動尋路：到敵方陣地的全程花費；面向與視野
                        int total, farCell = battle.world.Idx(18, 14, battle.world.TopStand(18, 14));
                        int first = battle.AutoMoveCell(battle.active, farCell, out total);
                        Note("Auto-path to (18,14): total cost " + total + ", first leg ends at " + (first < 0 ? "none" : battle.world.X(first) + "," + battle.world.Y(first)));
                        if (total <= 0) problems.Add("auto-path to enemy camp should be reachable");
                        battle.ComputeReach(battle.active);
                        int litCols = 0, seenCols = 0, hidden = 0;
                        foreach (byte b in battle.vision.lit) litCols += b;
                        foreach (byte b in battle.vision.seen) seenCols += b;
                        foreach (var en in battle.units) if (en.team == 1 && !battle.CanSee(en)) hidden++;
                        Note("Vision: " + litCols + " columns visible, " + seenCols + " explored of " + battle.vision.lit.Length + "; enemies hidden " + hidden + "/6");

                        // 敵方 AI 依視野行動：開局雙方相距甚遠，敵人不該知道我方在哪，也不該離開駐守位置
                        int knownHeroes = 0, strayed = 0;
                        var facings = new StringBuilder();
                        foreach (var en in battle.units)
                        {
                            if (en.team == 0) { if (en.knownCell >= 0) knownHeroes++; continue; }
                            if (battle.CellOf(en) != en.homeCell) strayed++;
                            facings.Append(' ').Append(en.name).Append('(').Append(en.fx).Append(',').Append(en.fy).Append(')');
                        }
                        Note("AI awareness at start: heroes known to foes " + knownHeroes + "/3, foes off post " + strayed + "/6, alerts " + battle.alerts + "; facings" + facings);
                        if (knownHeroes > 0 || battle.alerts > 0) problems.Add("foes already know where the heroes are at battle start (AI should be blind until it sees them)");
                        if (strayed > 0) problems.Add("foes left their posts before spotting anyone");
                    }
                    ShotScenic("D1-fog-on-low", new Vector3(-9f, 4.2f, 31f), new Vector3(13f, 2.2f, 9f));
                    Call(gc, "SetFog", false); // 以下的風景與特寫不需要迷霧
                    ShotWorld("D2-fog-off-top", 1600, 900);
                    ShotScenic("S1-scenic", new Vector3(-9f, 4.2f, 31f), new Vector3(13f, 2.2f, 9f));
                    ShotScenic("S2-pavilion", new Vector3(1.5f, 2.6f, 15.5f), new Vector3(6.5f, 1.9f, 9.5f));
                    foreach (var n in new[] { "沈青嵐", "石破山", "唐小蝶", "厲無咎", "山賊甲", "弓手甲" })
                    {
                        var go = GameObject.Find(n);
                        if (go != null) ShotClose("C-" + n, go.transform);
                    }
                    PoseShots(gc, battle);
                    PropShots(gc, battle);
                    Call(gc, "SetFog", true);
                    Bench(gc, battle);
                    StressBench(gc);
                    // 裝備面板：行囊頁與「主手」的更換頁各拍一張
                    Call(gc, "ToggleGear");
                    Shot("8a-gear-bag");
                    if (!((Hud)Get(gc, "hud")).GearOpen) problems.Add("gear panel did not open");
                    Call(gc, "OnGearSlot", 0);
                    Shot("8b-gear-weapons");
                    Call(gc, "CloseGear");
                    {
                        // Esc 選單、設定、任務欄，以及存檔
                        var hudM = (Hud)Get(gc, "hud");
                        Call(gc, "OpenMenu");
                        if (!hudM.SheetOpen) problems.Add("menu did not open");
                        Shot("M1-menu");
                        Call(gc, "OnSheetPick", 3);
                        Shot("M2-settings");
                        int q0 = (int)Get(gc, "quality");
                        Call(gc, "OnSheetPick", 0);
                        bool qChanged = (int)Get(gc, "quality") != q0;
                        Call(gc, "SetQuality", q0);
                        PlayerPrefs.SetInt("jianghu.quality", q0); // 測試不該改掉玩家存下來的畫質
                        // 難度：點一下會換一段；測完把難度與玩家存下來的設定都還原，後面的情境測試才是在「普通」下跑
                        int d0 = Battle.Difficulty;
                        bool dKept = PlayerPrefs.HasKey("jianghu.difficulty");
                        int dPref = PlayerPrefs.GetInt("jianghu.difficulty", 1);
                        Call(gc, "OnSheetPick", 3);
                        bool dChanged = Battle.Difficulty == (d0 + 1) % 3;
                        Battle.Difficulty = d0;
                        if (dKept) PlayerPrefs.SetInt("jianghu.difficulty", dPref); else PlayerPrefs.DeleteKey("jianghu.difficulty");
                        Call(gc, "OnSheetPick", 4); // 返回選單（設定頁的最後一項）
                        bool backToMenu = Get(gc, "sheet").ToString() == "Menu";
                        Call(gc, "CloseSheet");
                        Call(gc, "ToggleQuests");
                        Shot("M3-quests");
                        Call(gc, "CloseSheet");
                        bool saved = (bool)CallR(gc, "SaveGame");
                        Call(gc, "CloseSheet");
                        savedState = HeroState(battle);
                        string path = GameController.SavePath;
                        long size = File.Exists(path) ? new FileInfo(path).Length : 0;
                        Note("Menu: settings changed quality " + qChanged + ", difficulty " + dChanged + " and put back " + (Battle.Difficulty == d0) + ", back to the menu " + backToMenu + ", saved " + saved + " (" + size + " bytes), sheet closed " + !hudM.SheetOpen + ", quests listed " + battle.Quests().Count);
                        if (!qChanged) problems.Add("settings: picking quality did not change it");
                        if (!dChanged) problems.Add("settings: picking difficulty did not change it");
                        if (!backToMenu) problems.Add("settings: the last item should lead back to the menu");
                        if (Battle.Difficulty != d0) problems.Add("settings: the test left the difficulty changed (" + Battle.Difficulty + " vs " + d0 + ")");
                        if (!saved || size < 500) problems.Add("save: no save file was written");
                        if (hudM.SheetOpen) problems.Add("menu sheet did not close");
                        // 暫停：自由行動時空白鍵
                        Call(gc, "SetPaused", true);
                        bool frozen = Time.timeScale == 0 && !(bool)Get(gc, "MyTurn");
                        Call(gc, "SetPaused", false);
                        if (!frozen || Time.timeScale != 1 || !(bool)Get(gc, "MyTurn")) problems.Add("pause should freeze time and input, and resume cleanly");
                    }
                    {
                        // 拿著煙霧彈瞄準時的標記，以及濃煙的樣子（用完就復原，不影響戰局）
                        var act = battle.active;
                        battle.Give(act, Item.SmokeBomb);
                        Set(gc, "aimItem", Item.SmokeBomb);
                        Set(gc, "hover", battle.world.Idx(act.x + 2, act.y, battle.world.TopStand(act.x + 2, act.y)));
                        Call(gc, "RedrawMarkers");
                        var mk = GameObject.Find("Markers").GetComponent<MeshFilter>().sharedMesh;
                        Note("Aiming a smoke bomb: " + mk.vertexCount + " marker verts");
                        if (mk.vertexCount == 0) problems.Add("no markers while aiming an item");
                        ShotWorld("9a-aim-item", 1600, 900);
                        Set(gc, "aimItem", null);
                        Set(gc, "hover", -1);
                        Call(gc, "RedrawMarkers");
                        for (int i = act.bag.Count - 1; i >= 0; i--) if (act.bag[i].item == Item.SmokeBomb && --act.bag[i].n <= 0) act.bag.RemoveAt(i);

                        var pv2 = (PropViews)Get(gc, "propViews");
                        var cells = new List<int>();
                        for (int dy = -1; dy <= 1; dy++)
                            for (int dx = -1; dx <= 1; dx++)
                            {
                                int zz = battle.world.TopStand(act.x + 2 + dx, act.y + dy);
                                if (zz > 0) cells.Add(battle.world.Idx(act.x + 2 + dx, act.y + dy, zz));
                            }
                        pv2.Smoke(999, cells.ToArray(), true);
                        Vector3 sp = Vis.Cell(battle.world, battle.world.Idx(act.x + 2, act.y, battle.world.TopStand(act.x + 2, act.y)));
                        ShotScenic("9b-smoke", sp + new Vector3(2.5f, 2.2f, -4.5f), sp + Vector3.up * 0.5f);
                        pv2.Smoke(999, null, false);
                    }
                    Next();
                    break;

                case 1: // 選攻擊招式（顯示目標標記）
                    if (since < 0.4f) return;
                    Call(gc, "OnSkillButton", 0);
                    Next();
                    break;

                case 2:
                    if (since < 0.4f) return;
                    Note("Selected skill: " + ((Skill)Get(gc, "sel") != null ? ((Skill)Get(gc, "sel")).name : "none"));
                    Shot("2-skill-selected");
                    Call(gc, "OnSkillButton", 0); // 再按一次取消
                    Next();
                    break;

                case 3: // 移動到最遠的可達格
                {
                    if (since < 0.4f) return;
                    var reach = battle.pf.reach;
                    if (reach.Count > 0)
                    {
                        // 優先走到樹下或亭內，以驗證自動掀頂；沒有這種格子才走到最遠處
                        // 自由行動一次能走很遠：只挑我方這一側的格子，免得走進敵人視野而提早開戰
                        var bw = battle.world;
                        int dest = -1;
                        for (int k = reach.Count - 1; k >= 0 && dest < 0; k--)
                            if (bw.X(reach[k]) < 9 && bw.Y(reach[k]) > 12 && battle.PropAt(reach[k]) == null) dest = reach[k];
                        if (dest < 0) dest = reach[0];
                        for (int k = reach.Count - 1; k >= 0; k--)
                            if (bw.X(reach[k]) < 9 && bw.Y(reach[k]) > 12 && bw.CoverAbove(bw.X(reach[k]), bw.Y(reach[k]), bw.Z(reach[k])) >= 0) { dest = reach[k]; underCover = true; break; }
                        Set(gc, "hover", dest);
                        sampleView = ViewOf(gc, battle.active);
                        samplePos = sampleView.root.position; sampleRot = sampleView.root.rotation; sampleFrame = Time.frameCount;
                        samplePath = battle.pf.Path(dest).Length - 1;
                        Call(gc, "Click");
                        Note("Move to cell " + battle.world.X(dest) + "," + battle.world.Y(dest) + "," + battle.world.Z(dest) + " → now at "
                            + battle.active.x + "," + battle.active.y + "," + battle.active.z);
                    }
                    Next();
                    break;
                }

                case 4: // 用一個自身增益招式
                {
                    if (!myTurn || since < 0.6f) return;
                    if (sampleView != null)
                    {
                        // 去掉頭尾還沒起步、已經站定的幀，看中間那一段
                        sampleView = null;
                        int a = 0, z = samples.Count - 1;
                        while (a < z && samples[a] < 1e-4f) a++;
                        while (z > a && samples[z] < 1e-4f) z--;
                        int n = z - a + 1, stalls = 0;
                        float total = 0, maxStep = 0, maxTurn = 0;
                        for (int i = a; i <= z; i++)
                        {
                            total += samples[i];
                            if (samples[i] > maxStep) maxStep = samples[i];
                            if (turns[i] > maxTurn) maxTurn = turns[i];
                            if (samples[i] < 1e-4f) stalls++;
                        }
                        float mean = n > 0 ? total / n : 0;
                        Note("Walk smoothness over " + samplePath + " steps: " + n + " frames, mean step " + mean.ToString("0.000") + ", largest step " + maxStep.ToString("0.000")
                            + " (" + (mean > 0 ? maxStep / mean : 0).ToString("0.0") + "× mean), frames standing still mid-walk " + stalls + ", sharpest turn in one frame " + maxTurn.ToString("0") + "°");
                        if (n < 4) problems.Add("walk animation produced too few frames to judge");
                        else
                        {
                            if (stalls > 0) problems.Add("walk animation stalls mid-path (" + stalls + " frames without movement)");
                            if (maxStep > mean * 4f) problems.Add("walk animation jumps: one frame moved " + (maxStep / mean).ToString("0.0") + "× the average");
                        }
                    }
                    Shot("3-after-move");
                    {
                        int hiddenNow = 0;
                        foreach (bool h in battle.world.coverHidden) if (h) hiddenNow++;
                        Note("After move (under cover: " + underCover + "): " + hiddenNow + " structure(s) auto-hidden");
                        if (underCover && hiddenNow != 1) problems.Add("auto cover hide: expected exactly 1 hidden structure, got " + hiddenNow);
                    }
                    var u = battle.active;
                    for (int i = 0; i < u.skills.Length; i++)
                    {
                        var k = u.skills[i].kind;
                        if ((k == SkillKind.Light || k == SkillKind.Guard || k == SkillKind.Rest) && battle.CanUse(u, u.skills[i]))
                        {
                            Call(gc, "OnSkillButton", i);
                            Note("Used " + u.skills[i].name + ", moveLeft " + u.moveLeft + ", qi " + u.qi);
                            break;
                        }
                    }
                    Next();
                    break;
                }

                case 5: // 之後交給 AI 把整場打完
                    if (!myTurn || since < 0.8f) return;
                    Shot("4-after-buff");
                    CheckCoverPick(gc, battle.world);
                    battle.autoHeroes = true;
                    battle.maxRounds = 80;
                    battle.playOn = battle.mercy = battle.reactions = false; // 這一場要打到分出勝負，用最原本的規則
                    Time.timeScale = 8;
                    if (battle.exploring)
                    {
                        // 還在自由行動：直接宣告開戰，之後整場交給 AI
                        Call(battle, "BeginCombat");
                        Call(gc, "Flush");
                    }
                    else Call(gc, "EndTurn");
                    Next();
                    break;

                case 6:
                    if (!midShot && since > 5f && playing) { midShot = true; Shot("5-mid-battle"); ShotWorld("W2-mid-battle", 1600, 900); }
                    if (battle.over == 0 || playing || since < 2f) return;
                    Time.timeScale = 1;
                    Next();
                    break;

                case 7:
                    if (since < 1.2f) return;
                    int alive0 = 0, alive1 = 0;
                    foreach (var u in battle.units) if (u.alive) { if (u.team == 0) alive0++; else alive1++; }
                    Note("Battle over = " + battle.over + " at round " + battle.round + ", heroes alive " + alive0 + ", foes alive " + alive1);
                    Note("AI awareness: foes spotted heroes " + battle.alerts + " time(s)");
                    if (battle.alerts == 0) problems.Add("foes never spotted any hero during the whole battle");
                    if (battle.over == -2) problems.Add("battle timed out: the two sides never finished the fight");
                    Shot("6-game-over");
                    RunScenarios(false); // 規則情境（清單見 Scenarios；規則快測跑的是同一份）
                    // 最後讀取開場時存的檔：整個場景會重建，下兩步檢查它
                    if (!(bool)CallR(gc, "LoadGame")) { problems.Add("load: LoadGame refused the save made at the start"); Finish(); break; }
                    step = 8; stepAt = Time.realtimeSinceStartup;
                    break;
            }
        }

        // ───────── 敵方 AI 的情境測試（純規則層，另開一場不接畫面的戰鬥） ─────────

        static readonly System.Text.RegularExpressions.Regex Tags = new System.Text.RegularExpressions.Regex("<[^>]+>");

        // 把規則層的事件轉成文字戰報
        static void Dump(Battle b, StringBuilder log)
        {
            foreach (var e in b.Drain())
            {
                if (e.type == EvType.Log) log.AppendLine("  " + Tags.Replace(e.text, ""));
                else if (e.type == EvType.TurnStart) log.AppendLine("[第 " + e.n + " 輪] " + e.a.name);
                else if (e.type == EvType.Move)
                {
                    int c = e.path[e.path.Length - 1];
                    log.AppendLine("  " + e.a.name + " 移動到 (" + b.world.X(c) + "," + b.world.Y(c) + "," + b.world.Z(c) + ")");
                }
                else if (e.type == EvType.Face) log.AppendLine("  " + e.a.name + " 轉向 (" + e.a.fx + "," + e.a.fy + ")");
            }
        }

        static void Teleport(Battle b, Unit u, int cell)
        {
            b.world.occ[b.CellOf(u)] = -1;
            u.x = b.world.X(cell); u.y = b.world.Y(cell); u.z = b.world.Z(cell);
            b.world.occ[cell] = (short)u.id;
        }

        static int FoesAtPost(Battle b)
        {
            int n = 0;
            foreach (var u in b.units) if (u.team == 1 && u.alive && b.CellOf(u) == u.homeCell) n++;
            return n;
        }

        /// <summary>
        /// 一、我方按兵不動：敵人應守在原地張望，不會發現任何人。
        /// 二、讓一名俠客在山賊眼前現身後立刻撤走：敵人應前往查看，撲空後放棄並回防。
        /// 三、雙方都交給 AI 打一整場，輸出文字戰報供人閱讀。
        /// </summary>
        static void AiScenarios()
        {
            var log = new StringBuilder();
            var b = Scenario.Create();
            var w = b.world;
            b.Start();
            Dump(b, log);

            // 一、按兵不動
            log.AppendLine("===== 一、我方按兵不動 6 輪 =====");
            bool scanned = false;
            while (b.over == 0 && b.round <= 6)
            {
                b.EndTurn();
                Dump(b, log);
                foreach (var u in b.units) if (u.team == 1 && (u.fx != u.homeFx || u.fy != u.homeFy)) scanned = true;
            }
            Note("AI scenario 1 (heroes idle): alerts " + b.alerts + ", foes at post " + FoesAtPost(b) + "/6, scanned " + scanned);
            if (b.alerts != 0) problems.Add("AI scenario 1: foes spotted idle heroes far away");
            if (FoesAtPost(b) != 6) problems.Add("AI scenario 1: foes left their posts with no one in sight");
            if (!scanned) problems.Add("AI scenario 1: guards never looked around");

            // 二、現身後撤走。找一格山賊看得見、又離我方三人最遠的地方
            log.AppendLine("===== 二、沈青嵐在山賊甲眼前現身後撤走 =====");
            Unit hero = b.units[0], bandit = b.units[3];
            int home = b.CellOf(hero), spot = -1, spotDist = -1;
            for (int y = 0; y < w.D; y++)
                for (int x = 0; x < w.W; x++)
                {
                    int z = w.TopStand(x, y);
                    if (z < 0 || w.occ[w.Idx(x, y, z)] >= 0 || b.PropAt(w.Idx(x, y, z)) != null) continue;
                    int d = Math.Max(Math.Abs(x - bandit.x), Math.Abs(y - bandit.y));
                    if (d < 3 || d > 5 || !b.vision.CanSeeCell(bandit.x, bandit.y, bandit.z, bandit.fx, bandit.fy, x, y, z)) continue;
                    int far = 99, near = 99;
                    foreach (var h in b.units)
                    {
                        int hd = Math.Max(Math.Abs(x - h.x), Math.Abs(y - h.y));
                        if (h.team == 0) far = Math.Min(far, hd); else near = Math.Min(near, hd);
                    }
                    if (near < 3) continue; // 不能貼著任何敵人，否則不必走過去就知道沒人
                    if (far > spotDist) { spotDist = far; spot = w.Idx(x, y, z); }
                }
            if (spot < 0) { problems.Add("AI scenario 2: no cell in the bandit's view to test with"); }
            else
            {
                hero.stealth = -99; // 這個情境不測潛行：一定被看見
                Teleport(b, hero, spot);
                b.Observe();
                bool seenNow = hero.inSight;
                int alertsAfterShow = b.alerts;
                Teleport(b, hero, home);
                b.Observe();
                bool remembered = hero.knownCell == spot && !hero.inSight;
                Dump(b, log);
                log.AppendLine("  （現身位置 " + w.X(spot) + "," + w.Y(spot) + "," + w.Z(spot) + "，離我方最近 " + spotDist + " 格；已撤回原位）");

                bool visited = false, forgot = false;
                int forgotRound = -1, backRound = -1, start = b.round;
                while (b.over == 0 && b.round <= start + 12)
                {
                    b.EndTurn();
                    Dump(b, log);
                    foreach (var u in b.units)
                        if (u.team == 1 && Math.Max(Math.Abs(u.x - w.X(spot)), Math.Abs(u.y - w.Y(spot))) <= 2) visited = true;
                    if (!forgot && hero.knownCell < 0) { forgot = true; forgotRound = b.round; }
                    if (forgot && backRound < 0 && FoesAtPost(b) == 6) { backRound = b.round; break; }
                }
                Note("AI scenario 2 (show then hide): seen " + seenNow + ", alerts " + alertsAfterShow + ", remembered " + remembered
                    + ", visited " + visited + ", gave up at round " + forgotRound + " (shown at " + start + "), all back at post at round " + backRound + ", alerts in total " + b.alerts);
                if (!seenNow || alertsAfterShow != 1) problems.Add("AI scenario 2: hero standing in the bandit's view was not spotted exactly once");
                if (!remembered) problems.Add("AI scenario 2: foes should remember the last seen cell after the hero left");
                if (!visited) problems.Add("AI scenario 2: no foe went to check the last seen cell");
                if (!forgot) problems.Add("AI scenario 2: foes never gave up the cold trail");
                if (backRound < 0) problems.Add("AI scenario 2: foes did not return to their posts");
            }
            File.WriteAllText(Path.Combine(outDir, "ai-scenarios.txt"), log.ToString(), Encoding.UTF8);

            // 三、整場自動對戰的文字戰報
            log = new StringBuilder();
            b = Scenario.Create();
            b.autoHeroes = true;
            b.maxRounds = 80;
            b.Start();
            Dump(b, log);
            log.AppendLine("結果 over=" + b.over + "，第 " + b.round + " 輪，敵方發現我方 " + b.alerts + " 次");
            File.WriteAllText(Path.Combine(outDir, "ai-battle.txt"), log.ToString(), Encoding.UTF8);
            Note("AI scenario 3 (full auto battle): over " + b.over + " at round " + b.round + ", alerts " + b.alerts);
            if (b.over == -2) problems.Add("AI scenario 3: auto battle timed out");
            if (b.alerts == 0) problems.Add("AI scenario 3: foes never spotted any hero");
        }

        // ───────── 潛行、突襲、掩蔽、借機攻擊的情境測試（純規則層） ─────────

        static int Cheb(Unit u, int x, int y) { return Math.Max(Math.Abs(u.x - x), Math.Abs(u.y - y)); }

        // 找一個可站、沒人、沒有物件、符合條件的格子（屋頂下的亭內、樹冠下的地面也算）
        static int FindCell(Battle b, Func<int, int, int, bool> ok)
        {
            var w = b.world;
            for (int y = 0; y < w.D; y++)
                for (int x = 0; x < w.W; x++)
                    for (int z = 1; z < w.H - 1; z++)
                    {
                        if (!w.Standable(x, y, z)) continue;
                        if (w.occ[w.Idx(x, y, z)] >= 0 || w.blocked[w.Idx(x, y, z)] || b.PropAt(w.Idx(x, y, z)) != null) continue;
                        if (ok(x, y, z)) return w.Idx(x, y, z);
                    }
            return -1;
        }

        static void Expect(bool cond, string what) { if (!cond) problems.Add("rule scenario: " + what); }

        static void RuleScenarios()
        {
            var log = new StringBuilder();
            var b = Scenario.Create();
            var w = b.world;
            b.Start();
            Unit hero = b.units[0], bandit = b.units[3], boss = b.units[8];
            Func<Unit, int, int, int, bool> sees = (v, x, y, z) => b.vision.CanSeeCell(v.x, v.y, v.z, v.fx, v.fy, x, y, z);

            // ── 潛行 ──
            log.AppendLine("===== 潛行對警覺 =====");
            int far = FindCell(b, (x, y, z) =>
            {
                if (!sees(bandit, x, y, z)) return false;
                foreach (var f in b.units) if (f.team == 1 && Cheb(f, x, y) < 5) return false;
                return true;
            });
            bool hidFar = false, caughtFar = false, caughtNear = false, hidBehind = false;
            if (far < 0) problems.Add("rule scenario: no distant cell in the bandit's view");
            else
            {
                hero.stealth = 30; Teleport(b, hero, far); b.Observe();
                hidFar = hero.knownCell < 0;
                hero.stealth = -5; b.Observe();
                caughtFar = hero.knownCell >= 0;
                b.Forget(hero);
            }
            int near = FindCell(b, (x, y, z) => Cheb(bandit, x, y) >= 2 && Cheb(bandit, x, y) <= Battle.PlainSight
                && Vision.InFront(bandit.x, bandit.y, bandit.fx, bandit.fy, x, y) && sees(bandit, x, y, z));
            if (near < 0) problems.Add("rule scenario: no close cell in front of the bandit");
            else
            {
                hero.stealth = 30; Teleport(b, hero, near); b.Observe();
                caughtNear = hero.knownCell >= 0;
                b.Forget(hero);
            }
            // 摸到寨主背後：貼身、不在任何敵人正前方的近距離內
            int behind = FindCell(b, (x, y, z) =>
            {
                if (Cheb(boss, x, y) != 1 || Math.Abs(z - boss.z) > 1) return false;
                foreach (var f in b.units)
                    if (f.team == 1 && Cheb(f, x, y) <= Battle.PlainSight && Vision.InFront(f.x, f.y, f.fx, f.fy, x, y) && sees(f, x, y, z)) return false;
                return true;
            });
            if (behind < 0) problems.Add("rule scenario: no cell behind the boss");
            else
            {
                hero.stealth = 30; Teleport(b, hero, behind); b.Observe();
                hidBehind = hero.knownCell < 0;
            }
            Dump(b, log);
            Note("Rule scenario stealth: hidden far away with a high roll " + hidFar + ", caught with a low roll " + caughtFar
                + ", always caught in plain sight " + caughtNear + ", hidden right behind the boss " + hidBehind);
            Expect(hidFar, "a high stealth roll should keep a distant hero unnoticed");
            Expect(caughtFar, "a low stealth roll should get a distant hero noticed");
            Expect(caughtNear, "a hero within plain sight in front of a guard must be noticed whatever the roll");
            Expect(hidBehind, "a high stealth roll should let a hero stand unnoticed behind the boss");

            // ── 突襲 ──
            log.AppendLine("===== 出其不意與措手不及 =====");
            if (behind >= 0 && hidBehind)
            {
                hero.actionLeft = true;
                b.Face(hero, boss.x, boss.y);
                bool stillHidden = hero.knownCell < 0;
                string why = b.AdvReasons(hero, Db.Sword, hero.x, hero.y, hero.z, boss);
                int adv = b.AdvMode(hero, Db.Sword, hero.x, hero.y, hero.z, boss);
                bool used = b.UseSkill(hero, Db.Sword, boss, -1);
                bool surprised = boss.surprised, exposed = hero.knownCell >= 0;
                Dump(b, log);
                var sb2 = new StringBuilder();
                int r0 = b.round;
                while (b.over == 0 && b.round < r0 + 2) { b.EndTurn(); Dump(b, sb2); }
                log.Append(sb2);
                bool skipped = sb2.ToString().Contains(boss.name + " 措手不及，這一回合來不及反應");
                Note("Rule scenario surprise: still hidden " + stillHidden + ", advantage " + adv + " (" + why.Replace("\n", " / ") + "), attacked " + used
                    + ", boss surprised " + surprised + ", attacker exposed " + exposed + ", boss lost a turn " + skipped);
                Expect(stillHidden && adv > 0 && why.Contains("出其不意"), "an unseen attacker should have advantage");
                Expect(used && surprised && exposed, "an ambush should surprise the target and expose the attacker");
                Expect(skipped && !boss.surprised, "a surprised unit should lose exactly its next turn");
            }

            // ── 掩蔽 ──
            b = Scenario.Create(); w = b.world; b.Start();
            {
                var archer = b.units[6];
                int open = 0, half = 0, most = 0;
                for (int y = 0; y < w.D; y++)
                    for (int x = 0; x < w.W; x++)
                    {
                        int z = w.TopStand(x, y);
                        if (z < 0 || Cheb(archer, x, y) == 0 || !b.CanHit(Db.Bow, archer.x, archer.y, archer.z, x, y, z)) continue;
                        int c = b.CoverBonus(Db.Bow, archer.x, archer.y, archer.z, x, y, z);
                        if (c == 0) open++; else if (c == 2) half++; else most++;
                    }
                int meleeCover = b.CoverBonus(Db.Saber, archer.x, archer.y, archer.z, archer.x + 1, archer.y, archer.z);
                Note("Rule scenario cover: from " + archer.name + "'s post, targets in the open " + open + ", half cover " + half + ", three-quarter cover " + most + "; melee cover " + meleeCover);
                Expect(open > 0, "some cells in bow range should have no cover");
                Expect(half + most > 0, "some cells in bow range should have cover");
                Expect(open > half + most, "most cells in bow range should be in the open (cover is the exception)");
                Expect(meleeCover == 0, "melee attacks ignore cover");
            }

            // ── 借機攻擊 ──
            log.AppendLine("===== 借機攻擊 =====");
            hero = b.units[0]; bandit = b.units[3];
            var bandit2 = b.units[4];
            hero.stealth = -99;
            int adj = FindCell(b, (x, y, z) => Cheb(bandit, x, y) == 1 && Math.Abs(z - bandit.z) <= 1);
            if (adj < 0) problems.Add("rule scenario: no free cell next to the bandit");
            else
            {
                Teleport(b, hero, adj); b.Observe();
                hero.reactionLeft = true; bandit.reactionLeft = true; bandit.moveLeft = 5;
                b.ComputeReach(bandit);
                int dest = -1;
                foreach (int c in b.pf.reach) if (b.pf.CostOf(c) <= 5 && Cheb(hero, w.X(c), w.Y(c)) >= 2) dest = c;
                var list = new List<Unit>();
                int from = b.CellOf(bandit);
                int n = dest < 0 ? -1 : b.Provokers(bandit, b.pf.Path(dest), list);
                bool moved = dest >= 0 && b.Move(bandit, dest);
                Dump(b, log);
                bool placed = !bandit.alive ? w.occ[dest] != bandit.id : b.CellOf(bandit) == dest && w.occ[dest] == bandit.id;
                Note("Rule scenario opportunity attack: preview " + n + ", moved " + moved + ", hero reaction used " + !hero.reactionLeft
                    + ", bandit alive " + bandit.alive + " hp " + bandit.hp + "/" + bandit.maxHp + ", board consistent " + (placed && w.occ[from] < 0));
                Expect(n == 1 && list.Count == 1 && list[0] == hero, "the preview should name the hero as the one who gets a free strike");
                Expect(moved && !hero.reactionLeft, "leaving a foe's reach should provoke an opportunity attack");
                Expect(placed && w.occ[from] < 0, "the board should stay consistent after an interrupted move");
            }
            int adj2 = FindCell(b, (x, y, z) => Cheb(bandit2, x, y) == 1 && Math.Abs(z - bandit2.z) <= 1);
            if (adj2 < 0) problems.Add("rule scenario: no free cell next to the second bandit");
            else
            {
                // 先用梯雲縱抽身：不該挨打；再走一次不用輕功：該挨打
                bool[] struck = new bool[2];
                for (int k = 0; k < 2; k++)
                {
                    Teleport(b, hero, adj2); b.Observe();
                    bandit2.reactionLeft = true; hero.light = k == 0; hero.moveLeft = 6;
                    b.ComputeReach(hero);
                    int dest = -1;
                    foreach (int c in b.pf.reach) if (b.pf.CostOf(c) <= 6 && Cheb(bandit2, w.X(c), w.Y(c)) >= 2) dest = c;
                    if (dest >= 0) b.Move(hero, dest);
                    struck[k] = !bandit2.reactionLeft;
                    Dump(b, log);
                }
                hero.light = false;
                Note("Rule scenario disengage: struck while using light-foot " + struck[0] + ", struck without " + struck[1] + ", hero hp " + hero.hp + "/" + hero.maxHp);
                Expect(!struck[0], "light-foot (梯雲縱) should let a hero leave without provoking");
                Expect(struck[1], "walking away normally should provoke the bandit");
            }
            File.WriteAllText(Path.Combine(outDir, "rule-scenarios.txt"), log.ToString(), Encoding.UTF8);
        }

        // ───────── 地圖物件與 NPC ─────────

        /// <summary>每種地圖物件各拍一張特寫，再拍一張對話框。不改動戰局。</summary>
        static void PropShots(object gc, Battle battle)
        {
            var w = battle.world;
            var pv = (PropViews)Get(gc, "propViews");
            var counts = new int[32];
            var seen = new bool[32];
            var list = new StringBuilder();
            foreach (var p in battle.props)
            {
                counts[(int)p.kind]++;
                if (p.kind != PropKind.Grass) list.Append(' ').Append(p.name).Append('(').Append(w.X(p.cell)).Append(',').Append(w.Y(p.cell)).Append(',').Append(w.Z(p.cell)).Append(')');
                if (seen[(int)p.kind]) continue;
                seen[(int)p.kind] = true;
                Vector3 pos = Vis.Cell(w, p.cell);
                if (p.kind == PropKind.Trap) { p.found = true; pv.Sync(p); }
                if (p.kind == PropKind.Building) continue; // 房舍另外拍
                ShotScenic("O-" + p.kind, pos + new Vector3(1.5f, 1.0f, -1.9f), pos + Vector3.up * 0.3f);
                if (p.kind == PropKind.Trap) { p.found = false; pv.Sync(p); }
            }
            Note("Map props: boulders " + counts[0] + ", chests " + counts[1] + ", grass " + counts[2] + ", traps " + counts[3] + ", npcs " + counts[4]
                + ", barrels " + counts[(int)PropKind.Barrel] + ", racks " + counts[(int)PropKind.Rack] + ", herbs " + counts[(int)PropKind.Herb] + ", shrines " + counts[(int)PropKind.Shrine]
                + ", barricades " + counts[(int)PropKind.Barricade] + ", notices " + counts[(int)PropKind.Notice] + ", vines " + counts[(int)PropKind.Vine] + ";" + list);
            if (counts[(int)PropKind.Barrel] < 2 || counts[(int)PropKind.Rack] < 2 || counts[(int)PropKind.Herb] < 2 || counts[(int)PropKind.Shrine] < 1
                || counts[(int)PropKind.Barricade] < 2 || counts[(int)PropKind.Notice] < 1 || counts[(int)PropKind.Vine] < 1)
                problems.Add("second batch of map props missing: expected 2 barrels, 2 racks, 2+ herbs, a shrine, 2 barricades, a notice and a vine");
            if (counts[0] < 1 || counts[1] < 1 || counts[2] < 4 || counts[3] < 2 || counts[4] < 1) problems.Add("map props missing: expected a boulder, a chest, 4+ grass cells, 2 traps and an NPC");
            Note("Map props, third batch: armor racks " + counts[(int)PropKind.ArmorRack] + ", crates " + counts[(int)PropKind.Crate] + ", iron chests " + counts[(int)PropKind.IronChest]
                + ", boxes " + counts[(int)PropKind.Box] + ", buckets " + counts[(int)PropKind.Bucket] + ", wells " + counts[(int)PropKind.Well] + ", buildings " + counts[(int)PropKind.Building]);
            if (counts[(int)PropKind.ArmorRack] < 1 || counts[(int)PropKind.Crate] < 2 || counts[(int)PropKind.IronChest] < 1 || counts[(int)PropKind.Box] < 1
                || counts[(int)PropKind.Bucket] < 2 || counts[(int)PropKind.Well] < 1 || counts[(int)PropKind.Building] != 5)
                problems.Add("third batch of map props missing: expected an armor rack, 2 crates, an iron chest, a box, 2 buckets, a well and 5 buildings");
            // 山腳小村：全景一張，每棟房舍各一張
            {
                var fogWas = (bool)Get(gc, "fogOn");
                Call(gc, "SetFog", false);
                float vy = MapGen.VillageY, vh = MapGen.VillageH * Vis.H;
                ShotScenic("V-village", new Vector3(6.5f, vh + 7.5f, vy + 12.5f), new Vector3(6.5f, vh, vy + 3.5f));
                // 後山與斷魂崖
                ShotScenic("W3-mesa-south", new Vector3(MapGen.MesaX + 3f, 9.5f, MapGen.MesaY + 13f), new Vector3(MapGen.MesaX, 3.2f, MapGen.MesaY));
                ShotScenic("W4-mesa-north", new Vector3(MapGen.MesaX - 2f, 7.5f, MapGen.MesaY - 11f), new Vector3(MapGen.MesaX, 3.2f, MapGen.MesaY));
                ShotWorld("W5-whole-map", 1600, 900);
                ShotScenic("V-village-north", new Vector3(6.5f, vh + 3.2f, vy + 6.2f), new Vector3(6.5f, vh + 0.8f, vy + 1f));
                ShotScenic("V-village-south", new Vector3(6f, vh + 3.2f, vy + 1.6f), new Vector3(6f, vh + 0.8f, vy + 7f));
                Call(gc, "SetFog", fogWas);
            }

            // 掉在地上的道具：在我方附近放三樣，拍一張（留在場上無妨）
            {
                var actor = battle.active;
                Item[] show = { Item.Salve, Item.Thunder, Item.Grapnel };
                Vector3 mid = Vector3.zero;
                int placed = 0;
                for (int i = 0; i < show.Length; i++)
                {
                    int lx = actor.x + 1 + i, ly = actor.y + 2, lz = w.TopStand(lx, ly);
                    if (lz < 0) continue;
                    int lc = w.Idx(lx, ly, lz);
                    if (w.occ[lc] >= 0 || battle.PropAt(lc) != null) continue;
                    var lp = battle.AddProp(PropKind.Loot, lc, show[i].name);
                    lp.item = show[i];
                    lp.items.Add(show[i]);
                    pv.Sync(lp);
                    mid += Vis.Cell(w, lc);
                    placed++;
                }
                if (placed > 0)
                {
                    mid /= placed;
                    ShotScenic("O-Loot", mid + new Vector3(0.3f, 1.3f, -2.4f), mid + Vector3.up * 0.15f);
                }
                foreach (var it in new[] { Item.Salve, Item.QiPill, Item.Antidote, Item.Lime, Item.SmokeBomb, Item.Thunder, Item.Caltrops, Item.Venom, Item.Grapnel })
                    if (pv.ItemMesh(it) == null || pv.ItemMesh(it).vertexCount == 0) problems.Add("item " + it.name + " has no model");
            }

            // 對話框：暫時把行動中的俠客挪到路人旁邊，開啟對話、截圖、復原
            Prop npc = null;
            foreach (var p in battle.props) if (p.kind == PropKind.Npc) npc = p;
            if (npc == null) return;
            var u = battle.active;
            int back = battle.CellOf(u);
            int side = FindCell(battle, (x, y, z) => Math.Max(Math.Abs(x - w.X(npc.cell)), Math.Abs(y - w.Y(npc.cell))) == 1 && Math.Abs(z - w.Z(npc.cell)) <= 1);
            if (side < 0) { problems.Add("no free cell next to the NPC"); return; }
            Teleport(battle, u, side);
            Call(gc, "OpenDialog", npc, null);
            Shot("7-dialog");
            var hud = (Hud)Get(gc, "hud");
            if (!hud.DialogOpen) problems.Add("dialog did not open");
            hud.HideDialog();
            Set(gc, "talking", false);
            Set(gc, "talkNpc", null);
            // 店家的對話框
            Prop shop = null;
            foreach (var p in battle.props) if (p.kind == PropKind.Building && p.shop == ShopKind.Smithy) shop = p;
            int door = shop != null ? Orth(battle, shop.cell) : -1;
            if (door < 0) problems.Add("no free cell next to the smithy");
            else
            {
                Teleport(battle, u, door);
                if (battle.WhyNot(u, shop) != null) problems.Add("the smithy should be open while exploring: " + battle.WhyNot(u, shop));
                Call(gc, "OpenShop", shop, null);
                Shot("7b-shop");
                if (!hud.DialogOpen) problems.Add("shop dialog did not open");
                // 商店的買與賣
                Call(gc, "OnDialogPick", 2);
                if (!hud.ListOpen || hud.DialogOpen) problems.Add("the store panel did not open from the shop dialog");
                Call(gc, "OnListPick", 3, 1);
                Shot("7c-store-buy");
                int silverWas = battle.silver, stashWas = battle.stash.Count;
                battle.silver = 200;
                Call(gc, "OnListPick", 3, 1); // 再點一次：買下
                if (battle.stash.Count != stashWas + 1) problems.Add("clicking a store row twice should buy it");
                Call(gc, "OnListPick", 0, 1);
                Call(gc, "OnListPick", 2, 2);
                Shot("7d-store-sell");
                Call(gc, "OnListPick", 3, 0);
                Call(gc, "OnListPick", 3, 0); // 賣掉第一件
                if (battle.stash.Count != stashWas) problems.Add("clicking a sell row twice should sell it");
                battle.silver = silverWas;
                Call(gc, "CloseList");
                if (hud.ListOpen || !hud.DialogOpen) problems.Add("closing the store should return to the shop dialog");
                hud.HideDialog();
                Set(gc, "talking", false);
                Set(gc, "talkNpc", null);
                // 行李整理：只看兵器、依名稱排序
                Call(gc, "OpenList", (Prop)null);
                Shot("7e-bag-all");
                Call(gc, "OnListPick", 1, 1);
                Call(gc, "OnListPick", 2, 1);
                Call(gc, "OnListPick", 3, 2);
                Shot("7f-bag-weapons-by-name");
                if (!hud.ListOpen) problems.Add("the bag panel did not open");
                Call(gc, "OnListPick", 2, 0);
                Call(gc, "CloseList");
                if (hud.ListOpen) problems.Add("the bag panel did not close");
                // 人物面板
                Call(gc, "ToggleHero");
                Shot("7g-hero");
                if (!hud.ListOpen) problems.Add("the hero panel did not open");
                Call(gc, "OnListPick", 1, 1);
                Call(gc, "OnListPick", 5, 0);
                Shot("7h-hero-feats");
                Call(gc, "CloseList");
                if (hud.ListOpen) problems.Add("the hero panel did not close");
                // 熟練度面板
                Call(gc, "ToggleMastery");
                Shot("7i-mastery-weapons");
                if (!hud.ListOpen) problems.Add("the mastery panel did not open");
                Call(gc, "OnListPick", 1, 2);
                Call(gc, "OnListPick", 2, 1);
                Shot("7j-mastery-talents");
                Call(gc, "CloseList");
                if (hud.ListOpen) problems.Add("the mastery panel did not close");
                battle.Drain();
            }
            Teleport(battle, u, back);
            pv.Face(npc, Vis.Cell(w, npc.cell) + new Vector3(npc.fx, 0, npc.fy));
            ((List<UnitView>)Get(gc, "views"))[u.id].root.rotation = Quaternion.LookRotation(new Vector3(u.fx, 0, u.fy));
        }

        // 與 cell 正交相鄰、沒人、高度差 1 層內的格子
        static int Orth(Battle b, int cell)
        {
            var w = b.world;
            int cx = w.X(cell), cy = w.Y(cell), cz = w.Z(cell);
            return FindCell(b, (x, y, z) => Math.Abs(x - cx) + Math.Abs(y - cy) == 1 && Math.Abs(z - cz) <= 1);
        }

        static Prop FirstProp(Battle b, PropKind kind, int skip = 0)
        {
            foreach (var p in b.props) if (p.kind == kind && skip-- == 0) return p;
            return null;
        }

        static void ExpectP(bool cond, string what) { if (!cond) problems.Add("prop scenario: " + what); }

        /// <summary>寶箱、絆鈴索、芒草、滾石、路人交談、喝令、士氣，各跑一組純規則層的情境。</summary>
        static void PropScenarios()
        {
            var log = new StringBuilder();

            // ── 寶箱 ──
            log.AppendLine("===== 寶箱 =====");
            var b = Scenario.Create(); var w = b.world; b.Start();
            {
                var hero = b.units[2];
                var chest = FirstProp(b, PropKind.Chest);
                int side = chest != null ? Orth(b, chest.cell) : -1;
                if (side < 0) problems.Add("prop scenario: cannot stand next to the chest");
                else
                {
                    Teleport(b, hero, side);
                    hero.hp = 10;
                    hero.freeLeft = false;
                    bool gated = b.WhyNot(hero, chest) != null && !b.Interact(hero, chest);
                    int tries = 0;
                    while (!chest.open && tries++ < 40) { hero.freeLeft = true; b.Interact(hero, chest); }
                    hero.freeLeft = true;
                    bool emptyAfter = !b.Interact(hero, chest);
                    Dump(b, log);
                    Note("Prop scenario chest: needs the free interaction " + gated + ", opened after " + tries + " tries, bag now holds salve ×" + b.BagCount(hero, Item.Salve) + " and qi pill ×" + b.BagCount(hero, Item.QiPill)
                        + ", cannot be opened twice " + emptyAfter + ", still blocks its cell " + w.blocked[chest.cell]);
                    ExpectP(gated, "opening a chest should need the once-per-turn free interaction");
                    ExpectP(chest.open && b.BagCount(hero, Item.Salve) == 3 && b.BagCount(hero, Item.QiPill) == 2, "a chest's contents (2 salves, 1 qi pill) should go into the opener's bag");
                    ExpectP(emptyAfter, "an empty chest cannot be opened again");
                }
            }

            // ── 絆鈴索 ──
            log.AppendLine("===== 絆鈴索 =====");
            b = Scenario.Create(); w = b.world; b.Start();
            {
                // 在我方出生點旁另外埋兩條，遠離敵人，才不會被其他因素干擾
                Unit brawler = b.units[1], sword = b.units[0];
                int c1 = Orth(b, b.CellOf(brawler));
                Prop t1 = c1 >= 0 ? b.AddProp(PropKind.Trap, c1, "絆鈴索", 20) : null; // 藏得極好：沒人看得出來
                Prop t2 = null;
                int s1 = t1 != null ? b.CellOf(brawler) : -1;
                if (s1 < 0) problems.Add("prop scenario: cannot stand next to the first trap");
                else
                {
                    // 石破山沒看出來，一腳踩上去
                    b.Observe();
                    bool unseen = !t1.found;
                    int hp0 = brawler.hp, alerts0 = b.alerts;
                    brawler.moveLeft = 5;
                    b.ComputeReach(brawler);
                    bool moved = b.Move(brawler, t1.cell);
                    Dump(b, log);
                    Note("Prop scenario trap sprung: unnoticed by a dull eye " + unseen + ", moved " + moved + ", trap gone " + t1.gone + ", hp " + hp0 + " → " + brawler.hp
                        + ", alerts " + alerts0 + " → " + b.alerts + ", hero known " + (brawler.knownCell >= 0));
                    ExpectP(unseen, "a hero with low perception should not notice the tripwire");
                    ExpectP(moved && t1.gone && brawler.hp < hp0, "stepping on a tripwire should spring it and hurt");
                    ExpectP(brawler.knownCell >= 0 && b.alerts > alerts0, "a sprung tripwire should alert the camp");
                }
                int c2 = sword.alive ? Orth(b, b.CellOf(sword)) : -1;
                if (c2 >= 0) t2 = b.AddProp(PropKind.Trap, c2, "絆鈴索", 12);
                if (t2 == null) problems.Add("prop scenario: cannot stand next to the second trap");
                else
                {
                    // 沈青嵐眼尖，就在旁邊，一看就發現，然後拆掉
                    b.Observe();
                    bool found = t2.found, blocked = w.blocked[t2.cell];
                    sword.moveLeft = 6;
                    b.ComputeReach(sword);
                    bool walkable = b.pf.reach.Contains(t2.cell);
                    int tries = 0;
                    while (!t2.gone && tries++ < 60) { sword.actionLeft = true; b.Interact(sword, t2); }
                    Dump(b, log);
                    Note("Prop scenario trap found: noticed by a sharp eye " + found + ", then blocks the path " + (blocked && !walkable) + ", removed after " + tries + " tries, cell free again " + !w.blocked[t2.cell]);
                    ExpectP(found && blocked && !walkable, "a sharp-eyed hero should spot the tripwire and it should then block the path");
                    ExpectP(t2.gone && !w.blocked[t2.cell], "a tripwire should be removable and free its cell");
                }
            }

            // ── 芒草叢 ──
            log.AppendLine("===== 芒草叢 =====");
            b = Scenario.Create(); w = b.world; b.Start();
            {
                Unit hero = b.units[0], bandit = b.units[3];
                int near = FindCell(b, (x, y, z) => Cheb(bandit, x, y) >= 2 && Cheb(bandit, x, y) <= Battle.PlainSight
                    && Vision.InFront(bandit.x, bandit.y, bandit.fx, bandit.fy, x, y) && b.vision.CanSeeCell(bandit.x, bandit.y, bandit.z, bandit.fx, bandit.fy, x, y, z));
                if (near < 0) problems.Add("prop scenario: no cell in front of the bandit for the grass test");
                else
                {
                    hero.stealth = 30; Teleport(b, hero, near); b.Observe();
                    bool caughtBare = hero.knownCell >= 0;
                    b.Forget(hero);
                    b.AddProp(PropKind.Grass, near, "芒草叢");
                    hero.stealth = 30; b.Observe();
                    bool hidHigh = hero.knownCell < 0;
                    int per = b.Perception(bandit);
                    hero.stealth = per - 3; hero.stealthTold = false; b.Observe();
                    bool hidBonus = hero.knownCell < 0;
                    hero.stealth = per - 6; b.Observe();
                    bool caughtLow = hero.knownCell >= 0;
                    Dump(b, log);
                    Note("Prop scenario grass: caught in the open " + caughtBare + ", hidden in grass with a high roll " + hidHigh + ", +5 makes a marginal roll enough " + hidBonus + ", a poor roll still fails " + caughtLow);
                    ExpectP(caughtBare && hidHigh && hidBonus && caughtLow, "tall grass should hide a hero in plain sight and give +5 stealth, but not make them invisible");
                }
            }

            // ── 滾石 ──
            log.AppendLine("===== 滾石 =====");
            b = Scenario.Create(); w = b.world; b.Start();
            {
                Unit hero = b.units[1], bandit = b.units[3];
                var rock = FirstProp(b, PropKind.Boulder);
                if (rock == null) problems.Add("prop scenario: no boulder on the map");
                else
                {
                    int rx = w.X(rock.cell), ry = w.Y(rock.cell), start = rock.cell;
                    int north = w.Idx(rx, ry - 1, w.TopStand(rx, ry - 1)), south = w.Idx(rx, ry + 1, w.TopStand(rx, ry + 1));
                    Teleport(b, hero, north);
                    if (w.occ[south] < 0) Teleport(b, bandit, south);
                    int hp0 = bandit.hp, tries = 0;
                    hero.actionLeft = false;
                    bool gated = !b.Interact(hero, rock);
                    while (rock.cell == start && !rock.gone && bandit.hp == hp0 && tries++ < 30) { hero.actionLeft = true; b.Interact(hero, rock); }
                    Dump(b, log);
                    bool flags = !rock.gone ? w.blocked[rock.cell] && (rock.cell == start || !w.blocked[start]) : !w.blocked[start];
                    Note("Prop scenario boulder at (" + rx + "," + ry + "): needs an action " + gated + ", pushed after " + tries + " tries, rolled to (" + w.X(rock.cell) + "," + w.Y(rock.cell) + "," + w.Z(rock.cell)
                        + "), sunk " + rock.gone + ", bandit hp " + hp0 + " → " + bandit.hp + " alive " + bandit.alive + ", blocking flags consistent " + flags);
                    ExpectP(gated, "pushing a boulder should need an action");
                    ExpectP(bandit.hp < hp0, "a boulder pushed onto a bandit should hurt him");
                    ExpectP(flags, "blocking flags should follow the boulder");
                    ExpectP(bandit.alive || rock.cell != start || rock.gone, "the boulder should roll on after crushing its victim");
                }
            }

            // ── 路人交談 ──
            log.AppendLine("===== 路人交談 =====");
            b = Scenario.Create(); w = b.world; b.Start();
            {
                Unit hero = b.units[0], knife = b.units[2];
                var npc = FirstProp(b, PropKind.Npc);
                int side = npc != null ? Orth(b, npc.cell) : -1;
                if (side < 0) problems.Add("prop scenario: cannot stand next to the NPC");
                else
                {
                    bool farRefused = b.Talk(hero, npc, TalkWay.Persuade) == null;
                    Teleport(b, hero, side);
                    hero.hp = 20;
                    string first = b.Talk(hero, npc, TalkWay.Persuade);
                    bool onceOnly = !b.CanTalk(hero, npc, TalkWay.Persuade);
                    int tries = 1;
                    while (!(npc.guided && npc.gave) && tries++ < 60) { npc.tried = 0; b.Talk(hero, npc, TalkWay.Persuade); }
                    bool revealed = false;
                    int trapsFound = 0;
                    foreach (var e in b.Drain())
                    {
                        if (e.type == EvType.Reveal && e.path.Length > 0) revealed = true;
                        if (e.type == EvType.Log) log.AppendLine("  " + Tags.Replace(e.text, ""));
                    }
                    foreach (var p in b.props) if (p.kind == PropKind.Trap && p.found) trapsFound++;
                    Note("Prop scenario talk (persuade): refused from afar " + farRefused + ", first reply " + (first != null) + ", one try per hero per approach " + onceOnly + ", guided after " + tries
                        + " tries, attitude " + Prop.AttitudeNames[npc.attitude] + ", map revealed " + revealed + ", traps shown " + trapsFound + "/2, salves in bag " + b.BagCount(hero, Item.Salve));
                    ExpectP(farRefused && first != null && onceOnly, "talking needs to be adjacent, and each hero gets one try per approach");
                    ExpectP(npc.guided && revealed && trapsFound == 2, "a persuaded woodcutter should reveal the camp and both tripwires");
                    ExpectP(npc.attitude == 2 && npc.gave && b.BagCount(hero, Item.Salve) == 2, "a friendly woodcutter should hand over a salve");
                }

                // 另一場：威嚇失敗會讓他大叫
                b = Scenario.Create(); w = b.world; b.Start();
                knife = b.units[2];
                npc = FirstProp(b, PropKind.Npc);
                side = npc != null ? Orth(b, npc.cell) : -1;
                if (side >= 0)
                {
                    Teleport(b, knife, side);
                    int tries = 0;
                    bool failed = false;
                    while (!failed && tries++ < 80)
                    {
                        npc.tried = 0; npc.attitude = 1; npc.guided = true; // 只測失敗的後果
                        int before = npc.attitude;
                        b.Talk(knife, npc, TalkWay.Intimidate);
                        failed = npc.attitude < before;
                    }
                    Dump(b, log);
                    Note("Prop scenario talk (failed threat): failed after " + tries + " tries, he cried out and exposed the hero " + (knife.knownCell >= 0) + ", attitude " + Prop.AttitudeNames[npc.attitude]
                        + ", refuses to talk " + (b.WhyNot(knife, npc) != null));
                    ExpectP(failed && knife.knownCell >= 0, "a failed threat should make the woodcutter cry out and expose the hero");
                    ExpectP(npc.attitude == 0 && b.WhyNot(knife, npc) != null, "a hostile woodcutter should refuse to talk");
                }
            }

            // ── 喝令與士氣 ──
            log.AppendLine("===== 喝令與士氣 =====");
            b = Scenario.Create(); w = b.world; b.Start();
            {
                Unit hero = b.units[1], weak = b.units[3], fresh = b.units[4], boss = b.units[8];
                int side = Orth(b, b.CellOf(weak));
                if (side < 0) problems.Add("prop scenario: cannot stand next to the bandit");
                else
                {
                    Teleport(b, hero, side); hero.stealth = -99; b.Observe();
                    weak.hp = 5;
                    int dcWeak = b.ShoutDc(weak), dcFresh = b.ShoutDc(fresh), dcBoss = b.ShoutDc(boss);
                    int cell = b.CellOf(weak);
                    hero.actionLeft = true;
                    bool used = b.UseSkill(hero, Db.Shout, weak, -1);
                    bool yielded = weak.fled && !weak.alive && w.occ[cell] < 0;

                    int side2 = Orth(b, b.CellOf(fresh));
                    bool cowed = false, shrugged = false;
                    if (side2 >= 0)
                    {
                        Teleport(b, hero, side2); b.Observe();
                        int tries = 0;
                        while (fresh.fright == 0 && tries++ < 40)
                        {
                            fresh.defied = 0; hero.actionLeft = true;
                            b.UseSkill(hero, Db.Shout, fresh, -1);
                            if (fresh.fright == 0 && fresh.defied != 0 && !b.CanTarget(hero, Db.Shout, fresh)) shrugged = true;
                        }
                        cowed = fresh.fright > 0 && fresh.alive
                            && b.AdvReasons(fresh, Db.Saber, fresh.x, fresh.y, fresh.z, hero).Contains("膽寒");
                    }
                    // 喝令失敗一次，同一個人就不再吃這一套：對寨主（難度最高）反覆喝令直到失敗一次，再確認不能指定、也使不出來
                    int side3 = Orth(b, b.CellOf(boss));
                    bool defied = false, refused = false;
                    int shouts = 0;
                    if (side3 >= 0)
                    {
                        Teleport(b, hero, side3); b.Observe();
                        while (!defied && shouts++ < 300)
                        {
                            boss.defied = 0; boss.fright = 0; hero.actionLeft = true;
                            b.UseSkill(hero, Db.Shout, boss, -1);
                            defied = (boss.defied & (1 << hero.id)) != 0;
                        }
                        hero.actionLeft = true;
                        refused = defied && boss.alive && !b.CanTarget(hero, Db.Shout, boss) && !b.UseSkill(hero, Db.Shout, boss, -1) && hero.actionLeft;
                    }
                    Dump(b, log);
                    Note("Prop scenario shout: DC wounded bandit " + dcWeak + " / healthy bandit " + dcFresh + " / boss " + dcBoss + "; wounded bandit surrendered " + (used && yielded)
                        + ", healthy bandit frightened " + cowed + ", a failed shout stops working on him " + shrugged + " (only checked if a failure occurred)"
                        + "; the chief defied a shout after " + shouts + " tries " + defied + " and cannot be shouted at again by the same hero " + refused);
                    ExpectP(defied && refused, "a failed shout should stop working on the same foe for that hero");
                    ExpectP(dcWeak < dcFresh && dcFresh < dcBoss, "shout DC should be lowest for a wounded bandit and highest for the boss");
                    ExpectP(used && yielded, "a wounded bandit should surrender to a successful shout and leave the field");
                    ExpectP(cowed, "a healthy bandit should be frightened (attack disadvantage) by a successful shout");
                }

                // 士氣：寨主一倒，嘍囉各自擲定力豁免
                b = Scenario.Create(); w = b.world; b.Start();
                boss = b.units[8];
                Call(b, "Damage", boss, 999, false);
                var sb2 = new StringBuilder();
                Dump(b, sb2);
                log.Append(sb2);
                int fled = 0, stood = 0;
                foreach (var x in b.units) if (x.team == 1 && !x.boss) { if (x.fled) fled++; else if (x.alive) stood++; }
                string text = sb2.ToString();
                int rolls = System.Text.RegularExpressions.Regex.Matches(text, "定力豁免").Count;
                Note("Prop scenario morale: boss down → announced " + text.Contains("軍心大亂") + ", saves rolled " + rolls + ", fled " + fled + ", stood firm " + stood + ", battle over " + b.over);
                ExpectP(text.Contains("軍心大亂") && rolls == 5 && fled + stood == 5, "when the boss falls every remaining bandit should roll morale once");
                ExpectP(fled < 5 ? b.over == 0 : b.over == 1, "the battle should end only if everyone is gone");
            }

            File.WriteAllText(Path.Combine(outDir, "prop-scenarios.txt"), log.ToString(), Encoding.UTF8);
        }

        // ───────── 八方向移動、縱躍、碰撞體積 ─────────

        static void ExpectM(bool cond, string what) { if (!cond) problems.Add("move scenario: " + what); }

        // 以 (x0,y0) 為西南角、寬 cols 深 rows 的一塊地是否全部同高、可站、沒人沒東西、角落沒有擺設
        static bool FlatPatch(Battle b, int x0, int y0, int cols, int rows, out int z)
        {
            var w = b.world;
            z = -1;
            if (x0 < 0 || y0 < 0 || x0 + cols > Math.Min(w.W, 24) || y0 + rows > w.D) return false; // 只在原本的山谷裡找（東邊是後來擴出來的）
            for (int y = y0; y < y0 + rows; y++)
                for (int x = x0; x < x0 + cols; x++)
                {
                    int t = w.TopStand(x, y);
                    if (t < 0 || (z >= 0 && t != z)) return false;
                    z = t;
                    int c = w.Idx(x, y, t);
                    if (w.occ[c] >= 0 || w.blocked[c] || b.PropAt(c) != null) return false;
                    if (w.Get(x, y, t + 2) != Block.Air || w.Get(x, y, t + 3) != Block.Air) return false; // 頭頂要空，才能縱躍
                }
            for (int y = y0; y <= y0 + rows; y++)
                for (int x = x0; x <= x0 + cols; x++)
                    if (w.CornerAt(x, y) != 0) return false;
            return true;
        }

        static void MoveScenarios()
        {
            var b = Scenario.Create();
            var w = b.world;
            b.Start();
            Unit sword = b.units[0], brawler = b.units[1];

            int bamboo = 0, lantern = 0, banner = 0;
            foreach (byte k in w.corner) { if (k == Decor.Bamboo) bamboo++; else if (k == Decor.Lantern) lantern++; else if (k == Decor.Banner) banner++; }
            Note("Move scenario decor: bamboo clumps " + bamboo + ", stone lanterns " + lantern + ", banners " + banner);
            ExpectM(bamboo > 0 && lantern == 4 && banner == 3, "corner decor should be placed by the rules layer (bamboo, 4 lanterns, 3 banners)");

            // 找一塊 3×5 的平地做實驗
            int px = -1, py = -1, pz = -1;
            for (int y = 0; y < w.D && px < 0; y++)
                for (int x = 0; x < w.W; x++)
                {
                    int z;
                    if (FlatPatch(b, x, y, 3, 5, out z)) { px = x; py = y; pz = z; break; }
                }
            if (px < 0) { problems.Add("move scenario: no flat 3x5 patch to test on"); return; }
            int A = w.Idx(px, py + 2, pz), M = w.Idx(px + 1, py + 2, pz), B = w.Idx(px + 2, py + 2, pz), diag = w.Idx(px + 1, py + 3, pz);

            // 斜走：一步到位
            Teleport(b, sword, A);
            sword.moveLeft = 1;
            b.ComputeReach(sword);
            int diagCost = b.pf.CostOf(diag);
            // 角落立了竹叢：斜向過不去
            w.SetCorner(px + 1, py + 3, Decor.Bamboo);
            b.ComputeReach(sword);
            int diagBlocked = b.pf.CostOf(diag);
            w.SetCorner(px + 1, py + 3, Decor.None);
            Note("Move scenario diagonal on flat ground at (" + px + "," + (py + 2) + "): cost " + diagCost + ", with bamboo on the corner " + diagBlocked + " (-1 = cannot)");
            ExpectM(diagCost == 1, "a diagonal step on flat ground should cost 1");
            ExpectM(diagBlocked == -1, "a diagonal step across a corner with bamboo should be impossible");

            // 縱躍：把正前方一排三格都堵住，輕功 2 的人直接躍過，輕功 1 的人只能繞路
            w.blocked[M] = true; w.blocked[w.Idx(px + 1, py + 1, pz)] = true; w.blocked[w.Idx(px + 1, py + 3, pz)] = true;
            sword.moveLeft = 9;
            b.ComputeReach(sword);
            int leapCost = b.pf.CostOf(B);
            var route = leapCost > 0 ? b.pf.Path(B) : new int[0];
            bool leapt = route.Length == 2 && !b.pf.Adjacent(route[0], route[1]);
            bool moved = leapCost > 0 && b.Move(sword, B);
            bool landed = b.CellOf(sword) == B && w.occ[B] == sword.id && w.occ[A] < 0 && sword.moveLeft == 9 - leapCost;
            b.Drain();
            Teleport(b, brawler, A);
            brawler.moveLeft = 9;
            b.ComputeReach(brawler);
            int walkCost = b.pf.CostOf(B);
            w.blocked[M] = false; w.blocked[w.Idx(px + 1, py + 1, pz)] = false; w.blocked[w.Idx(px + 1, py + 3, pz)] = false;
            Note("Move scenario leap over a blocked row: light-footed hero cost " + leapCost + " in one jump " + leapt + ", moved and landed " + (moved && landed)
                + "; heavy hero has to walk round, cost " + walkCost + "; leap ranges by jump 1/2/5 = " + Pathfinder.LeapRange(1) + "/" + Pathfinder.LeapRange(2) + "/" + Pathfinder.LeapRange(5));
            ExpectM(leapCost == 3 && leapt, "a hero with jump 2 should leap over one blocked cell for 3 points");
            ExpectM(moved && landed, "a leap should move the unit and keep the board consistent");
            ExpectM(walkCost > leapCost || walkCost == -1, "a hero with jump 1 cannot leap and must take the long way");

            // 明確的跳躍：前面明明走得過去，也照樣往那個方向躍到最遠
            {
                Teleport(b, brawler, w.Idx(px, py, pz));
                Teleport(b, sword, A);
                sword.moveLeft = 9;
                int jc;
                int land = b.LeapCell(sword, 1, 0, out jc);
                bool jumped = b.Leap(sword, 1, 0) && b.CellOf(sword) == B && sword.moveLeft == 9 - jc && w.occ[A] < 0;
                sword.moveLeft = 2;
                bool tooTired = !b.Leap(sword, -1, 0);                // 跳一次要 3 點
                brawler.moveLeft = 9;
                bool heavyCant = !b.Leap(brawler, 0, 1);              // 輕功 1 的人跳不起來
                sword.moveLeft = 9;
                bool noDir = !b.Leap(sword, 0, 0);
                b.Drain();
                Note("Move scenario jump key: lands 2 cells away " + (land == B) + " for " + jc + " points, moved " + jumped + ", refused without enough movement " + tooTired
                    + ", refused for a hero with jump 1 " + heavyCant + ", no direction refused " + noDir);
                ExpectM(land == B && jc == 3 && jumped, "an explicit leap should carry a light-footed hero 2 cells for 3 points even over open ground");
                ExpectM(tooTired && heavyCant && noDir, "a leap should be refused without movement, without the skill, or without a direction");
            }

            // 滾石的體積：擋視線，而且點得到本體
            // 先把兩人挪到這塊地的角落，中間那一排淨空
            Teleport(b, brawler, w.Idx(px, py, pz));
            Teleport(b, sword, w.Idx(px, py + 4, pz));
            bool losBefore = VoxelRay.Los(w, px, py + 2, pz, px + 2, py + 2, pz);
            var rock = b.AddProp(PropKind.Boulder, M, "山岩", 10);
            bool losAfter = VoxelRay.Los(w, px, py + 2, pz, px + 2, py + 2, pz);
            int coverSide = b.CoverBonus(Db.Bow, px, py + 1, pz, px + 2, py + 2, pz);
            // 從 A 的頭頂高度水平射向滾石的上半部
            int picked = VoxelRay.PickCell(w, px + 0.5f, py + 2.5f, pz + 1.5f, 1, 0, 0);
            Note("Move scenario boulder volume: line of sight across it " + losBefore + " → " + losAfter + ", cover from an angle +" + coverSide
                + ", clicking its upper half picks its cell " + (picked == M));
            ExpectM(losBefore && !losAfter, "a boulder should block line of sight");
            ExpectM(picked == M, "clicking the boulder's body should select its cell");

            // 路人的體積：點身體也選得到
            Prop npc = FirstProp(b, PropKind.Npc);
            if (npc != null)
            {
                int nx = w.X(npc.cell), ny = w.Y(npc.cell), nz = w.Z(npc.cell);
                // 從正上方往下點他的頭頂：沒有體積的話會點到…其實也是同一格，所以改從側面、他胸口的高度水平射過去
                bool clear = nx >= 1 && w.Get(nx - 1, ny, nz + 1) == Block.Air && w.occ[w.Idx(nx - 1, ny, nz)] < 0 && w.propAt[w.Idx(nx - 1, ny, nz + 1)] < 0;
                int hit = clear ? VoxelRay.PickCell(w, nx - 0.5f, ny + 0.5f, nz + 1.5f, 1, 0, 0) : -2;
                Note("Move scenario NPC volume: clicking his upper body picks his cell " + (hit == npc.cell) + (clear ? "" : " (skipped: no clear line from the west)"));
                if (clear) ExpectM(hit == npc.cell, "clicking the NPC's body should select his cell");
            }
        }

        // ───────── 裝備與道具 ─────────

        static void ExpectG(bool cond, string what) { if (!cond) problems.Add("gear scenario: " + what); }

        // 反覆出手直到打中一次（目標氣血先灌滿，才不會被打倒）。回傳主目標這一下掉了多少血
        static int HitOnce(Battle b, Unit u, Unit t)
        {
            for (int i = 0; i < 80; i++)
            {
                t.hp = t.maxHp = 200;
                u.actionLeft = true;
                b.UseSkill(u, u.skills[0], t, -1);
                if (t.hp < 200) return 200 - t.hp;
            }
            return 0;
        }

        // 連打 n 次，回傳會心的比例
        static float CritRate(Battle b, Unit u, Unit t, int n)
        {
            int crits = 0, swings = 0;
            b.Drain();
            for (int i = 0; i < n; i++)
            {
                t.hp = t.maxHp = 500;
                u.actionLeft = true;
                b.UseSkill(u, u.skills[0], t, -1);
                foreach (var e in b.Drain()) if (e.type == EvType.Attack) { swings++; if (e.flag) crits++; }
            }
            return swings > 0 ? crits / (float)swings : 0;
        }

        static void GearScenarios()
        {
            var log = new StringBuilder();

            // ── 初始配裝的數值應與改版前相同 ──
            var b = Scenario.Create();
            var w = b.world;
            Unit sword = b.units[0], brawler = b.units[1], knife = b.units[2], bandit = b.units[3], archer = b.units[6], boss = b.units[8];
            string stats = "";
            foreach (var u in new[] { sword, brawler, knife, bandit, archer, boss })
                stats += " " + u.name + " AC" + u.Ac + " mv" + u.move + " " + u.skills[0].name + "(" + u.skills[0].dmg + (u.skills[0].melee ? " r" + u.skills[0].reach : " rng" + u.skills[0].range) + " crit" + u.skills[0].critMin + ")";
            Note("Gear scenario baseline:" + stats);
            ExpectG(sword.Ac == 15 && brawler.Ac == 14 && knife.Ac == 15 && bandit.Ac == 12 && archer.Ac == 12 && boss.Ac == 15, "starting gear should give the same defence as before (15/14/15/12/12/15)");
            ExpectG(sword.move == 6 && brawler.move == 5 && knife.move == 6 && boss.move == 5, "starting gear should give the same movement as before (plate costs 1)");
            ExpectG(brawler.Clanky && !sword.Clanky && !knife.Clanky, "only the plate-wearer should have stealth disadvantage");
            ExpectG(sword.skills[0].critMin == 19 && sword.skills[0].reach == 1 && bandit.skills[0].sweep == Sweep.Arc && archer.skills[0].range == 7 && !archer.skills[0].melee
                && knife.skills[0].range == 6 && boss.skills[0].dmg.sides == 10, "basic attacks should come from the weapon class (sword crit 19+, blade sweeps, short bow range 7)");
            ExpectG(sword.skills.Length == 6 && sword.skills[1] == Db.Flurry, "skills should be the weapon strike followed by the hero's own arts");

            // ── 戰前換裝 ──
            bool spearOn = b.Equip(sword, Slot.MainHand, Gears.Spear);
            var sp = sword.skills[0];
            bool spearOk = spearOn && sp.reach == 2 && sp.sweep == Sweep.Line && b.stash.Contains(Gears.QingFeng) && !b.stash.Contains(Gears.Spear) && sword.look.weapon == WeaponKind.Spear;
            bool shieldRefused = !b.Equip(sword, Slot.OffHand, Gears.RattanShield);
            bool mismatch = b.Mismatch(sword, Db.Flurry) && b.AtkBonus(sword, Db.Flurry) == sword.Mod(Stat.Dex) + Db.Prof - 2 && b.CanUse(sword, Db.Flurry) == b.CanUse(sword, Db.Heal);
            b.Equip(sword, Slot.MainHand, Gears.SerpentSpear);
            int longReach = sword.skills[0].reach;
            b.Equip(sword, Slot.MainHand, Gears.NineWhip);
            int whipReach = sword.skills[0].reach;
            b.Equip(sword, Slot.MainHand, Gears.Saber);
            bool shieldOn = b.Equip(sword, Slot.OffHand, Gears.RattanShield);
            int acShield = sword.Ac;
            b.Equip(sword, Slot.Upper, Gears.Chain);
            int acChain = sword.Ac; bool chainNoisy = sword.Clanky;
            b.Equip(sword, Slot.Feet, Gears.SwiftBoots);
            b.Equip(sword, Slot.Waist, Gears.Satchel);
            b.Equip(sword, Slot.Charm1, Gears.Mirror);
            b.Equip(sword, Slot.Charm2, Gears.Tally);
            Note("Gear scenario equip: spear gives reach 2 + line + look " + spearOk + ", shield refused with a two-hander " + shieldRefused + ", sword art with a spear is −2 but usable " + mismatch
                + ", serpent spear reach " + longReach + ", whip reach " + whipReach + ", shield on with a one-hander " + shieldOn + " AC " + acShield + ", chain mail AC " + acChain + " noisy " + chainNoisy
                + ", boots move " + sword.move + ", satchel bag " + sword.BagSize + ", two charms AC " + sword.Ac + " intimidate +" + sword.GearSkill(Talent.Intimidate));
            ExpectG(spearOk, "equipping a spear should change the basic attack, return the sword to the stash and change the model");
            ExpectG(shieldRefused, "a shield cannot be held with a two-handed weapon");
            ExpectG(mismatch, "a lenient art used with the wrong weapon should still be usable at −2");
            ExpectG(longReach == 3 && whipReach == 3, "special weapons should modify reach (serpent spear 3) and whips reach 3");
            ExpectG(shieldOn && acShield == 16, "a shield in the off hand should add its defence");
            ExpectG(acChain == 16 && chainNoisy, "chain mail: +2 defence, dexterity capped at +2, noisy (10 + 2 + 2 + 1 greaves + 1 shield)");
            ExpectG(sword.move == 7 && sword.BagSize == 8 && sword.Ac == 17 && sword.GearSkill(Talent.Intimidate) == 2, "boots, satchel and charms should apply their bonuses");

            bool strictBlocked = b.Equip(knife, Slot.MainHand, Gears.LongSword) && !b.CanUse(knife, Db.Rain) && b.Equip(knife, Slot.MainHand, Gears.WillowKnives);
            bool barehand = b.Equip(brawler, Slot.MainHand, null) && brawler.skills[0].name == "空手" && brawler.skills[0].dmg.sides == 4 && !b.Mismatch(brawler, Db.Palm);
            Note("Gear scenario arts: strict art (rain of needles) unusable without thrown weapons " + strictBlocked + ", bare hands count as fists for palm arts " + barehand);
            ExpectG(strictBlocked, "a strict art should be unusable with the wrong weapon and usable again with the right one");
            ExpectG(barehand, "unequipping the weapon should leave a 1d4 unarmed strike that still counts as fists");
            Dump(b, log);

            // ── 開打之後：只能換兵器，而且算一次隨手互動 ──
            b = Scenario.Create(); w = b.world; b.Start();
            sword = b.units[0]; brawler = b.units[1]; knife = b.units[2];
            {
                bool armourLocked = b.WhyNotEquip(sword, Slot.Upper, Gears.Chain) != null && !b.Equip(sword, Slot.Upper, Gears.Chain);
                sword.freeLeft = true;
                bool swapped = b.Equip(sword, Slot.MainHand, Gears.Spear) && !sword.freeLeft;
                bool onceOnly = !b.Equip(sword, Slot.MainHand, Gears.Saber);
                Note("Gear scenario in battle: armour cannot be changed " + armourLocked + ", weapon swap uses the free interaction " + swapped + ", only once a turn " + onceOnly);
                ExpectG(armourLocked && swapped && onceOnly, "in battle only weapons can be swapped, once per turn as the free interaction");
            }

            // ── 觸及、波及 ──
            int px = -1, py = -1, pz = -1;
            for (int y = 0; y < w.D && px < 0; y++)
                for (int x = 0; x < w.W; x++)
                {
                    int z;
                    if (FlatPatch(b, x, y, 3, 5, out z)) { px = x; py = y; pz = z; break; }
                }
            if (px < 0) problems.Add("gear scenario: no flat patch to test reach on");
            else
            {
                Unit f1 = b.units[3], f2 = b.units[4];
                Teleport(b, sword, w.Idx(px + 1, py, pz));
                Teleport(b, f1, w.Idx(px + 1, py + 1, pz));
                Teleport(b, f2, w.Idx(px + 1, py + 2, pz));
                sword.stealth = -99; b.Observe();
                var spear = sword.skills[0];
                bool reach2 = b.CanHit(spear, sword.x, sword.y, sword.z, f2.x, f2.y, f2.z);
                bool swordCant = !b.CanHit(Db.Sword, sword.x, sword.y, sword.z, f2.x, f2.y, f2.z);
                f2.hp = f2.maxHp = 200;
                int main = HitOnce(b, sword, f1);
                int lineSplash = 200 - f2.hp;

                // 換成單刀：兩個敵人並排站在面前
                sword.freeLeft = true;
                b.Equip(sword, Slot.MainHand, Gears.Saber);
                Teleport(b, f2, w.Idx(px, py + 1, pz));
                b.Observe();
                f2.hp = f2.maxHp = 200;
                int main2 = HitOnce(b, sword, f1);
                int arcSplash = 200 - f2.hp;
                // 站遠一點的人不會被橫掃波及
                Teleport(b, f2, w.Idx(px, py + 3, pz));
                f2.hp = f2.maxHp = 200;
                HitOnce(b, sword, f1);
                int farSplash = 200 - f2.hp;
                Dump(b, log);
                Note("Gear scenario reach: spear hits at 2 cells " + reach2 + ", sword cannot " + swordCant + "; spear hit for " + main + " and pierced the one behind for " + lineSplash
                    + "; sabre hit for " + main2 + " and swept the one beside for " + arcSplash + "; someone 2 cells away took " + farSplash);
                ExpectG(reach2 && swordCant, "a polearm should reach 2 cells and a sword only 1");
                ExpectG(main > 0 && lineSplash == Math.Max(1, main / 2), "a polearm should pierce the enemy behind for half damage");
                ExpectG(main2 > 0 && arcSplash == Math.Max(1, main2 / 2) && farSplash == 0, "a blade should sweep an adjacent enemy for half damage, and nobody farther away");

                // ── 會心率：短兵 18 以上、鈍器只有 20 ──
                Teleport(b, f2, w.Idx(px + 2, py + 4, pz));
                sword.freeLeft = true; b.Equip(sword, Slot.MainHand, Gears.DaggerG);
                HitOnce(b, sword, f1); // 先打一下，讓對方轉身面對，之後就沒有背襲與出其不意的優勢
                float dagger = CritRate(b, sword, f1, 500);
                sword.freeLeft = true; b.Equip(sword, Slot.MainHand, Gears.Mace);
                float mace = CritRate(b, sword, f1, 500);
                Note("Gear scenario crit rate over 500 swings: dagger " + (dagger * 100).ToString("0.0") + "% (expect about 15%), mace " + (mace * 100).ToString("0.0") + "% (expect about 5%)");
                ExpectG(dagger > 0.09f && dagger < 0.22f, "a dagger should crit on 18+ (about 15%)");
                ExpectG(mace > 0.015f && mace < 0.095f, "a mace should crit only on 20 (about 5%)");
                ExpectG(Gears.Info(WeaponClass.Blunt).critDice == 3 && sword.skills[0].critDice == 3, "blunt weapons should triple their damage dice on a crit");
            }

            // ── 道具 ──
            b = Scenario.Create(); w = b.world;
            sword = b.units[0]; brawler = b.units[1]; knife = b.units[2];
            bool beforeBattle = b.WhyNotUse(sword, Item.Salve, null) != null;
            b.Start();
            {
                int have = b.BagCount(sword, Item.Salve);
                bool fullRefused = b.WhyNotUse(sword, Item.Salve, null) != null;
                sword.hp = 10; sword.actionLeft = true; sword.bonusLeft = true;
                bool used = b.UseItem(sword, Item.Salve, null);
                bool spent = used && sword.hp > 10 && !sword.actionLeft && sword.bonusLeft && b.BagCount(sword, Item.Salve) == have - 1;
                bool noneLeft = !b.UseItem(sword, Item.Salve, null);
                sword.qi = 2;
                bool pill = b.UseItem(sword, Item.QiPill, null) && sword.qi > 2 && !sword.bonusLeft;
                // 唐小蝶巧手：用藥只花附加動作，還能餵給身邊的隊友
                int side = Orth(b, b.CellOf(brawler));
                bool fed = false, quick = false;
                if (side >= 0)
                {
                    Teleport(b, knife, side);
                    brawler.hp = 10; knife.actionLeft = true; knife.bonusLeft = true;
                    fed = b.UseItem(knife, Item.Salve, brawler) && brawler.hp > 10;
                    quick = knife.actionLeft && !knife.bonusLeft;
                }
                Dump(b, log);
                Note("Gear scenario items: unusable before battle " + beforeBattle + ", refused at full health " + fullRefused + ", salve heals and costs the action " + spent + ", gone after use " + noneLeft
                    + ", qi pill costs the bonus action " + pill + ", fed to an adjacent ally " + fed + ", nimble hands use only the bonus action " + quick);
                ExpectG(beforeBattle && fullRefused && spent && noneLeft, "a salve should heal, cost an action and be consumed");
                ExpectG(pill, "a qi pill should restore qi for a bonus action");
                ExpectG(fed && quick, "a hero with sleight of hand should use items as a bonus action, also on an adjacent ally");
            }
            File.WriteAllText(Path.Combine(outDir, "gear-scenarios.txt"), log.ToString(), Encoding.UTF8);
        }

        // ───────── 第二批地圖物件 ─────────

        static void ExpectP2(bool cond, string what) { if (!cond) problems.Add("prop2 scenario: " + what); }

        static void Props2Scenarios()
        {
            var log = new StringBuilder();
            var b = Scenario.Create();
            var w = b.world;
            b.Start();
            Unit sword = b.units[0], brawler = b.units[1], knife = b.units[2];

            // ── 藥草：走上去自動採 ──
            Prop herb = FirstProp(b, PropKind.Herb);
            int side = Orth(b, herb.cell);
            bool gathered = false;
            if (side >= 0)
            {
                int had = b.BagCount(sword, herb.item);
                Teleport(b, sword, side);
                sword.moveLeft = 6;
                b.ComputeReach(sword);
                gathered = b.Move(sword, herb.cell) && herb.gone && b.BagCount(sword, herb.item) == had + 1 && b.PropAt(herb.cell) == null;
            }

            // ── 告示牌、神龕 ──
            Prop notice = FirstProp(b, PropKind.Notice), shrine = FirstProp(b, PropKind.Shrine);
            side = Orth(b, notice.cell);
            Teleport(b, sword, side);
            bool read = b.Interact(sword, notice) && notice.open && b.NoticeText(notice).Contains("懸") && w.blocked[notice.cell];
            side = Orth(b, shrine.cell);
            Teleport(b, sword, side);
            int atk0 = b.AtkBonus(sword, sword.skills[0]);
            sword.actionLeft = true;
            bool prayed = b.Interact(sword, shrine) && sword.bless == 5 && b.AtkBonus(sword, sword.skills[0]) == atk0 + 2;
            sword.actionLeft = true;
            bool onceEach = !b.Interact(sword, shrine) && b.WhyNot(sword, shrine) != null;
            Teleport(b, knife, Orth(b, shrine.cell));
            knife.actionLeft = true;
            bool othersToo = b.Interact(knife, shrine);

            // ── 兵器架 ──
            Prop rack = FirstProp(b, PropKind.Rack);
            side = Orth(b, rack.cell);
            int stash0 = b.stash.Count, onRack = rack.gears.Count;
            bool named = rack.gears.Count > 0 && !b.stash.Contains(rack.gears[0]);
            Teleport(b, sword, side);
            sword.freeLeft = true;
            bool took = b.Interact(sword, rack) && rack.open && b.stash.Count == stash0 + onRack && b.stash.Contains(rack.gears[0]);
            sword.freeLeft = true;
            bool emptied = !b.Interact(sword, rack);

            // ── 拒馬：擋路、擋視線，用蠻力拆 ──
            Prop bar = FirstProp(b, PropKind.Barricade);
            int bx = w.X(bar.cell), by = w.Y(bar.cell), bz = w.Z(bar.cell);
            bool blocks = w.blocked[bar.cell] && w.wall[bar.cell] && !VoxelRay.Los(w, bx - 1, by, bz, bx + 1, by, bz);
            int west = w.Idx(bx - 1, by, w.TopStand(bx - 1, by));
            Teleport(b, brawler, west);
            int tries = 0;
            while (!bar.gone && tries++ < 40) { brawler.actionLeft = true; b.Interact(brawler, bar); }
            bool torn = bar.gone && !w.blocked[bar.cell] && !w.wall[bar.cell] && VoxelRay.Los(w, bx - 1, by, bz, bx + 1, by, bz);

            // ── 藤蔓：輕功 1 的人也爬得上崖頂 ──
            Prop vine = FirstProp(b, PropKind.Vine);
            int rise = w.Z(vine.link) - w.Z(vine.cell);
            Teleport(b, brawler, vine.cell);
            brawler.moveLeft = 6;
            b.ComputeReach(brawler);
            bool tooSteep = b.pf.CostOf(vine.link) < 0 || b.pf.CostOf(vine.link) > 6;
            brawler.actionLeft = true;
            bool climbed = b.Interact(brawler, vine) && b.CellOf(brawler) == vine.link && w.occ[vine.cell] < 0;
            Dump(b, log);
            Note("Prop2 scenario: herb gathered by walking onto it " + gathered + "; notice read " + read + "; shrine blesses +2 to hit " + prayed + ", once per hero " + onceEach + ", another hero can still pray " + othersToo
                + "; rack held " + onRack + " weapons not in the stash " + named + ", taken into the stash " + took + ", then empty " + emptied
                + "; barricade blocks path and sight " + blocks + ", torn down after " + tries + " tries " + torn
                + "; vine rises " + rise + " layers, too steep to walk for the brawler " + tooSteep + ", climbed " + climbed);
            ExpectP2(gathered, "walking onto a herb should gather it into the bag");
            ExpectP2(read, "a notice should be readable and stay solid");
            ExpectP2(prayed && onceEach && othersToo, "a shrine should bless each hero once (+2 to hit)");
            ExpectP2(named && took && emptied, "a weapon rack should hold weapons that are not in the stash and hand them over once");
            ExpectP2(blocks && torn, "a barricade should block movement and sight until torn down");
            ExpectP2(rise >= 3 && climbed, "a vine should carry a low-jump hero up the cliff");

            // ── 火油桶 ──
            b = Scenario.Create(); w = b.world; b.Start();
            sword = b.units[0]; brawler = b.units[1];
            int px = -1, py = -1, pz = -1;
            for (int y = 0; y < w.D && px < 0; y++)
                for (int x = 0; x < w.W; x++)
                {
                    int z;
                    if (FlatPatch(b, x, y, 3, 5, out z)) { px = x; py = y; pz = z; break; }
                }
            if (px < 0) { problems.Add("prop2 scenario: no flat patch for the barrel test"); }
            else
            {
                Func<int, int, int> at = (dx, dy) => w.Idx(px + dx, py + dy, pz);
                Unit f1 = b.units[3], f2 = b.units[4];
                // 桶在 (1,1)，人在 (1,0) 往北踢：滾到 (1,3) 炸開，波及 (0..2, 2..4)
                var barrel = b.AddProp(PropKind.Barrel, at(1, 1), "火油桶");
                var second = b.AddProp(PropKind.Barrel, at(2, 4), "火油桶");   // 被第一桶引爆
                var fence = b.AddProp(PropKind.Barricade, at(0, 4), "拒馬", 13); // 被炸開
                Teleport(b, sword, at(1, 0));
                Teleport(b, f1, at(0, 3));
                Teleport(b, f2, at(1, 4));   // 第二桶旁邊，會被炸兩次
                f1.hp = f1.maxHp = 300; f2.hp = f2.maxHp = 300;
                int hpS = sword.hp;
                b.Forget(sword);
                sword.actionLeft = false;
                bool needsAction = !b.Interact(sword, barrel);
                sword.actionLeft = true;
                bool kicked = b.Interact(sword, barrel);
                bool boom = kicked && barrel.gone && !w.blocked[at(1, 1)] && !w.blocked[at(1, 3)] && f1.hp < 300 && sword.hp == hpS;
                bool chain = second.gone && fence.gone && !w.wall[at(0, 4)] && f2.hp < 300;
                bool loud = sword.knownCell >= 0;
                // 踢不出去的桶不會炸
                var stuck = b.AddProp(PropKind.Barrel, at(1, 1), "火油桶");
                var wallProp = b.AddProp(PropKind.Barricade, at(1, 2), "拒馬", 13);
                sword.actionLeft = true;
                bool dud = b.Interact(sword, stuck) && !stuck.gone && w.blocked[at(1, 1)] && sword.hp == hpS;
                // 霹靂彈也能引爆
                b.Give(brawler, Item.Thunder);
                Teleport(b, brawler, at(2, 0));
                brawler.actionLeft = true;
                bool bombed = b.UseItem(brawler, Item.Thunder, null, at(2, 2)) && stuck.gone && wallProp.gone;
                Dump(b, log);
                Note("Prop2 scenario barrel: needs an action " + needsAction + ", kicked 2 cells and exploded sparing the kicker " + boom + ", chain reaction and blown barricade " + chain
                    + ", the blast gives the kicker away " + loud + ", a blocked barrel is not lit " + dud + ", a thunder bomb sets one off " + bombed);
                ExpectP2(needsAction && boom, "a kicked oil barrel should roll 2 cells and explode away from the kicker");
                ExpectP2(chain, "an explosion should set off nearby barrels and destroy barricades");
                ExpectP2(loud && dud && bombed, "explosions are loud; a blocked barrel is not lit; bombs set barrels off");
            }
            File.WriteAllText(Path.Combine(outDir, "prop2-scenarios.txt"), log.ToString(), Encoding.UTF8);
        }

        // ───────── 第三批物件、攀爬 ─────────

        static void ExpectP3(bool cond, string what) { if (!cond) problems.Add("prop3 scenario: " + what); }

        static Prop Shop(Battle b, ShopKind kind)
        {
            foreach (var p in b.props) if (p.kind == PropKind.Building && p.shop == kind) return p;
            return null;
        }

        static void Props3Scenarios()
        {
            var log = new StringBuilder();
            var b = Scenario.Create();
            var w = b.world;
            b.explore = true;
            b.Start();
            Unit sword = b.units[0], brawler = b.units[1], knife = b.units[2];

            // ── 木箱、收納盒、盔甲架、鐵箱 ──
            Prop crate = FirstProp(b, PropKind.Crate), box = FirstProp(b, PropKind.Box), stand = FirstProp(b, PropKind.ArmorRack), iron = FirstProp(b, PropKind.IronChest);
            int silver0 = b.silver, crateSilver = crate.silver;
            Item crateItem = crate.items[0];
            int had = b.BagCount(sword, crateItem);
            Teleport(b, sword, Orth(b, crate.cell));
            sword.freeLeft = true;
            bool crateOk = w.blocked[crate.cell] && b.Interact(sword, crate) && crate.open && b.BagCount(sword, crateItem) == had + 1 && b.silver == silver0 + crateSilver && crate.items.Count == 0;
            sword.freeLeft = true;
            bool crateOnce = !b.Interact(sword, crate);

            Teleport(b, knife, Orth(b, box.cell));
            knife.freeLeft = true;
            Item boxItem = box.items[0];
            had = b.BagCount(knife, boxItem);
            bool boxOk = b.Interact(knife, box) && box.open && b.BagCount(knife, boxItem) == had + 1;

            int stash0 = b.stash.Count, onStand = stand.gears.Count;
            Teleport(b, sword, Orth(b, stand.cell));
            sword.freeLeft = true;
            bool standOk = onStand > 0 && b.Interact(sword, stand) && stand.open && b.stash.Count == stash0 + onStand;

            Teleport(b, knife, Orth(b, iron.cell));
            int tries = 0, ironSilver = iron.silver;
            silver0 = b.silver;
            Gear prize = iron.gears.Count > 0 ? iron.gears[0] : null;
            while (!iron.open && tries++ < 80) { knife.freeLeft = true; b.Interact(knife, iron); }
            bool ironOk = iron.open && tries >= 1 && prize != null && b.stash.Contains(prize) && b.silver == silver0 + ironSilver && ironSilver > 0;

            // ── 水桶、水井 ──
            Prop well = FirstProp(b, PropKind.Well), bucket = null;
            foreach (var p in b.props)
                if (p.kind == PropKind.Bucket && Math.Max(Math.Abs(w.X(p.cell) - w.X(well.cell)), Math.Abs(w.Y(p.cell) - w.Y(well.cell))) <= 1) bucket = p;
            bool washed = false, refilled = false, drank = false;
            if (bucket != null)
            {
                Teleport(b, knife, Orth(b, bucket.cell));
                knife.blind = 2; knife.freeLeft = true;
                washed = b.Interact(knife, bucket) && knife.blind == 0 && bucket.open;
                knife.freeLeft = true;
                washed &= !b.Interact(knife, bucket); // 空桶
                Teleport(b, sword, Orth(b, well.cell));
                sword.hp = sword.maxHp - 6; sword.actionLeft = true;
                int hp0 = sword.hp;
                drank = b.Interact(sword, well) && sword.hp > hp0;
                refilled = !bucket.open;
                sword.actionLeft = true;
                drank &= !b.Interact(sword, well); // 每人一次，旁邊也沒有空桶了
            }

            // ── 房舍（另開一場：前面進過寨子，可能已經打起來了） ──
            Dump(b, log);
            b = Scenario.Create(); w = b.world;
            b.explore = true;
            b.Start();
            sword = b.units[0];
            Prop smithy = Shop(b, ShopKind.Smithy), inn = Shop(b, ShopKind.Inn), tea = Shop(b, ShopKind.TeaStall), weaver = Shop(b, ShopKind.Weaver), home = Shop(b, ShopKind.Home);
            bool five = smithy != null && inn != null && tea != null && weaver != null && home != null;
            bool solid = false, honed = false, poor = false, fed = false, sewn = false, rumour = false, closed = false, far = false;
            if (five)
            {
                // 食樓只有門面：整塊實心、擋視線
                int sx = w.X(inn.cell), sy = w.Y(inn.cell), sz = w.Z(inn.cell);
                solid = !inn.keeper && w.blocked[inn.cell] && w.blocked[w.Idx(sx + 2, sy + 1, sz)] && w.wall[w.Idx(sx + 1, sy, sz + 2)]
                     && b.PropAt(w.Idx(sx + 2, sy + 1, sz)) == inn && !VoxelRay.Los(w, sx - 1, sy, sz, sx + 3, sy, sz);
                // 鐵匠鋪是蓋在地圖上的屋子：有牆、有門、有屋頂，走得進去，鐵匠站在裡面
                {
                    int kx = w.X(smithy.cell), ky = w.Y(smithy.cell), kz = w.Z(smithy.cell);
                    bool walls = w.Get(kx - 1, ky - 1, kz) == Block.Wall && w.Get(kx, ky - 1, kz + 2) == Block.Wall && !VoxelRay.Los(w, kx, ky - 2, kz, kx, ky, kz);
                    bool roof = w.CoverAbove(kx + 1, ky + 1, kz) >= 0 && w.Get(kx, ky + 2, kz) == Block.Air; // 門洞在鐵匠正南兩格
                    Teleport(b, sword, w.Idx(kx, ky + 3, kz));
                    sword.moveLeft = 12;
                    b.ComputeReach(sword);
                    bool walkIn = b.pf.CostOf(w.Idx(kx + 1, ky + 1, kz)) == 3 && b.Move(sword, w.Idx(kx + 1, ky + 1, kz)) && b.WhyNot(sword, smithy) == null;
                    bool onRoof = w.Standable(kx, ky, kz + MapGen.WallH + 2);
                    Note("House scenario: smithy has walls that block sight " + walls + ", a door and a roof " + roof + ", walked in through the door to the keeper " + walkIn + ", roof can be stood on " + onRoof);
                    ExpectP3(smithy.keeper && walls && roof && walkIn && onRoof, "the smithy should be a walk-in house with walls, a door, a roof and its keeper inside");
                }
                // 換場景：帶著隊伍進食樓，買東西，再帶回來
                {
                    b.silver = 60;
                    var innerB = Scenario.Create(Scenario.PlaceOf(inn.shop));
                    innerB.LoadParty(b.SaveParty());
                    innerB.explore = true;
                    innerB.Start();
                    Unit h0 = innerB.units[0];
                    Prop host = FirstProp(innerB, PropKind.Building), exit = FirstProp(innerB, PropKind.Door);
                    bool inside = innerB.Indoors && innerB.exploring && innerB.units.Count == 3 && host != null && host.keeper && exit != null && innerB.Quests().Count == 0
                        && innerB.silver == 60 && h0.Weapon == sword.Weapon && h0.bag.Count == sword.bag.Count && h0.hp == sword.hp && innerB.stash.Count == b.stash.Count;
                    // ── 食樓的二樓、樓梯、跳下 ──
                    {
                        var iw = innerB.world;
                        int uz = MapGen.UpperZ, gz = MapGen.FloorH, ex = iw.W - 2;
                        Unit light = innerB.units[2], heavy = innerB.units[1];
                        bool layout = iw.Standable(5, 2, uz) && iw.Standable(5, 2, gz) && iw.Standable(ex, 4, uz) && iw.Standable(ex, 7, gz + 1) && !iw.Standable(5, 5, uz);
                        // 人在樓下時頭頂的樓板算遮蔽物（會掀開）；樓上樓下互相看不到
                        bool under = iw.CoverAbove(5, 2, gz) >= 0 && iw.CoverAbove(5, 2, uz) < 0 && iw.CoverAbove(5, 6, gz) < 0 && !VoxelRay.Los(iw, 5, 2, gz, 5, 2, uz);
                        Teleport(innerB, light, iw.Idx(ex - 1, 7, gz));
                        light.moveLeft = 12;
                        innerB.ComputeReach(light);
                        int landing = iw.Idx(ex, 4, uz), upstairs = iw.Idx(ex - 1, 3, uz);
                        bool stairs = innerB.pf.CostOf(landing) > 0 && innerB.pf.CostOf(upstairs) > 0 && innerB.Move(light, upstairs) && innerB.CellOf(light) == upstairs;
                        // 穿重甲、輕功 1 的人不能攀爬，但樓梯一階一層，照樣走得上去
                        Teleport(innerB, heavy, iw.Idx(ex - 1, 7, gz));
                        heavy.moveLeft = 12;
                        innerB.ComputeReach(heavy);
                        bool heavyUp = heavy.Climb == 0 && innerB.pf.CostOf(landing) > 0;
                        // 從二樓邊緣跳下：落差 4 層。輕功 1 的人安全高度只有 3 層，會摔傷；輕功 2 的人直接走下去沒事
                        Teleport(innerB, heavy, iw.Idx(5, 3, uz));
                        heavy.hp = heavy.maxHp; heavy.moveLeft = 5;
                        int fallBy;
                        bool edge = innerB.PlungeCell(heavy, 0, 1, out fallBy) == iw.Idx(5, 4, gz) && fallBy == 4 && Battle.SafeFall(heavy) == 3;
                        innerB.ComputeReach(heavy);
                        bool noWalkDown = innerB.pf.CostOf(iw.Idx(5, 4, gz)) != 1; // 走不下去（太高），只能跳
                        bool hurt = innerB.Plunge(heavy, 0, 1) && innerB.CellOf(heavy) == iw.Idx(5, 4, gz) && heavy.hp < heavy.maxHp && heavy.hp > 0;
                        int lost = heavy.maxHp - heavy.hp;
                        Teleport(innerB, light, iw.Idx(6, 3, uz));
                        light.hp = light.maxHp; light.moveLeft = 5;
                        innerB.ComputeReach(light);
                        bool lightSafe = innerB.PlungeCell(light, 0, 1, out fallBy) < 0 && innerB.pf.CostOf(iw.Idx(6, 4, gz)) == 1 && innerB.Move(light, iw.Idx(6, 4, gz)) && light.hp == light.maxHp;
                        Prop casket = null;
                        foreach (var p in innerB.props) if (p.kind == PropKind.Box && iw.Z(p.cell) == uz) casket = p;
                        Note("Floor scenario: the inn has a ground floor, a loft and stairs " + layout + ", the loft hides when you stand under it and blocks sight between floors " + under
                            + ", walked up the stairs " + stairs + ", so can heavy armor " + heavyUp + "; the loft edge is a 4-layer drop " + edge + " too high to step down for jump 1 " + noWalkDown
                            + ", jumping hurt him (" + lost + ") " + hurt + ", jump 2 steps down unharmed " + lightSafe + ", a box waits upstairs " + (casket != null));
                        ExpectP3(layout && under && stairs && heavyUp && casket != null, "the inn should have a loft reached by stairs, hidden when you stand beneath it");
                        ExpectP3(edge && noWalkDown && hurt && lightSafe, "jumping down further than jump + 2 layers should hurt; within it should not");
                        // 愈高摔得愈重；十層以上直接摔死
                        float low = 0, high = 0;
                        const int Trials = 200;
                        for (int i = 0; i < Trials; i++)
                        {
                            heavy.hp = heavy.maxHp = 500;
                            Call(innerB, "FallDamage", heavy, 4);   // 超過安全高度 1 層：1d6
                            low += 500 - heavy.hp;
                            heavy.hp = 500;
                            Call(innerB, "FallDamage", heavy, 5);   // 超過 2 層：2d6
                            high += 500 - heavy.hp;
                        }
                        heavy.hp = 500;
                        Call(innerB, "FallDamage", heavy, 3);       // 安全高度以內
                        bool none = heavy.hp == 500;
                        Call(innerB, "FallDamage", heavy, Battle.LethalFall);
                        bool dead = !heavy.alive && heavy.hp == 0;
                        Note("Fall scenario: mean damage from 4 layers " + (low / Trials).ToString("0.0") + ", from 5 layers " + (high / Trials).ToString("0.0") + ", none within the safe height " + none
                            + ", " + Battle.LethalFall + " layers kills outright (500 hp) " + dead);
                        ExpectP3(low > 0 && high > low * 1.5f && none && dead, "falls should hurt more the higher they are, and kill outright from " + Battle.LethalFall + " layers");
                        // 把人救回來，後面的測試還要用這一隊
                        heavy.alive = true; heavy.maxHp = Db.Heroes[1].hp; heavy.hp = heavy.maxHp;
                        iw.occ[innerB.CellOf(heavy)] = (short)heavy.id;
                        Set(innerB, "over", 0);
                        heavy.hp = heavy.maxHp;
                    }
                    Teleport(innerB, h0, Orth(innerB, host.cell));
                    Good salve = innerB.Goods(host).Find(g => g.item == Item.Salve);
                    int had0 = innerB.BagCount(h0, Item.Salve);
                    bool bought = salve != null && innerB.Buy(h0, host, salve) && innerB.BagCount(h0, Item.Salve) == had0 + 1;
                    h0.hp -= 3;
                    var innerSave = JsonUtility.FromJson<SaveData>(JsonUtility.ToJson(innerB.Save()));
                    bool roundTrip = Scenario.Create("inn").Restore(innerSave) && !Scenario.Create("").Restore(innerSave) && !Scenario.Create("weaver").Restore(innerSave);
                    Teleport(innerB, h0, Orth(innerB, exit.cell));
                    bool canLeave = innerB.WhyNot(h0, exit) == null && innerB.Interact(h0, exit);
                    var back = Scenario.Create("");
                    bool restored = back.Restore(JsonUtility.FromJson<SaveData>(JsonUtility.ToJson(b.Save())));
                    back.LoadParty(innerB.SaveParty());
                    Unit b0 = back.units[0];
                    bool carried = restored && back.silver == 60 - salve.price && back.BagCount(b0, Item.Salve) == had0 + 1 && b0.hp == h0.hp
                        && b0.x == sword.x && b0.y == sword.y && back.exploring && back.props.Count == b.props.Count;
                    var weaverB = Scenario.Create("weaver");
                    bool second = weaverB.Indoors && FirstProp(weaverB, PropKind.Door) != null && FirstProp(weaverB, PropKind.Building).shop == ShopKind.Weaver;
                    Note("Scene scenario: party arrives in the inn with its gear, bags, stash and silver " + inside + ", bought a salve from the host " + bought + ", an indoor save only loads into its own scene " + roundTrip
                        + ", the door lets them out " + canLeave + ", back outside with the purchase, wounds and old positions " + carried + ", the weaver's is a second scene " + second);
                    ExpectP3(inside && bought && roundTrip && canLeave && carried && second, "entering a facade building should switch to an indoor scene and carry the party both ways");
                }
                far = b.WhyNot(sword, inn) != null; // 還在井邊，離得遠
                Teleport(b, sword, Orth(b, smithy.cell));
                b.silver = 100;
                var offers = b.Offers(sword, smithy);
                int dmg0 = sword.hone;
                honed = offers.Count == 1 && offers[0].why == null && b.Trade(sword, smithy, 0) != null && sword.hone == dmg0 + 1 && b.silver == 100 - offers[0].price
                     && b.Trade(sword, smithy, 0) == null;
                int cal = b.BagCount(sword, Item.Caltrops);
                Good spikesGood = b.Goods(smithy).Find(g => g.item == Item.Caltrops);
                honed &= spikesGood != null && b.Buy(sword, smithy, spikesGood) && b.BagCount(sword, Item.Caltrops) == cal + 1 && b.silver == 100 - offers[0].price - spikesGood.price;
                b.silver = 0;
                poor = b.WhyNotBuy(sword, smithy, spikesGood) != null && !b.Buy(sword, smithy, spikesGood);
                b.silver = 100;
                Teleport(b, sword, Orth(b, inn.cell));
                sword.hp = 5; sword.poison = 2;
                fed = b.Trade(sword, inn, 0) != null && sword.hp == sword.maxHp && sword.poison == 0;
                Teleport(b, sword, Orth(b, weaver.cell));
                int ac0 = sword.Ac, st = b.stash.Count;
                Good cloak = b.Goods(weaver).Find(g => g.gear == Gears.Cloak);
                sewn = b.Trade(sword, weaver, 0) != null && sword.Ac == ac0 + 1 && cloak != null && b.Buy(sword, weaver, cloak) && b.stash.Count == st + 1 && b.stash[st] == Gears.Cloak;
                Teleport(b, sword, Orth(b, home.cell));
                string said = b.Trade(sword, home, 1);
                rumour = said != null && said.Contains(Db.AiNames[(int)AiKind.Fierce]) && b.Trade(sword, home, 1) == null;
                Teleport(b, sword, Orth(b, tea.cell));
                sword.qi = 0;
                fed &= b.Trade(sword, tea, 0) != null && sword.qi == sword.maxQi;
                // ── 買賣與行李整理 ──
                Teleport(b, sword, Orth(b, smithy.cell));
                b.silver = 50;
                int n0 = b.stash.Count, salves = b.BagCount(sword, Item.Salve);
                bool soldGear = b.stash.Contains(Gears.LongSword) && b.SellGear(sword, smithy, Gears.LongSword) && b.stash.Count == n0 - 1 && b.silver == 50 + Battle.SellPrice(Gears.LongSword);
                int s1 = b.silver;
                bool soldItem = salves > 0 && b.SellItem(sword, smithy, Item.Salve) && b.BagCount(sword, Item.Salve) == salves - 1 && b.silver == s1 + Battle.SellPrice(Item.Salve);
                bool notHome = !b.SellGear(sword, home, Gears.Saber) && b.Goods(home).Count == 0 && b.Goods(smithy).Count > 5;
                bool prices = Battle.Price(Gears.DarkIron) > Battle.Price(Gears.LongSword) && Battle.SellPrice(Gears.LongSword) == Battle.Price(Gears.LongSword) / 2 && Battle.Price(Item.Thunder) > Battle.Price(Item.Lime);
                Good mace = b.Goods(smithy).Find(g => g.gear == Gears.Mace);
                b.silver = 500;
                b.Buy(sword, smithy, mace);
                b.Give(b.units[2], Item.Grapnel);
                var allE = b.BagEntries(BagFilter.All, BagSort.Acquired);
                int stacks = 0;
                foreach (var h in b.units) if (h.team == 0) stacks += h.bag.Count;
                bool listAll = allE.Count == b.stash.Count + stacks;
                int lastGear = -1;
                for (int i = 0; i < allE.Count; i++) if (allE[i].gear != null) lastGear = i;
                bool acquired = lastGear >= 0 && allE[lastGear].gear == Gears.Mace && allE[allE.Count - 1].item != null; // 剛買的排在裝備的最後，道具接在裝備後面
                bool filters = true, byName = true, byType = true;
                foreach (var e in b.BagEntries(BagFilter.Weapon, BagSort.Acquired)) if (e.gear == null || !e.gear.IsWeapon) filters = false;
                foreach (var e in b.BagEntries(BagFilter.Armor, BagSort.Acquired)) if (e.gear == null || e.gear.IsWeapon) filters = false;
                foreach (var e in b.BagEntries(BagFilter.Item, BagSort.Acquired)) if (e.item == null) filters = false;
                int parts = b.BagEntries(BagFilter.Weapon, BagSort.Name).Count + b.BagEntries(BagFilter.Armor, BagSort.Name).Count + b.BagEntries(BagFilter.Trinket, BagSort.Name).Count + b.BagEntries(BagFilter.Item, BagSort.Name).Count;
                filters &= parts == allE.Count && b.BagEntries(BagFilter.Item, BagSort.Name, sword).Count == sword.bag.Count;
                var nameE = b.BagEntries(BagFilter.All, BagSort.Name);
                for (int i = 1; i < nameE.Count; i++) if (string.CompareOrdinal(nameE[i - 1].Name, nameE[i].Name) > 0) byName = false;
                var typeE = b.BagEntries(BagFilter.All, BagSort.Type);
                for (int i = 1; i < typeE.Count; i++) if (typeE[i - 1].TypeKey > typeE[i].TypeKey) byType = false;
                Note("Trade scenario: sold a spare sword for half price " + soldGear + ", sold a salve " + soldItem + ", a home neither buys nor sells " + notHome + ", prices sane " + prices
                    + "; bag list holds every spare and every stack " + listAll + " (" + allE.Count + "), newest gear last among gear " + acquired + ", filters partition the list " + filters + ", sorted by name " + byName + ", by type " + byType);
                ExpectP3(soldGear && soldItem && notHome && prices, "shops should buy spare gear and items at half price; homes do not trade");
                ExpectP3(listAll && acquired && filters && byName && byType, "the bag list should filter by category and sort by acquisition, name or type");

                if (b.exploring) Call(b, "BeginCombat");
                closed = b.WhyNot(sword, tea) != null && b.Trade(sword, tea, 0) == null && !b.Buy(sword, smithy, mace) && !b.SellGear(sword, smithy, Gears.Saber);
            }
            Dump(b, log);
            Note("Prop3 scenario: crate opened " + crateOk + ", only once " + crateOnce + "; box " + boxOk + "; armor rack gave " + onStand + " pieces " + standOk + "; iron chest opened after " + tries + " tries " + ironOk
                + "; bucket washes off lime and empties " + washed + ", well heals once " + drank + " and refills the bucket " + refilled
                + "; five buildings " + five + ", solid and block sight " + solid + ", too far to trade " + far + ", smithy hones and sells " + honed + ", no silver no sale " + poor
                + ", inn and tea stall restore " + fed + ", weaver mends and sells " + sewn + ", villager tells of the bandits " + rumour + ", shops close in combat " + closed);
            ExpectP3(crateOk && crateOnce && boxOk, "crates and boxes should hand over their contents once");
            ExpectP3(standOk, "an armor rack should put its armor into the stash");
            ExpectP3(ironOk, "an iron chest should open after a check and give gear and silver");
            ExpectP3(bucket != null && washed && drank && refilled, "a bucket should wash off lime once; a well should heal once per hero and refill the bucket");
            ExpectP3(five && solid && far, "five solid buildings that block sight and need you beside them");
            ExpectP3(honed && poor && fed && sewn && rumour && closed, "shops should sell and serve for silver, refuse the broke, and close in combat");

            // ── 攀爬：找一處正向相鄰、高出 3～6 層的壁面 ──
            b = Scenario.Create(); w = b.world; b.Start();
            {
                // 量一下山谷裡往旁邊一格跳下去的落差：最大多少、有幾處摔得死人
                int maxDrop = 0, deadly = 0, mx = 0, my = 0;
                int[] qx = { 1, -1, 0, 0 }, qy = { 0, 0, 1, -1 };
                for (int y = 0; y < w.D; y++)
                    for (int x = 0; x < w.W; x++)
                        for (int z = 1; z < w.H - 1; z++)
                        {
                            if (!w.Standable(x, y, z)) continue;
                            for (int k = 0; k < 4; k++)
                            {
                                int nx = x + qx[k], ny = y + qy[k];
                                if (nx < 0 || ny < 0 || nx >= w.W || ny >= w.D) continue;
                                if (w.Get(nx, ny, z) != Block.Air || w.Get(nx, ny, z + 1) != Block.Air) continue;
                                int fz = z;
                                while (fz > 0 && w.Get(nx, ny, fz - 1) == Block.Air) fz--;
                                if (!w.Standable(nx, ny, fz)) continue;
                                if (z - fz > maxDrop) { maxDrop = z - fz; mx = x; my = y; }
                                if (z - fz >= Battle.LethalFall) deadly++;
                            }
                        }
                // 斷魂崖：崖頂站得上去，北面是摔得死人的絕壁；從崖頂往北跳必死，往南跳到平台只是摔傷
                int tx = (int)MapGen.MesaX, ty = (int)MapGen.MesaY, tz = w.TopStand(tx, ty);
                Unit jumper = b.units[2];
                int crest = -1, crestDrop = 0;
                for (int yy = ty - 3; yy <= ty && crest < 0; yy++)
                {
                    int zz = w.TopStand(tx, yy);
                    if (zz < tz - 1) continue; // 還沒到崖頂
                    Teleport(b, jumper, w.Idx(tx, yy, zz));
                    jumper.moveLeft = 6;
                    int dd;
                    if (b.PlungeCell(jumper, 0, -1, out dd) >= 0) { crest = w.Idx(tx, yy, zz); crestDrop = dd; }
                }
                bool cliff = crest >= 0 && crestDrop >= Battle.LethalFall;
                bool died = false;
                if (cliff)
                {
                    jumper.hp = jumper.maxHp;
                    died = b.Plunge(jumper, 0, -1) && !jumper.alive;
                }
                Prop stone = null;
                foreach (var p in b.props) if (p.kind == PropKind.Box && w.X(p.cell) >= 24) stone = p;
                Note("Mesa scenario: map " + w.W + "x" + w.D + ", the crest stands at layer " + tz + ", its north edge drops " + crestDrop + " layers " + cliff + ", jumping off it kills " + died
                    + ", a stone casket waits on top " + (stone != null && w.Z(stone.cell) == tz));
                ExpectP3(w.W == 36 && cliff && died && stone != null, "the eastern mesa should have a sheer north face that kills whoever jumps, and a casket on top");
                b = Scenario.Create(); w = b.world; b.Start();
                Note("Fall survey: the deepest one-step drop in the valley is " + maxDrop + " layers (from " + mx + "," + my + "); " + deadly + " edge(s) are at least " + Battle.LethalFall + " layers and would kill");
            }
            brawler = b.units[1]; knife = b.units[2];
            int[] ox = { 1, -1, 0, 0 }, oy = { 0, 0, 1, -1 };
            int foot = -1, top = -1, rise = 0;
            for (int y = 0; y < w.D && foot < 0; y++)
                for (int x = 0; x < w.W && foot < 0; x++)
                {
                    int z = w.TopStand(x, y);
                    if (z < 0) continue;
                    int c0 = w.Idx(x, y, z);
                    if (w.occ[c0] >= 0 || w.blocked[c0] || b.PropAt(c0) != null) continue;
                    for (int k = 0; k < 4 && foot < 0; k++)
                    {
                        int nx = x + ox[k], ny = y + oy[k], zn = w.TopStand(nx, ny);
                        if (zn - z < 3 || zn - z > 5) continue;
                        int c1 = w.Idx(nx, ny, zn);
                        if (w.occ[c1] >= 0 || w.blocked[c1] || b.PropAt(c1) != null) continue;
                        Teleport(b, knife, c0);
                        knife.moveLeft = 12;
                        b.ComputeReach(knife);
                        if (b.pf.CostOf(c1) == Pathfinder.ClimbCost(zn - z, knife.Jump, true)) { foot = c0; top = c1; rise = zn - z; }
                    }
                }
            bool climbed = false, heavyCant = false, down = false;
            if (foot < 0) problems.Add("prop3 scenario: no wall to test climbing on");
            else
            {
                int home0 = b.CellOf(brawler);
                Teleport(b, knife, home0 == foot ? top : b.CellOf(knife)); // 讓出位置（knife 目前就在 foot）
                Teleport(b, knife, foot);
                knife.moveLeft = 12;
                b.ComputeReach(knife);
                int cost = b.pf.CostOf(top);
                climbed = cost == 2 + rise - knife.Jump && b.Move(knife, top) && b.CellOf(knife) == top && knife.moveLeft == 12 - cost;
                knife.moveLeft = 12;
                b.ComputeReach(knife);
                down = b.pf.CostOf(foot) > 0 && b.Move(knife, foot) && b.CellOf(knife) == foot;
                // 穿鐵甲的人爬不上去（就算繞路也不會是這個價錢）
                Teleport(b, knife, top);
                Teleport(b, brawler, foot);
                brawler.moveLeft = 1 + rise;
                b.ComputeReach(brawler);
                heavyCant = brawler.Climb == 0 && knife.Climb > 0 && b.pf.CostOf(top) < 0;
            }
            Dump(b, log);
            Note("Prop3 scenario climbing: a wall " + rise + " layers high, climbed for 2 + the excess over jump " + climbed + ", climbed back down " + down + ", heavy armor cannot climb " + heavyCant);
            ExpectP3(climbed && down, "a light-armored hero should climb up and down a wall higher than his jump");
            ExpectP3(heavyCant, "heavy armor should not climb");
            File.WriteAllText(Path.Combine(outDir, "prop3-scenarios.txt"), log.ToString(), Encoding.UTF8);
        }

        // ───────── 人物成長：出身、屬性、歷練、等級、專長 ─────────

        static void ExpectGr(bool cond, string what) { if (!cond) problems.Add("growth scenario: " + what); }

        static void GrowthScenarios()
        {
            var b = Scenario.Create();
            Unit sword = b.units[0], brawler = b.units[1], knife = b.units[2];

            // ── 出身與自訂屬性：出戰前才能改 ──
            Talent born = sword.talents;
            int bag0 = sword.BagSize, salve0 = b.BagCount(brawler, Item.Salve), silver0 = b.silver;
            bool origin = b.SetOrigin(brawler, Origin.Escort) && brawler.talents == Origin.Escort.talents && brawler.BagSize == 7
                && b.SetOrigin(sword, Origin.Noble) && sword.talents == Origin.Noble.talents && b.SetOrigin(sword, null) && sword.talents == born && sword.BagSize == bag0;
            b.SetOrigin(sword, Origin.Noble);
            int hp0 = knife.maxHp, con0 = knife.Mod(Stat.Con);
            bool reset = b.ResetStats(knife) && knife.statPoints == Growth.BuyPoints && knife.stats[0] == 8 && knife.stats[5] == 8 && knife.maxHp == hp0 + (-1 - con0);
            for (int i = 0; i < 7; i++) b.RaiseStat(knife, Stat.Dex);            // 8 → 15：5 點 + 2×2 點
            bool buy = knife.stats[(int)Stat.Dex] == 15 && knife.statPoints == Growth.BuyPoints - 9 && !b.RaiseStat(knife, Stat.Dex) && b.StatCost(knife, Stat.Dex) == 0;
            int hp1 = knife.maxHp;
            b.RaiseStat(knife, Stat.Con); b.RaiseStat(knife, Stat.Con);             // 8 → 10：調整值 −1 → 0
            buy &= knife.maxHp == hp1 + 1;
            b.Start();
            bool given = b.BagCount(brawler, Item.Salve) == salve0 + 1 && b.silver == silver0 + 30;
            bool locked = !b.SetOrigin(sword, Origin.Beggar) && !b.ResetStats(sword) && sword.origin == Origin.Noble;
            b.Drain();

            // ── 歷練與升級 ──
            int foeXp = b.units[3].xpValue;
            Call(b, "Damage", b.units[3], 999, false);
            bool kill = foeXp == 25 && b.xp == 25 && b.level == 1;
            int swordHp = sword.maxHp, swordQi = sword.maxQi, atk1 = b.AtkBonus(sword, sword.skills[0]);
            b.GainXp(75, "測試");
            var sect = Sect.Of(sword);
            bool up = b.level == 2 && sword.level == 2 && sword.maxHp == swordHp + sect.hp + sword.Mod(Stat.Con) && sword.maxQi == swordQi + sect.qi && sword.picks == 0 && sect == Sect.Sword;
            b.GainXp(Growth.XpFor[4] - b.xp, "測試");                               // 直接到第 5 級
            bool five = b.level == 5 && sword.picks == 1 && brawler.picks == 1 && sword.Prof == 3 && b.AtkBonus(sword, sword.skills[0]) == atk1 + 1;

            // ── 專長與加點 ──
            int mh = sword.maxHp, mv = sword.move, jp = sword.jump, pas = sword.Passive, crit = sword.skills[0].critMin;
            bool tough = b.TakeFeat(sword, Feat.Tough) && sword.maxHp == mh + 2 * 5 && sword.picks == 0 && !b.TakeFeat(sword, Feat.Fleet);
            bool points = b.TakeStatPoints(brawler) && brawler.statPoints == 2 && brawler.picks == 0;
            int str0 = brawler.stats[0];
            points &= b.RaiseStat(brawler, Stat.Str) && b.RaiseStat(brawler, Stat.Str) && brawler.stats[0] == str0 + 2 && !b.RaiseStat(brawler, Stat.Str);
            sword.feats |= Feat.Fleet | Feat.Nimble | Feat.Alert | Feat.Keen | Feat.QuickHands | Feat.Herbalist | Feat.IronBones;
            sword.RefreshGear();
            bool feats = sword.move == mv + 1 && sword.jump == jp + 1 && sword.Passive == pas + 2 && sword.skills[0].critMin == crit - 1 && b.ItemIsBonus(sword, Item.Salve)
                && !b.Surprises(b.units[4], sword);
            sword.hp = 1;
            sword.actionLeft = sword.bonusLeft = true;
            int healed = 0, plain = 0;
            for (int i = 0; i < 40; i++)
            {
                sword.hp = 1; sword.bonusLeft = true; b.Give(sword, Item.Salve); b.UseItem(sword, Item.Salve, sword); healed += sword.hp - 1;
                knife.hp = 1; knife.actionLeft = knife.bonusLeft = true; b.Give(knife, Item.Salve); b.UseItem(knife, Item.Salve, knife); plain += knife.hp - 1;
            }
            feats &= healed > plain + 40;                                           // 藥理：每次多 2 點
            sword.hp = sword.maxHp = 500;
            float tumble = 0, crash = 0;
            brawler.feats = Feat.None; brawler.hp = brawler.maxHp = 500;
            for (int i = 0; i < 200; i++)
            {
                sword.hp = 500; Call(b, "FallDamage", sword, Battle.SafeFall(sword) + 2); tumble += 500 - sword.hp;
                brawler.hp = 500; Call(b, "FallDamage", brawler, Battle.SafeFall(brawler) + 2); crash += 500 - brawler.hp;
            }
            sword.hp = 500;
            Call(b, "FallDamage", sword, Battle.LethalFall);
            bool iron = tumble < crash * 0.75f && sword.alive && sword.hp < 500;    // 鐵骨：摔傷減半，六層還摔不死
            b.Drain();

            // ── 存讀檔、換場景都帶著走 ──
            var d = JsonUtility.FromJson<SaveData>(JsonUtility.ToJson(b.Save()));
            var c = Scenario.Create();
            bool ok = c.Restore(d);
            Unit s2 = c.units[0], k2 = c.units[2];
            bool kept = ok && c.level == b.level && c.xp == b.xp && s2.level == sword.level && s2.feats == sword.feats && s2.maxHp == sword.maxHp && s2.origin == Origin.Noble
                && k2.stats[(int)Stat.Dex] == 15 && k2.statPoints == knife.statPoints && s2.move == sword.move && c.units[1].talents == Origin.Escort.talents;
            var inn = Scenario.Create("inn");
            inn.LoadParty(b.SaveParty());
            bool carried = inn.level == b.level && inn.xp == b.xp && inn.units[0].feats == sword.feats && inn.units[0].maxHp == sword.maxHp && inn.units[2].stats[(int)Stat.Dex] == 15
                && inn.units[1].origin == Origin.Escort && inn.units[0].skills[0].critMin == sword.skills[0].critMin;

            // ── 任務的歷練只發一次 ──
            var q = Scenario.Create();
            q.explore = true;
            q.Start();
            Prop chest = FirstProp(q, PropKind.Chest);
            Teleport(q, q.units[2], Orth(q, chest.cell));
            for (int i = 0; i < 60 && !chest.open; i++) { q.units[2].freeLeft = true; q.Interact(q.units[2], chest); }
            int x0 = q.xp;
            q.PayQuests();
            int x1 = q.xp;
            q.PayQuests();
            bool quest = chest.open && x1 >= x0 + Growth.QuestXp && q.xp == x1;

            Note("Growth scenario: origin sets talents and perks " + origin + ", point-buy reset " + reset + " and spending " + buy + ", origin gifts handed out at the start " + given + ", locked after the start " + locked
                + "; a kill gives 25 xp " + kill + ", level 2 adds hp and qi by sect " + up + ", level 5 raises proficiency and grants a pick " + five
                + "; feat Tough " + tough + ", stat points instead " + points + ", other feats take effect " + feats + " (healing " + healed + " vs " + plain + "), iron bones " + iron
                + " (" + (tumble / 200).ToString("0.0") + " vs " + (crash / 200).ToString("0.0") + "); survives save and load " + kept + ", carried into another scene " + carried + ", quest xp paid once " + quest);
            ExpectGr(origin && reset && buy && given && locked, "origins and point-buy should work before the start and lock afterwards");
            ExpectGr(kill && up && five, "defeating foes should give xp; levels should add hp, qi, proficiency and picks");
            ExpectGr(tough && points && feats && iron, "feats and stat points should take effect");
            ExpectGr(kept && carried && quest, "growth should survive saving, scene changes, and quests should pay xp once");
        }

        // ───────── 戰鬥第二批：倒地救治、傷勢、戰後續玩、燒傷、反應、難度 ─────────

        static void ExpectC(bool cond, string what) { if (!cond) problems.Add("combat scenario: " + what); }

        static void CombatScenarios()
        {
            // ── 倒地、撐住、救治 ──
            var b = Scenario.Create();
            b.mercy = true;
            b.nerves = false;
            b.Start();
            Unit sword = b.units[0], brawler = b.units[1], knife = b.units[2];
            int px = -1, py = -1, pz = -1;
            for (int y = 0; y < b.world.D && px < 0; y++)
                for (int x = 0; x < b.world.W; x++)
                {
                    int z;
                    if (FlatPatch(b, x, y, 3, 5, out z)) { px = x; py = y; pz = z; break; }
                }
            if (px < 0) { problems.Add("combat scenario: no flat patch to test on"); return; }
            var w = b.world;
            Teleport(b, sword, w.Idx(px + 1, py + 1, pz));
            Teleport(b, brawler, w.Idx(px + 1, py + 2, pz));
            Teleport(b, knife, w.Idx(px, py + 4, pz));
            int max0 = sword.maxHp, body = b.CellOf(sword);
            Call(b, "Damage", sword, 999, false);
            bool down = !sword.alive && sword.down && b.over == 0 && w.occ[body] < 0 && sword.wounds == 1 && sword.maxHp == max0 - Math.Max(1, max0 / 10);
            // 撐住檢定：擲很多次，成功與失敗都會出現；滿三次失敗才會死
            int oks = 0, fails = 0, ups = 0;
            for (int i = 0; i < 400; i++)
            {
                sword.alive = false; sword.down = true; sword.downOk = sword.downFails = 0;
                Call(b, "DeathSave", sword);
                if (sword.alive) { ups++; w.occ[b.CellOf(sword)] = -1; }
                else if (sword.downOk == 1) oks++;
                else if (sword.downFails == 1) fails++;
            }
            sword.alive = false; sword.down = true; sword.downOk = 0; sword.downFails = 2;
            int guard = 0;
            while (sword.down && sword.downFails < 3 && guard++ < 200) { sword.downOk = 0; Call(b, "DeathSave", sword); if (sword.alive) { sword.alive = false; sword.down = true; w.occ[b.CellOf(sword)] = -1; } }
            bool saves = oks > 100 && fails > 100 && ups > 0 && !sword.down && !sword.alive && sword.downFails == 3;
            // 救治：隔壁的人用一個動作；有金創藥必定救起，沒有就擲定力
            sword.down = true; sword.downOk = sword.downFails = 0;
            bool beside = b.FallenBeside(brawler) == sword && b.FallenBeside(knife) == null && b.WhyNotRescue(knife, sword) != null;
            brawler.actionLeft = false;
            bool needAction = b.WhyNotRescue(brawler, sword) != null && !b.Rescue(brawler, sword);
            brawler.actionLeft = true;
            int salves = b.BagCount(brawler, Item.Salve);
            bool rescued = salves > 0 && b.Rescue(brawler, sword) && sword.alive && !sword.down && sword.hp >= 2 && b.BagCount(brawler, Item.Salve) == salves - 1
                && w.occ[b.CellOf(sword)] == sword.id && !brawler.actionLeft;
            // 沒有藥：反覆試，有時成有時不成
            brawler.bag.Clear();
            int woke = 0, tried = 0;
            for (int i = 0; i < 80; i++)
            {
                w.occ[b.CellOf(sword)] = -1; sword.alive = false; sword.down = true;
                brawler.actionLeft = true;
                if (b.Rescue(brawler, sword)) { tried++; if (sword.alive && sword.hp == 1) woke++; }
            }
            bool byHand = tried == 80 && woke > 20 && woke < 80;
            // 三人全倒才是敗
            foreach (var h in new[] { sword, brawler, knife }) { if (!h.alive) { h.alive = true; h.down = false; w.occ[b.CellOf(h)] = (short)h.id; } h.hp = h.maxHp; }
            Call(b, "Damage", sword, 999, false);
            Call(b, "Damage", brawler, 999, false);
            bool notYet = b.over == 0;
            Call(b, "Damage", knife, 999, false);
            bool wiped = b.over == -1 && knife.down;
            // 換圖時生死以隊伍帶來的為準：這張地圖記得他倒著，但他在別處被救起了
            var away = Scenario.Create();
            away.mercy = true;
            away.explore = true;
            away.Start();
            Call(away, "Damage", away.units[1], 999, false);
            var snapshot = JsonUtility.FromJson<SaveData>(JsonUtility.ToJson(away.Save()));
            var comeback = away.SaveParty();
            comeback.heroes[1].alive = true; comeback.heroes[1].down = false; comeback.heroes[1].hp = 5;
            var home = Scenario.Create();
            bool revivedElsewhere = home.Restore(snapshot) && !home.units[1].alive && home.units[1].down;
            home.LoadParty(comeback);
            revivedElsewhere &= home.units[1].alive && !home.units[1].down && home.units[1].hp == 5 && home.world.occ[home.CellOf(home.units[1])] == home.units[1].id;
            // 反過來：在別處倒下的，這裡也倒下，輪到的人換成還站著的
            var gone = away.SaveParty();
            var home2 = Scenario.Create();
            home2.explore = true;
            home2.Start();
            home2.active = home2.units[1];
            home2.LoadParty(gone);
            revivedElsewhere &= !home2.units[1].alive && home2.units[1].down && home2.active != home2.units[1] && home2.active.alive && home2.world.occ[home2.CellOf(home2.units[1])] != home2.units[1].id;
            ExpectC(revivedElsewhere, "a hero's life should follow the party across maps (revived elsewhere stands here; fallen elsewhere lies here)");

            // 摔死的不走倒地
            var f = Scenario.Create();
            f.mercy = true;
            f.Start();
            Call(f, "FallDamage", f.units[0], Battle.LethalFall + 2);
            bool noMercyForFalls = !f.units[0].alive && !f.units[0].down;
            // 傷勢：食樓的郎中治得好
            var inn = Scenario.Create("inn");
            inn.explore = true;
            inn.Start();
            Unit patient = inn.units[0];
            Prop host = FirstProp(inn, PropKind.Building);
            int full = patient.maxHp;
            Call(inn, "AddWound", patient, "測試");
            Call(inn, "AddWound", patient, "測試");
            Teleport(inn, patient, Orth(inn, host.cell));
            inn.silver = 100;
            bool treated = patient.wounds == 2 && patient.maxHp < full && inn.Offers(patient, host).Count == 2 && inn.Trade(patient, host, 1) != null
                && patient.wounds == 0 && patient.maxHp == full && inn.silver == 80 && inn.Trade(patient, host, 1) == null;

            // ── 戰後續玩 ──
            var p = Scenario.Create();
            p.playOn = true; p.mercy = true; p.nerves = false;
            p.Start();
            Call(p, "Damage", p.units[1], 999, false);        // 先倒一個自己人
            bool oneDown = p.units[1].down;
            foreach (var u in p.units) if (u.team == 1 && u.alive) Call(p, "Damage", u, 9999, false);
            bool over1 = false;
            foreach (var e in p.Drain()) if (e.type == EvType.GameOver && e.flag && e.n == 1) over1 = true;
            bool plays = oneDown && p.over == 0 && p.cleared && p.exploring && over1 && p.units[1].alive && !p.units[1].down && p.units[1].hp == 1;
            var d = JsonUtility.FromJson<SaveData>(JsonUtility.ToJson(p.Save()));
            var p2 = Scenario.Create();
            bool keptClear = p2.Restore(d) && p2.cleared && p2.units[1].wounds == 1;
            // 預設（測試用的舊規則）：打完就是勝利
            var o = Scenario.Create();
            o.nerves = false;
            o.Start();
            foreach (var u in o.units) if (u.team == 1 && u.alive) Call(o, "Damage", u, 9999, false);
            bool oldRule = o.over == 1 && !o.cleared;

            // ── 燒傷：沒躲開火油桶的人之後兩回合各受 1d4；用水沖掉 ──
            var s = Scenario.Create();
            s.Start();
            Unit burned = s.units[0];
            burned.burn = 2; burned.hp = burned.maxHp;
            Call(s, "TickWounds", burned);
            bool burns = burned.burn == 1 && burned.hp < burned.maxHp && s.StatusText(burned).Contains("燒傷") && StatusInfo.Note("燒傷").Length > 0;

            // ── 反應：招架與接暗器 ──
            var r = Scenario.Create();
            r.nerves = false;
            r.Start();
            Unit hero = r.units[0], foe = r.units[3];
            hero.hp = hero.maxHp = 100000; foe.hp = foe.maxHp = 100000;
            Teleport(r, foe, Orth(r, r.CellOf(hero)));
            r.Forget(hero); r.Observe();
            hero.knownCell = r.CellOf(hero); foe.knownCell = r.CellOf(foe);
            int hitsOff = 0, hitsOn = 0, parries = 0;
            for (int i = 0; i < 300; i++) { hero.reactionLeft = true; int h0 = hero.hp; Call(r, "Attack", foe, foe.skills[0], hero); if (hero.hp < h0) hitsOff++; }
            r.reactions = true;
            for (int i = 0; i < 300; i++)
            {
                hero.reactionLeft = true; int h0 = hero.hp;
                Call(r, "Attack", foe, foe.skills[0], hero);
                if (hero.hp < h0) hitsOn++;
                if (!hero.reactionLeft) parries++;
            }
            hero.reactionLeft = false;
            int h1 = hero.hp, got = 0;
            for (int i = 0; i < 100; i++) { int h0 = hero.hp; Call(r, "Attack", foe, foe.skills[0], hero); if (hero.hp < h0) got++; }
            bool parry = parries > 5 && hitsOn < hitsOff && got > 20; // 有招架時挨得少；反應用掉就擋不了
            r.Drain();

            // ── 難度：敵人的氣血與命中 ──
            int normalHp = Scenario.Create().units[3].maxHp;
            Battle.Difficulty = 2;
            var hard = Scenario.Create();
            int hardHp = hard.units[3].maxHp, hardAtk = hard.AtkBonus(hard.units[3], hard.units[3].skills[0]), heroHp = hard.units[0].maxHp;
            Battle.Difficulty = 0;
            var easy = Scenario.Create();
            int easyHp = easy.units[3].maxHp, easyAtk = easy.AtkBonus(easy.units[3], easy.units[3].skills[0]);
            Battle.Difficulty = 1;
            bool levels = hardHp > normalHp && easyHp < normalHp && hardAtk == easyAtk + 2 && heroHp == Scenario.Create().units[0].maxHp;

            Note("Combat scenario: a hero at 0 hp goes down with a wound " + down + ", death saves succeed " + oks + " / fail " + fails + " / stand up " + ups + " of 400 and three failures kill " + saves
                + "; rescue needs to be adjacent " + beside + " and an action " + needAction + ", a salve always works " + rescued + ", by hand it worked " + woke + " of " + tried + " " + byHand
                + "; the game is lost only when all three are down " + (notYet && wiped) + ", a deadly fall kills outright " + noMercyForFalls + ", the inn's physician heals wounds " + treated
                + "; play-on after clearing the camp (fallen raised, cleared flag, saved) " + (plays && keptClear) + ", old rule still ends in victory " + oldRule
                + "; burning " + burns + "; parry (" + hitsOff + " hits without, " + hitsOn + " with, " + parries + " parried) " + parry
                + "; difficulty changes foe hp " + easyHp + "/" + normalHp + "/" + hardHp + " and hit " + levels);
            ExpectC(down && saves, "a hero at 0 hp should go down, roll death saves, and die only after three failures");
            ExpectC(beside && needAction && rescued && byHand, "an adjacent ally should rescue the fallen with an action (salve certain, bare hands by check)");
            ExpectC(notYet && wiped && noMercyForFalls && treated, "defeat needs all three down; deadly falls kill; the inn heals wounds");
            ExpectC(plays && keptClear && oldRule, "with play-on the cleared camp returns to free roam; without it the old victory stands");
            ExpectC(burns && parry && levels, "burning, parrying and difficulty should take effect");
        }

        // ───────── 多張地圖：地圖集、出入口、後寨 ─────────

        static void ExpectMp(bool cond, string what) { if (!cond) problems.Add("map scenario: " + what); }

        static void MapScenarios()
        {
            // ── 地圖定義 ──
            bool defs = Maps.Find("") == Maps.Valley && Maps.Find(null) == Maps.Valley && Maps.Find("camp") == Maps.Camp && Maps.Find("nowhere") == Maps.Valley
                && Maps.Known("inn") && !Maps.Known("nowhere") && Maps.Inn.indoor && !Maps.Camp.indoor && !Maps.Inn.listed
                && Maps.Inn.entries.ContainsKey("door") && Maps.Weaver.entries.ContainsKey("door");

            // ── 後寨：柵牆、寨門、石台、聚義廳 ──
            var camp = Scenario.Create("camp");
            var cw = camp.world;
            int g = MapGen.VillageH, foes = 0, bosses = 0;
            foreach (var u in camp.units) if (u.team == 1) { foes++; if (u.boss) bosses++; }
            Prop way = FirstProp(camp, PropKind.Door);
            bool built = camp.place == "camp" && camp.Away && !camp.Indoors && cw.W == 30 && foes == 7 && bosses == 1 && way != null && way.to == "" && way.entry == "east-road"
                && cw.Get(5, 8, g) == Block.Wall && cw.Get(24, 20, g + 2) == Block.Wall && cw.Get(5, 15, g) == Block.Air      // 柵牆與寨門
                && cw.Standable(22, 7, g + 3) && cw.Get(21, 6, g + 1) == Block.Stair                                           // 石台與石階
                && cw.CoverAbove(19, 14, g) >= 0 && cw.Get(19, 16, g) == Block.Air;                                            // 聚義廳的屋頂與門
            // 從寨門走得進院子；穿重甲的人也走得上石台（石階一階一層）
            camp.nerves = false;
            Unit heavy = camp.units[1];
            Teleport(camp, heavy, cw.Idx(6, 15, g));
            heavy.moveLeft = 40;
            camp.ComputeReach(heavy);
            bool paths = camp.pf.CostOf(cw.Idx(12, 15, g)) > 0 && camp.pf.CostOf(cw.Idx(22, 6, g + 3)) > 0 && heavy.Climb == 0;

            // ── 入口：把隊伍擺到指定的地方 ──
            var v = Scenario.Create();
            v.explore = true;
            v.Start();
            bool moved = v.PlaceParty("east-road") && !v.PlaceParty("no-such-entry") && !v.PlaceParty(null);
            int[] at = Maps.Valley.entries["east-road"];
            foreach (var u in v.units)
                if (u.team == 0) moved &= Cheb(u, at[0], at[1]) <= 6 && v.world.occ[v.CellOf(u)] == u.id && v.world.Standable(u.x, u.y, u.z);

            // ── 旅程：青石谷 → 後寨 → 青石谷，各自的現況都留著 ──
            var a = Scenario.Create();
            a.explore = true;
            a.Start();
            Prop chest = FirstProp(a, PropKind.Chest);
            Teleport(a, a.units[2], Orth(a, chest.cell));
            for (int i = 0; i < 60 && !chest.open; i++) { a.units[2].freeLeft = true; a.Interact(a.units[2], chest); }
            a.silver = 77;
            Prop road = null;
            foreach (var p in a.props) if (p.kind == PropKind.Door) road = p;
            bool exit = road != null && road.to == "camp" && road.entry == "gate" && a.exploring;

            var d1 = JsonUtility.FromJson<SaveData>(JsonUtility.ToJson(GameController.Journey(a, "camp", "gate")));
            var c1 = Scenario.Create(d1.place);
            bool there = c1.Restore(d1) && c1.place == "camp" && c1.silver == 77 && c1.atlas.Count == 1 && c1.atlas.ContainsKey("") && c1.units[2].bag.Count == a.units[2].bag.Count;
            // 在後寨打倒一個人、開一口箱子，再回青石谷
            c1.nerves = false;
            Unit victim = c1.units[3];
            Call(c1, "Damage", victim, 999, false);
            Prop crate = FirstProp(c1, PropKind.Crate);
            var d2 = JsonUtility.FromJson<SaveData>(JsonUtility.ToJson(GameController.Journey(c1, "", "east-road")));
            var a2 = Scenario.Create(d2.place);
            bool back = a2.Restore(d2) && a2.place == "" && FirstProp(a2, PropKind.Chest).open && a2.atlas.Count == 1 && a2.atlas.ContainsKey("camp")
                && a2.xp == c1.xp && a2.xp > 0 && Cheb(a2.units[0], at[0], at[1]) <= 6;
            // 再去一次後寨：倒下的人還是倒著的
            bool again = false;
            if (back)
            {
                var d3 = JsonUtility.FromJson<SaveData>(JsonUtility.ToJson(GameController.Journey(a2, "camp", "gate")));
                var c3 = Scenario.Create(d3.place);
                again = c3.Restore(d3) && !c3.units[3].alive && c3.atlas.ContainsKey("") && !c3.atlas.ContainsKey("camp") && c3.props.Count >= c1.props.Count;
            }

            // ── 主地圖以外：敵人清空就回到自由行動，不算結局 ──
            var k = Scenario.Create("camp");
            k.nerves = false;
            k.Start();
            bool fighting = !k.exploring && k.round > 0;
            // 留下最後一個，讓俠客用自己的招式打倒他（這是一場仗最常見的收尾方式）
            Unit last = null, finisher = k.units[0];
            // 留下的是寨主：其餘的人一個個倒下時會觸發士氣檢定（折損過半、之後寨主倒下），嘍囉可能潰逃離場，寨主不會
            foreach (var u in k.units) if (u.team == 1 && u.alive && u.boss) last = u;
            foreach (var u in k.units) if (u.team == 1 && u.alive && u != last) Call(k, "Damage", u, 9999, false);
            int foesLeft = 0;
            foreach (var u in k.units) if (u.team == 1 && u.alive) foesLeft++;
            bool stillFighting = !k.exploring && last != null && last.alive && foesLeft == 1;
            last.hp = 1;
            Teleport(k, last, Orth(k, k.CellOf(finisher)));
            int swings = 0;
            while (last.alive && swings++ < 200) { finisher.actionLeft = true; k.UseSkill(finisher, finisher.skills[0], last, -1); }
            bool felled = !last.alive && k.over == 0;
            bool roams = k.exploring && k.active != null && k.active.team == 0 && k.Quests().Count == 0;
            k.EndTurn();                                       // 等候片刻：仍然是自由行動，不會憑空擲先攻
            bool calm = k.exploring && k.round == 0;
            foreach (var u in k.units) if (u.team == 0) calm &= u.knownCell < 0;
            bool cleared = stillFighting && felled && roams && calm;
            k.Drain();

            // 最後一人不是被打倒，而是潰逃或投降：一樣算清空，回到自由行動（殺、降、逃都算）
            bool routed = false, yielded = false;
            int shoutsNeeded = 0;
            for (int mode = 0; mode < 2; mode++)
            {
                var q = Scenario.Create("camp");
                q.nerves = false;
                q.Start();
                Set(q, "moraleHalf", true); Set(q, "moraleBoss", true); // 士氣檢定當作已經擲過：留下的那個嘍囉才不會提前跑掉
                Unit straggler = null, speaker = q.units[1];
                foreach (var u in q.units) if (u.team == 1 && u.alive && !u.boss && straggler == null) straggler = u;
                foreach (var u in q.units) if (u.team == 1 && u.alive && u != straggler) Call(q, "Damage", u, 9999, false);
                int left = 0;
                foreach (var u in q.units) if (u.team == 1 && u.alive) left++;
                bool before = !q.exploring && q.round > 0 && straggler != null && straggler.alive && left == 1;
                if (mode == 0) Call(q, "Rout", straggler, "鬥志全失，抱頭鼠竄", "潰逃");
                else
                {
                    // 傷重的嘍囉被喝令成功就棄械投降：走真正的出招流程
                    straggler.hp = 1;
                    Teleport(q, straggler, Orth(q, q.CellOf(speaker)));
                    while (straggler.alive && shoutsNeeded++ < 300) { straggler.defied = 0; speaker.actionLeft = true; q.UseSkill(speaker, Db.Shout, straggler, -1); }
                }
                bool after = before && !straggler.alive && straggler.fled && q.over == 0 && q.exploring && q.round == 0 && q.active != null && q.active.team == 0;
                q.EndTurn();
                after &= q.exploring && q.round == 0 && q.over == 0;
                foreach (var u in q.units) if (u.team == 0) after &= u.knownCell < 0;
                q.Drain();
                if (mode == 0) routed = after; else yielded = after;
            }
            ExpectMp(routed, "when the last foe away from the main map routs, the field should return to free roam");
            ExpectMp(yielded, "when the last foe away from the main map surrenders to a shout, the field should return to free roam");

            Note("Map scenario: definitions " + defs + "; rear camp built (palisade, gate, platforms, hall, 7 foes) " + built + ", walkable through the gate and up the steps " + paths
                + "; party placed at a named entry " + moved + "; valley has the road out " + exit + ", arrived in the camp with the party and the valley in the atlas " + there
                + ", back in the valley with its chest still open and the xp earned " + back + ", the camp remembers who fell " + again
                + "; away from the main map a cleared field returns to free roam " + (fighting && cleared)
                + " (combat began " + fighting + ", only the chief left " + stillFighting + ", felled by a skill in " + swings + " swings " + felled + ", free roam " + roams + ", stays calm after waiting " + calm + ")"
                + "; the same when the last foe routs " + routed + " or surrenders to a shout " + yielded + " (" + shoutsNeeded + " shouts)");
            ExpectMp(defs && built && paths, "the rear camp should be a defined, walkable map");
            ExpectMp(moved, "PlaceParty should put the heroes at a named entry");
            ExpectMp(exit && there && back && again, "travelling between maps should keep each map's state and carry the party");
            ExpectMp(fighting && cleared, "clearing the foes away from the main map should resume free roam instead of ending the game");
        }

        // ───────── 熟練度 ─────────

        static void ExpectMa(bool cond, string what) { if (!cond) problems.Add("mastery scenario: " + what); }

        static void SetMastery(Unit u, string key, int pts) { u.mastery[key] = pts; u.RefreshGear(); }

        static void MasteryScenarios()
        {
            var b = Scenario.Create();
            b.training = true;
            Unit sword = b.units[0], brawler = b.units[1], knife = b.units[2], foe = b.units[3];
            string kSword = Mastery.Key(WeaponClass.Sword), kBow = Mastery.Key(WeaponClass.Bow), kPole = Mastery.Key(WeaponClass.Polearm), kThrown = Mastery.Key(WeaponClass.Thrown);

            // ── 起點：常見兵器入門、冷門兵器生疏、門派擅長的快到熟練；技能有練過的從熟練起 ──
            bool start = sword.MRank(kSword) == 1 && sword.MPoints(kSword) == 60 && sword.MRank(kBow) == 0 && sword.MRank(kPole) == 1
                && knife.MPoints(kThrown) == 60 && brawler.MPoints(Mastery.Key(ArmorClass.Heavy)) == 60 && sword.MRank(Mastery.Key(ArmorClass.Heavy)) == 0
                && sword.MRank(Mastery.Key(Talent.Perception)) == 2 && sword.MRank(Mastery.Key(Talent.Athletics)) == 1
                && foe.MRank(Mastery.Key(WeaponClass.Blade)) == 1 && b.AtkBonus(foe, foe.skills[0]) == foe.Mod(foe.skills[0].ability) + foe.Prof;
            // 出身改了技能，起點跟著改
            b.SetOrigin(brawler, Origin.Healer);
            bool byOrigin = brawler.MRank(Mastery.Key(Talent.Perception)) == 2 && brawler.MRank(Mastery.Key(Talent.Athletics)) == 1;
            b.SetOrigin(brawler, null);
            byOrigin &= brawler.MRank(Mastery.Key(Talent.Athletics)) == 2;
            b.Start();
            b.Drain();

            // ── 累積與進階：擅長的兵器長得快；跨過門檻解鎖特性 ──
            int crit0 = sword.skills[0].critMin, atk0 = b.AtkBonus(sword, sword.skills[0]);
            b.Train(sword, kSword, 20);                       // 20 ×（100 + 悟性 +1 的 5% + 擅長 25%）= 26
            bool grew = sword.MPoints(kSword) == 86 && sword.MRank(kSword) == 2 && sword.skills[0].critMin == crit0 - 1;
            b.Train(sword, kPole, 20);                        // 不擅長：20 × 105% = 21
            grew &= sword.MPoints(kPole) == 41;
            foe.hp = foe.maxHp = 100000;
            int p0 = sword.MPoints(kSword);
            for (int i = 0; i < 60; i++) Call(b, "Attack", sword, sword.skills[0], foe);
            bool byHitting = sword.MPoints(kSword) > p0 + 20;
            int a0 = knife.MPoints(Mastery.Key(ArmorClass.Cloth));
            int knifeMax = knife.maxHp;
            knife.hp = knife.maxHp = 100000;
            for (int i = 0; i < 30; i++) Call(b, "Attack", foe, foe.skills[0], knife);
            knife.hp = knife.maxHp = knifeMax;
            bool byTakingHits = knife.MPoints(Mastery.Key(ArmorClass.Cloth)) >= a0 + 25;
            string roll;
            int t0 = sword.MPoints(Mastery.Key(Talent.Athletics));
            for (int i = 0; i < 5; i++) b.Check(sword, Stat.Str, Talent.Athletics, out roll);
            bool byChecking = sword.MPoints(Mastery.Key(Talent.Athletics)) >= t0 + 10;
            b.training = false;
            b.Drain();

            // ── 兵器的特性 ──
            SetMastery(sword, kSword, 250);
            bool swordPerks = sword.skills[0].critMin == crit0 - 1 && b.AtkBonus(sword, sword.skills[0]) == atk0 + 1;
            SetMastery(sword, kSword, 700);
            b.active = sword;
            sword.surged = false; sword.moveLeft = 3;
            for (int i = 0; i < 40 && sword.moveLeft == 3; i++) Call(b, "Attack", sword, sword.skills[0], foe);
            swordPerks &= sword.moveLeft == 5;
            for (int i = 0; i < 20; i++) Call(b, "Attack", sword, sword.skills[0], foe);
            swordPerks &= sword.moveLeft == 5;               // 每回合只有一次
            Arm(b, sword, Gears.Spear);
            b.Equip(sword, Slot.MainHand, Gears.Spear);
            int reach0 = sword.skills[0].reach;
            SetMastery(sword, kPole, 700);
            bool pole = reach0 == 2 && sword.skills[0].reach == 3;
            int range0 = knife.skills[0].range;
            SetMastery(knife, kThrown, 250);
            bool thrown = knife.skills[0].range == range0 + 1;
            // 生疏的兵器命中 −2，練到入門就沒有減值
            Arm(b, sword, Gears.LongBow);
            sword.freeLeft = true;
            b.Equip(sword, Slot.MainHand, Gears.LongBow);
            int raw = b.AtkBonus(sword, sword.skills[0]);
            SetMastery(sword, kBow, 20);
            bool rawPenalty = sword.WeaponClass == WeaponClass.Bow && b.AtkBonus(sword, sword.skills[0]) == raw + Mastery.RawPenalty;

            // ── 護甲的特性 ──
            string kHeavy = Mastery.Key(ArmorClass.Heavy), kMed = Mastery.Key(ArmorClass.Medium);
            int mv = brawler.move;
            SetMastery(brawler, kHeavy, 80);
            bool heavy = brawler.move == mv + 1;
            SetMastery(brawler, kHeavy, 250);
            int bx = brawler.x, by = brawler.y;
            Call(b, "Push", brawler, 1, 0, 1, "震退");
            heavy &= brawler.x == bx && brawler.y == by && brawler.ap.steady == 1;
            bool noisyBefore = brawler.Clanky;
            SetMastery(brawler, kHeavy, 700);
            heavy &= noisyBefore && !brawler.Clanky;   // 鐵甲加鐵裙甲：同一類的每一件都不再有聲響
            var c2 = Scenario.Create();
            Unit s2 = c2.units[0];
            Arm(c2, s2, Gears.Chain);
            c2.Equip(s2, Slot.Upper, Gears.Chain);
            int withRaw = c2.AtkBonus(s2, s2.skills[0]), cap0 = s2.dexCap;
            bool clank0 = s2.Clanky;
            SetMastery(s2, kMed, 700);
            bool medium = s2.RawArmor == false && c2.AtkBonus(s2, s2.skills[0]) == withRaw + 1 && s2.dexCap == cap0 + 1 && clank0 && !s2.Clanky;

            // ── 技能檢定看階級；宗師最多三項 ──
            string kAth = Mastery.Key(Talent.Athletics);
            SetMastery(s2, kAth, 0);
            int cRaw = c2.CheckBonus(s2, Stat.Str, Talent.Athletics);
            SetMastery(s2, kAth, 20);
            int cNew = c2.CheckBonus(s2, Stat.Str, Talent.Athletics);
            SetMastery(s2, kAth, 250);
            int cAdept = c2.CheckBonus(s2, Stat.Str, Talent.Athletics);
            bool checks = cRaw == s2.Mod(Stat.Str) - 2 && cNew == s2.Mod(Stat.Str) && cAdept == s2.Mod(Stat.Str) + s2.Prof + 2;
            c2.training = true;
            SetMastery(s2, kSword, 700); SetMastery(s2, kMed, 700); SetMastery(s2, kAth, 700); SetMastery(s2, kBow, 690);
            c2.Train(s2, kBow, 100);
            bool cap = s2.Grandmasteries == 3 && s2.MPoints(kBow) == Mastery.Need[4] - 1;

            // ── 存讀檔與換場景 ──
            var d = JsonUtility.FromJson<SaveData>(JsonUtility.ToJson(b.Save()));
            var c = Scenario.Create();
            bool ok = c.Restore(d);
            bool kept = ok && c.units[0].MPoints(kSword) == 700 && c.units[0].MPoints(kPole) == 700 && c.units[2].MPoints(kThrown) == 250 && c.units[2].skills[0].range == range0 + 1
                && c.units[1].move == brawler.move && c.units[3].mastery.Count == 0;
            var inn = Scenario.Create("inn");
            inn.LoadParty(b.SaveParty());
            bool carried = inn.units[0].MPoints(kSword) == 700 && inn.units[2].skills[0].range == range0 + 1 && inn.units[1].ap.steady == 1;

            Note("Mastery scenario: starting ranks by sect and talents " + start + ", origin resets talent ranks " + byOrigin + "; training with favoured bonus and rank-up perk " + grew
                + ", grows by hitting " + byHitting + ", by being attacked " + byTakingHits + ", by making checks " + byChecking
                + "; sword perks (crit, hit, extra move once a turn) " + swordPerks + ", polearm reach " + pole + ", thrown range " + thrown + ", unfamiliar weapon −2 " + rawPenalty
                + "; heavy armour (move, steady) " + heavy + ", medium armour (unfamiliar −1, dex cap, quiet) " + medium + "; checks by rank " + checks + " (" + cRaw + "/" + cNew + "/" + cAdept + "), at most three grandmasteries " + cap
                + "; saved and loaded " + kept + ", carried into another scene " + carried);
            ExpectMa(start && byOrigin, "starting mastery should follow the sect and the trained talents");
            ExpectMa(grew && byHitting && byTakingHits && byChecking, "mastery should grow by doing and unlock a perk at each rank");
            ExpectMa(swordPerks && pole && thrown && rawPenalty, "weapon mastery perks and the unfamiliar-weapon penalty should apply");
            ExpectMa(heavy && medium, "armour mastery perks should apply");
            ExpectMa(checks && cap, "skill checks should follow the rank; grandmasteries are capped at three");
            ExpectMa(kept && carried, "mastery should survive saving and scene changes");
        }

        // ───────── 敵人的道具、性情、場景互動、逃跑 ─────────

        static void ExpectA(bool cond, string what) { if (!cond) problems.Add("foe scenario: " + what); }

        static readonly StringBuilder foeLog = new StringBuilder();

        // 讓 f 像是剛輪到他一樣行動一次
        static List<Ev> Act(Battle b, Unit f)
        {
            b.Drain();
            f.moveLeft = f.move;
            f.actionLeft = f.bonusLeft = f.freeLeft = f.reactionLeft = true;
            b.Observe();
            EnemyAI.Take(b, f);
            var evs = b.Drain();
            foeLog.AppendLine("── " + f.name + "（" + Db.AiNames[(int)f.ai] + "）行動 ──");
            foreach (var e in evs)
            {
                if (e.type == EvType.Log) foeLog.AppendLine("  " + Tags.Replace(e.text, ""));
                else if (e.type == EvType.Move) { int c = e.path[e.path.Length - 1]; foeLog.AppendLine("  " + e.a.name + " 移動到 (" + b.world.X(c) + "," + b.world.Y(c) + "," + b.world.Z(c) + ")"); }
            }
            return evs;
        }

        static Unit Struck(List<Ev> evs, Unit by)
        {
            foreach (var e in evs) if (e.type == EvType.Attack && e.a == by) return e.b;
            return null;
        }

        static void FoeScenarios()
        {
            var log = new StringBuilder();
            Battle b = null;
            VoxelWorld w = null;
            int px = -1, py = -1, pz = -1;
            Func<int, int, int> at = (dx, dy) => w.Idx(px + dx, py + dy, pz);
            // 每個小情境都開一場新的，把三名俠客與要測的敵人擺到平地上
            Func<bool> fresh = () =>
            {
                b = Scenario.Create(); w = b.world;
                b.nerves = false;
                b.Start();
                px = -1;
                for (int y = 0; y < w.D && px < 0; y++)
                    for (int x = 0; x < w.W; x++)
                    {
                        int z;
                        if (FlatPatch(b, x, y, 3, 5, out z)) { px = x; py = y; pz = z; break; }
                    }
                foreach (var h in b.units) if (h.team == 0) { h.stealth = -99; }
                // 另外兩名俠客先挪到南邊的村子裡，免得干擾
                if (px >= 0)
                {
                    Teleport(b, b.units[1], w.Idx(0, MapGen.VillageY + 5, w.TopStand(0, MapGen.VillageY + 5)));
                    Teleport(b, b.units[2], w.Idx(1, MapGen.VillageY + 5, w.TopStand(1, MapGen.VillageY + 5)));
                }
                foreach (var h in b.units) b.Forget(h);
                b.Drain();
                return px >= 0;
            };
            Action<Unit, int, int> put = (u, dx, dy) => { Teleport(b, u, at(dx, dy)); if (u.team == 1) { u.fx = 0; u.fy = 1; } else { u.fx = 0; u.fy = -1; } };
            if (!fresh()) { problems.Add("foe scenario: no flat patch to test on"); return; }

            // ── 吃藥：魯鈍三成才吃、機警一半就吃、兇悍不吃 ──
            Unit fierce = b.units[3], dull = b.units[4], sly = b.units[5], hero = b.units[0];
            bool kinds = fierce.ai == AiKind.Fierce && dull.ai == AiKind.Dull && sly.ai == AiKind.Cunning && b.units[6].ai == AiKind.Cunning && b.units[8].boss;
            put(hero, 1, 4);
            dull.bag.Clear(); b.Give(dull, Item.Salve);
            put(dull, 1, 0);
            dull.hp = 6; // 43%：還不到三成
            Act(b, dull);
            bool dullWaits = b.BagCount(dull, Item.Salve) == 1;
            put(dull, 1, 0);
            dull.hp = 4; // 29%
            Act(b, dull);
            bool dullHeals = b.BagCount(dull, Item.Salve) == 0 && dull.hp > 4;
            Dump(b, log);

            fresh();
            fierce = b.units[3]; sly = b.units[5]; hero = b.units[0];
            put(hero, 1, 4);
            put(fierce, 1, 0);
            fierce.hp = 2;
            Act(b, fierce);
            bool fierceNever = b.BagCount(fierce, Item.Salve) == 1;
            put(sly, 0, 0);
            sly.bag.Clear(); b.Give(sly, Item.Salve);
            sly.hp = 7; // 50%
            int slyCell = b.CellOf(sly);
            Act(b, sly);
            bool slyHeals = b.BagCount(sly, Item.Salve) == 0 && sly.hp > 7 && b.CellOf(sly) == slyCell;
            Dump(b, log);

            // ── 石灰、霹靂彈、鐵蒺藜 ──
            fresh();
            sly = b.units[5]; hero = b.units[0];
            put(hero, 1, 2);
            put(sly, 1, 0);
            Act(b, sly);
            bool lime = b.BagCount(sly, Item.Lime) == 0;
            Dump(b, log);

            fresh();
            Unit chief = b.units[8];
            hero = b.units[0];
            put(hero, 1, 4);
            put(chief, 1, 0);
            int hp0 = hero.hp;
            Act(b, chief);
            bool bomb = b.BagCount(chief, Item.Thunder) == 0 && hero.hp < hp0;
            // 機警的人不會炸到自己人
            fresh();
            chief = b.units[8]; hero = b.units[0]; dull = b.units[4];
            put(hero, 1, 4);
            put(dull, 1, 3);
            put(chief, 1, 0);
            Act(b, chief);
            bool spares = b.BagCount(chief, Item.Thunder) == 1;
            // 魯鈍的人平常想不到要丟，慌了才亂丟
            fresh();
            dull = b.units[4]; hero = b.units[0];
            put(hero, 1, 4);
            put(dull, 1, 0);
            Act(b, dull);
            bool dullKeeps = b.BagCount(dull, Item.Thunder) == 1;
            put(dull, 1, 0);
            put(hero, 1, 4);
            dull.hp = 6;
            Act(b, dull);
            bool dullPanics = b.BagCount(dull, Item.Thunder) == 0;
            Dump(b, log);

            fresh();
            Unit archer = b.units[6];
            hero = b.units[0];
            put(hero, 1, 3);
            put(archer, 1, 0);
            Act(b, archer);
            Prop spikes = b.PropAt(at(1, 1));
            bool strewn = spikes != null && spikes.kind == PropKind.Caltrops && spikes.owner == 1 && b.BagCount(archer, Item.Caltrops) == 0;
            bool stepped = false;
            if (strewn)
            {
                hero.moveLeft = 6;
                b.ComputeReach(hero);
                stepped = b.Move(hero, at(1, 1)) && spikes.gone;
            }
            Dump(b, log);

            // ── 挑對象：機警的挑傷重的，魯鈍的只打最近的 ──
            fresh();
            archer = b.units[6]; hero = b.units[0];
            Unit weak = b.units[2];
            archer.bag.Clear();
            archer.hp = archer.maxHp = 200; // 魯鈍的人不顧借機攻擊，別讓他半路被砍倒
            put(hero, 0, 3);
            put(weak, 2, 4);
            weak.hp = 3;
            put(archer, 1, 0);
            Unit t1 = Struck(Act(b, archer), archer);
            bool pickWeak = t1 == weak;
            fresh();
            archer = b.units[6]; hero = b.units[0]; weak = b.units[2];
            archer.bag.Clear();
            archer.hp = archer.maxHp = 200; // 魯鈍的人不顧借機攻擊，別讓他半路被砍倒
            archer.ai = AiKind.Dull;
            put(hero, 0, 3);
            put(weak, 2, 4);
            weak.hp = 3;
            put(archer, 1, 0);
            Unit t2 = Struck(Act(b, archer), archer);
            bool picks = pickWeak && t2 == hero;
            Dump(b, log);

            // ── 場景：機警的踢火油桶，魯鈍的不會；被石灰迷了眼會找水洗 ──
            fresh();
            sly = b.units[5]; hero = b.units[0];
            sly.bag.Clear();
            var barrel = b.AddProp(PropKind.Barrel, at(1, 2), "火油桶");
            put(hero, 1, 4);
            put(sly, 1, 0);
            hp0 = hero.hp;
            Act(b, sly);
            bool kicks = barrel.gone && hero.hp < hp0 && sly.alive;
            fresh();
            dull = b.units[4]; hero = b.units[0];
            dull.bag.Clear();
            barrel = b.AddProp(PropKind.Barrel, at(1, 2), "火油桶");
            put(hero, 1, 4);
            put(dull, 1, 0);
            Act(b, dull);
            bool dullIgnores = !barrel.gone;
            fresh();
            sly = b.units[5]; hero = b.units[0];
            var pail = b.AddProp(PropKind.Bucket, at(2, 0), "水桶");
            put(hero, 1, 4);
            put(sly, 1, 0);
            sly.blind = 2;
            Act(b, sly);
            bool washes = pail.open && sly.blind == 0;
            Dump(b, log);

            Note("Foe scenario items: kinds assigned " + kinds + "; dull keeps his salve at 43% " + dullWaits + " and drinks at 29% " + dullHeals + ", fierce never " + fierceNever + ", cunning drinks at 50% and holds " + slyHeals
                + "; cunning throws lime " + lime + ", the chief throws his bomb " + bomb + " but not onto his own man " + spares + ", dull keeps his bomb " + dullKeeps + " until he panics " + dullPanics
                + "; archer strews caltrops " + strewn + " and a hero steps on them " + stepped);
            Note("Foe scenario kinds and scene: cunning shoots the wounded one, dull the nearest " + picks + " (" + (t1 != null ? t1.name : "none") + " / " + (t2 != null ? t2.name : "none") + ")"
                + "; cunning kicks the oil barrel " + kicks + ", dull does not " + dullIgnores + ", a blinded foe washes at a bucket " + washes);
            ExpectA(kinds, "the bandits should have their temperaments: fierce, dull, cunning; archers cunning");
            ExpectA(dullWaits && dullHeals && fierceNever && slyHeals, "healing thresholds should follow temperament");
            ExpectA(lime && bomb && spares && dullKeeps && dullPanics, "thrown items should follow temperament");
            ExpectA(strewn && stepped, "an archer should strew caltrops that hurt heroes");
            ExpectA(picks, "cunning foes should pick the wounded target, dull ones the nearest");
            ExpectA(kicks && dullIgnores && washes, "cunning foes should use the scene; dull ones should not");

            // ── 膽氣：受重創或傷重時擲豁免，可能逃也可能不逃 ──
            fresh();
            b.nerves = true;
            fierce = b.units[3]; sly = b.units[5]; chief = b.units[8];
            int fledBig = 0, fledSmall = 0, fledFierce = 0, fledLow = 0, fledBoss = 0, fledOff = 0;
            const int N = 300;
            for (int i = 0; i < N; i++)
            {
                sly.hp = sly.maxHp; sly.fleeing = false; sly.shaken = false;
                Call(b, "Damage", sly, 5, false);            // 一擊去掉 36%：重創
                if (sly.fleeing) fledBig++;
                sly.hp = sly.maxHp; sly.fleeing = false; sly.shaken = true;
                Call(b, "Damage", sly, 2, false);            // 小傷
                if (sly.fleeing) fledSmall++;
                sly.hp = 7; sly.fleeing = false; sly.shaken = false;
                Call(b, "Damage", sly, 2, false);            // 掉到 36%：傷重（每人只檢定一次）
                if (sly.fleeing) fledLow++;
                fierce.hp = fierce.maxHp; fierce.fleeing = false; fierce.shaken = false;
                Call(b, "Damage", fierce, 5, false);         // 兇悍的不當一回事
                if (fierce.fleeing) fledFierce++;
                chief.hp = chief.maxHp; chief.fleeing = false;
                Call(b, "Damage", chief, 30, false);         // 寨主不逃
                if (chief.fleeing) fledBoss++;
            }
            b.nerves = false;
            for (int i = 0; i < 50; i++)
            {
                sly.hp = sly.maxHp; sly.fleeing = false; sly.shaken = false;
                Call(b, "Damage", sly, 9, false);
                if (sly.fleeing) fledOff++;
            }
            bool nerve = fledBig > 0 && fledBig < N && fledLow > 0 && fledLow < N && fledSmall == 0 && fledFierce == 0 && fledBoss == 0 && fledOff == 0;
            b.Drain();

            // 逃跑的人只顧往外跑，跑掉之後身上的東西也帶走了
            fresh();
            sly = b.units[5]; hero = b.units[0];
            put(hero, 1, 1);
            put(sly, 1, 0);
            sly.fleeing = true;
            int loots = 0, d0 = Cheb(sly, hero.x, hero.y), turns = 0;
            foreach (var p in b.props) if (p.kind == PropKind.Loot) loots++;
            bool ran = false, struck = false;
            while (sly.alive && turns < 5)
            {
                turns++;
                sly.fleeTurns = turns;
                if (Struck(Act(b, sly), sly) != null) struck = true;
                if (!sly.alive || Cheb(sly, hero.x, hero.y) > d0) ran = true;
            }
            int loots2 = 0;
            foreach (var p in b.props) if (p.kind == PropKind.Loot) loots2++;
            bool gotAway = !sly.alive && (sly.fled || sly.hp <= 0) && !struck;
            bool tookIt = !sly.fled || loots2 == loots;
            Dump(b, log);
            Note("Foe scenario nerve: of " + N + " heavy blows a cunning foe fled " + fledBig + ", of " + N + " drops below 40% he fled " + fledLow + ", small wounds " + fledSmall + ", fierce " + fledFierce + ", the chief " + fledBoss
                + ", with nerves off " + fledOff + "; a fleeing foe ran " + ran + " and was gone after " + turns + " turns " + gotAway + " taking his things " + tookIt);
            ExpectA(nerve, "a heavy blow or a grave wound should sometimes (not always) make a foe flee, by temperament; the chief never flees");
            ExpectA(gotAway && tookIt, "a fleeing foe should run without attacking and leave the field with his belongings");
            File.WriteAllText(Path.Combine(outDir, "foe-scenarios.txt"), foeLog.ToString() + log, Encoding.UTF8);
        }

        // ───────── 存檔與任務 ─────────

        static void ExpectS(bool cond, string what) { if (!cond) problems.Add("save scenario: " + what); }

        static bool Same<T>(T[] a, T[] b) where T : IEquatable<T>
        {
            if (a.Length != b.Length) return false;
            for (int i = 0; i < a.Length; i++) if (!a[i].Equals(b[i])) return false;
            return true;
        }

        static string QuestText(Battle b)
        {
            var sb = new StringBuilder();
            foreach (var q in b.Quests()) { sb.Append(q.title).Append(q.Done ? "[done]" : q.Failed ? "[failed]" : ""); foreach (var l in q.lines) sb.Append('|').Append(l.text).Append(l.done ? "✓" : l.failed ? "✗" : "○"); sb.Append('\n'); }
            return sb.ToString();
        }

        static void SaveScenarios()
        {
            // 做一堆會留下痕跡的事，存檔，讀回另一場新的戰局，逐項比對
            var b = Scenario.Create();
            var w = b.world;
            b.explore = true;
            b.Start();
            Unit h0 = b.units[0], h1 = b.units[1], h2 = b.units[2];
            b.Equip(h0, Slot.MainHand, Gears.Spear);
            b.Equip(h0, Slot.Feet, Gears.SwiftBoots);
            b.Equip(h0, Slot.Charm1, Gears.Mirror);

            Prop chest = FirstProp(b, PropKind.Chest), npc = FirstProp(b, PropKind.Npc), rock = FirstProp(b, PropKind.Boulder);
            int side = Orth(b, chest.cell);
            if (side >= 0) { Teleport(b, h2, side); for (int i = 0; i < 40 && !chest.open; i++) { h2.freeLeft = true; b.Interact(h2, chest); } }
            side = Orth(b, npc.cell);
            if (side >= 0) { Teleport(b, h0, side); for (int i = 0; i < 60 && !npc.guided; i++) { npc.tried = 0; b.Talk(h0, npc, TalkWay.Persuade); } }
            int near = Orth(b, b.CellOf(h2));
            if (near >= 0) b.UseItem(h2, Item.SmokeBomb, null, near);
            near = Orth(b, b.CellOf(h0));
            if (near >= 0) b.UseItem(h0, Item.Caltrops, null, near);
            Call(b, "Damage", b.units[3], 999, false);   // 倒下一個山賊：掉落物
            // 推一次滾石（推不動也無妨）
            int rx = w.X(rock.cell), ry = w.Y(rock.cell);
            int north = w.Idx(rx, ry - 1, w.TopStand(rx, ry - 1));
            if (w.occ[north] < 0) { Teleport(b, h1, north); for (int i = 0; i < 20 && w.X(rock.cell) == rx && w.Y(rock.cell) == ry && !rock.gone; i++) { h1.actionLeft = true; b.Interact(h1, rock); } }
            h1.poison = 2; h1.hp = 20; h1.stun = false;
            if (b.exploring) Call(b, "BeginCombat"); // 存在回合制進行到一半的時候
            b.UpdateVision(); // 測試裡用瞬移擺人，沒有經過正常移動，這裡補算一次視野
            b.Drain();

            string json = JsonUtility.ToJson(b.Save());
            var d = JsonUtility.FromJson<SaveData>(json);
            var c = Scenario.Create();
            bool ok = c.Restore(d);

            bool unitsSame = ok;
            for (int i = 0; ok && i < b.units.Count; i++)
            {
                Unit x = b.units[i], y = c.units[i];
                bool same = x.x == y.x && x.y == y.y && x.z == y.z && x.hp == y.hp && x.qi == y.qi && x.alive == y.alive && x.fled == y.fled && x.poison == y.poison
                    && x.fx == y.fx && x.fy == y.fy && x.knownCell == y.knownCell && x.Ac == y.Ac && x.move == y.move && x.skills[0].name == y.skills[0].name
                    && x.look.weapon == y.look.weapon && x.look.outfit == y.look.outfit && x.bag.Count == y.bag.Count && x.moveLeft == y.moveLeft && x.actionLeft == y.actionLeft;
                for (int k = 0; same && k < x.gear.Length; k++) same = x.gear[k] == y.gear[k];
                for (int k = 0; same && k < x.bag.Count; k++) same = x.bag[k].item == y.bag[k].item && x.bag[k].n == y.bag[k].n;
                if (!same) { unitsSame = false; problems.Add("save scenario: unit " + x.name + " differs after loading"); }
            }
            bool propsSame = ok && b.props.Count == c.props.Count;
            for (int i = 0; propsSame && i < b.props.Count; i++)
            {
                Prop x = b.props[i], y = c.props[i];
                if (x.kind != y.kind || x.cell != y.cell || x.gone != y.gone || x.open != y.open || x.found != y.found || x.item != y.item || x.attitude != y.attitude || x.guided != y.guided)
                { propsSame = false; problems.Add("save scenario: prop " + x.name + " differs after loading"); }
            }
            string diff = "";
            if (ok)
            {
                if (!Same(b.world.occ, c.world.occ)) diff += " occ";
                if (!Same(b.world.blocked, c.world.blocked)) diff += " blocked";
                if (!Same(b.world.wall, c.world.wall)) diff += " wall";
                if (!Same(b.world.smoke, c.world.smoke)) diff += " smoke";
                if (!Same(b.world.propAt, c.world.propAt)) diff += " propAt";
                if (!Same(b.vision.seen, c.vision.seen)) diff += " seen";
                if (diff.Length > 0) Note("Save scenario: arrays that differ:" + diff);
            }
            bool worldSame = ok && diff.Length == 0;
            bool turnSame = ok && b.round == c.round && b.exploring == c.exploring && b.over == c.over && b.active.id == c.active.id && b.order.Count == c.order.Count
                && b.SmokeCount == c.SmokeCount && b.stash.Count == c.stash.Count && b.alerts == c.alerts;
            for (int i = 0; turnSame && i < b.order.Count; i++) turnSame = b.order[i].id == c.order[i].id;
            for (int i = 0; turnSame && i < b.stash.Count; i++) turnSame = b.stash[i] == c.stash[i];
            bool questsSame = ok && QuestText(b) == QuestText(c);

            // 讀回來的戰局要能繼續打
            bool playable = false;
            if (ok)
            {
                c.autoHeroes = true; c.maxRounds = 80;
                c.EndTurn();
                c.Drain();
                playable = c.over != 0;
            }
            // 版本不對的存檔要被拒絕，而且不能把戰局弄壞
            d.version = 99;
            var fresh = Scenario.Create();
            string before = HeroState(fresh);
            bool rejects = !fresh.Restore(d) && !fresh.Restore(null) && HeroState(fresh) == before;

            int dynamic = 0;
            foreach (var p in b.props) if (p.kind == PropKind.Caltrops || p.kind == PropKind.Loot) dynamic++;
            Note("Save scenario: " + json.Length + " chars, restored " + ok + ", units " + unitsSame + ", props " + propsSame + " (" + b.props.Count + " incl. " + dynamic + " created in play, chest open " + chest.open
                + ", woodcutter guided " + npc.guided + ", clouds " + b.SmokeCount + "), world arrays " + worldSame + ", turn state " + turnSame + ", quests " + questsSame
                + ", battle plays on to an end " + playable + ", bad save rejected " + rejects);
            ExpectS(ok && unitsSame && propsSame && worldSame && turnSame && questsSame, "a loaded battle should match the saved one exactly");
            ExpectS(dynamic >= 2 && chest.open && npc.guided && b.SmokeCount == 1, "the scenario should have exercised loot, caltrops, the chest, the woodcutter and smoke before saving");
            ExpectS(playable, "a loaded battle should play on to its end");
            ExpectS(rejects, "a save of another version should be rejected without touching the battle");

            // ── 任務 ──
            b = Scenario.Create(); w = b.world; b.explore = true; b.Start();
            var q0 = b.Quests();
            bool fresh0 = q0.Count == 5;
            foreach (var q in q0) if (q.Done || q.Failed) fresh0 = false;
            chest = FirstProp(b, PropKind.Chest);
            side = Orth(b, chest.cell);
            if (side >= 0) { Teleport(b, b.units[2], side); for (int i = 0; i < 40 && !chest.open; i++) { b.units[2].freeLeft = true; b.Interact(b.units[2], chest); } }
            bool chestQuest = b.Quests()[2].Done;
            foreach (var u in b.units) if (u.team == 1 && u.alive) Call(b, "Damage", u, 999, false);
            var q1 = b.Quests();
            bool mainDone = q1[0].Done && b.over == 1 && q1[4].Done;
            bool ambushFailedOrOpen = !q1[3].Done;
            Note("Quest scenario: 5 quests all open at the start " + fresh0 + ", chest quest completes " + chestQuest + ", main quest and no-casualty challenge complete on victory " + mainDone
                + ", ambush challenge not credited without an ambush " + ambushFailedOrOpen);
            ExpectS(fresh0 && chestQuest && mainDone && ambushFailedOrOpen, "quests should track the state of the battle");
        }

        // ───────── 自由行動 ─────────

        static void ExpectX(bool cond, string what) { if (!cond) problems.Add("explore scenario: " + what); }

        static void ExploreScenarios()
        {
            var log = new StringBuilder();
            var b = Scenario.Create();
            var w = b.world;
            b.explore = true;
            b.Start();
            Dump(b, log);
            var hero = b.active;
            bool begins = b.exploring && b.round == 0 && hero != null && hero.team == 0 && hero.moveLeft >= Battle.ExploreMove && b.order.Count == 0;

            // 連走好幾段：每段都走得動，行動力會補滿，敵人在這期間有張望
            int legs = 0, walked = 0;
            bool scanned = false;
            for (int k = 0; k < 6 && b.exploring; k++)
            {
                b.ComputeReach(hero);
                int dest = -1, bestCost = 0;
                foreach (int c in b.pf.reach)
                    if (w.X(c) < 8 && w.Y(c) > 13 && b.pf.CostOf(c) > bestCost && b.PropAt(c) == null) { bestCost = b.pf.CostOf(c); dest = c; }
                if (dest < 0 || !b.Move(hero, dest)) break;
                legs++; walked += bestCost;
                foreach (var e in b.units) if (e.team == 1 && (e.fx != e.homeFx || e.fy != e.homeFy)) scanned = true;
            }
            bool free = legs == 6 && b.exploring && hero.moveLeft >= Battle.ExploreMove && hero.actionLeft && walked > 30;

            // 用道具、換人、等候都不會結束自由行動
            hero.hp -= 5;
            bool item = b.UseItem(hero, Item.Salve, null) && hero.actionLeft && b.exploring;
            Unit other = b.units[hero.id == 1 ? 2 : 1];
            bool switched = b.Select(other) && b.active == other && !b.Select(b.units[3]);
            b.EndTurn();
            bool waited = b.exploring && b.round == 0;
            Dump(b, log);
            Note("Explore scenario free roam: starts exploring " + begins + ", walked " + legs + " legs (" + walked + " points) without turns " + free + ", guards kept scanning " + scanned
                + ", item usable " + item + ", switch hero " + switched + ", waiting passes time without combat " + waited);
            ExpectX(begins, "with explore set the battle should start in free roam with no initiative order");
            ExpectX(free && scanned, "free roam should allow unlimited movement while the guards keep scanning");
            ExpectX(item && switched && waited, "items, switching heroes and waiting should all work in free roam");

            // 被發現：擲先攻進入回合制
            Unit bandit = b.units[3];
            hero = b.active;
            int seen = FindCell(b, (x, y, z) => Cheb(bandit, x, y) >= 2 && Cheb(bandit, x, y) <= Battle.PlainSight
                && Vision.InFront(bandit.x, bandit.y, bandit.fx, bandit.fy, x, y) && b.vision.CanSeeCell(bandit.x, bandit.y, bandit.z, bandit.fx, bandit.fy, x, y, z));
            if (seen < 0) problems.Add("explore scenario: no cell in the bandit's sight");
            else
            {
                Teleport(b, hero, seen);
                b.Face(hero, bandit.x, bandit.y); // 任何一個動作之後都會重新判定誰看見誰
                var sb2 = new StringBuilder(); Dump(b, sb2); log.Append(sb2);
                bool fight = !b.exploring && b.round >= 1 && b.order.Count == b.units.Count && sb2.ToString().Contains("遭遇戰") && sb2.ToString().Contains("先攻");
                Note("Explore scenario spotted: combat begins with an initiative roll " + fight + " (round " + b.round + ", alerts " + b.alerts + ")");
                ExpectX(fight, "being spotted should end free roam and roll initiative");
            }

            // 先動手：突襲，對方措手不及
            b = Scenario.Create(); w = b.world; b.explore = true; b.Start();
            {
                Unit h = b.units[0], boss = b.units[8];
                int behind = FindCell(b, (x, y, z) =>
                {
                    if (Cheb(boss, x, y) != 1 || Math.Abs(z - boss.z) > 1) return false;
                    foreach (var f in b.units)
                        if (f.team == 1 && Cheb(f, x, y) <= Battle.PlainSight && Vision.InFront(f.x, f.y, f.fx, f.fy, x, y) && b.vision.CanSeeCell(f.x, f.y, f.z, f.fx, f.fy, x, y, z)) return false;
                    return true;
                });
                if (behind < 0) problems.Add("explore scenario: no cell behind the boss");
                else
                {
                    h.stealth = 30;
                    Teleport(b, h, behind);
                    bool hit = b.UseSkill(h, h.skills[0], boss, -1);
                    int spins = 0;
                    while (b.over == 0 && b.round < 2 && spins++ < 30) b.EndTurn(); // 等寨主的第一個回合過去
                    var sb3 = new StringBuilder(); Dump(b, sb3); log.Append(sb3);
                    string t3 = sb3.ToString();
                    bool ambush = hit && !b.exploring && boss.ambushed && t3.Contains("出其不意") && t3.Contains("遭遇戰") && t3.Contains(boss.name + " 措手不及，這一回合來不及反應");
                    Note("Explore scenario ambush: striking first starts combat with the target surprised " + ambush);
                    ExpectX(ambush, "attacking from free roam should start combat with a surprise round");
                }
            }

            // 跑步比較容易被發現
            b = Scenario.Create(); w = b.world; b.explore = true; b.Start();
            {
                Unit h = b.units[0], guard = b.units[3];
                int far = FindCell(b, (x, y, z) =>
                {
                    if (!b.vision.CanSeeCell(guard.x, guard.y, guard.z, guard.fx, guard.fy, x, y, z)) return false;
                    foreach (var f in b.units) if (f.team == 1 && Cheb(f, x, y) < 5) return false;
                    return true;
                });
                if (far < 0) problems.Add("explore scenario: no distant cell in the guard's view");
                else
                {
                    Teleport(b, h, far);
                    h.stealth = b.Perception(guard) + 3; h.ran = false; h.stealthTold = false;
                    b.Observe();
                    bool walkHidden = h.knownCell < 0;
                    h.ran = true;
                    b.Observe();
                    bool runSeen = h.knownCell >= 0;
                    Dump(b, log);
                    Note("Explore scenario running: a marginal stealth roll hides a walker " + walkHidden + ", but not a runner " + runSeen);
                    ExpectX(walkHidden && runSeen, "running should cost 5 stealth");
                }
            }
            File.WriteAllText(Path.Combine(outDir, "explore-scenarios.txt"), log.ToString(), Encoding.UTF8);
        }

        // ───────── 效能基準 ─────────

        static readonly StringBuilder benchOut = new StringBuilder();

        // 跑 n 次，記下每次平均花多少毫秒、配置多少記憶體
        static double Measure(string name, int n, Action body)
        {
            body(); // 暖身：第一次常包含 JIT 與快取建立
            GC.Collect();
            long mem0 = GC.GetTotalMemory(false);
            int gc0 = GC.CollectionCount(0);
            var sw = System.Diagnostics.Stopwatch.StartNew();
            for (int i = 0; i < n; i++) body();
            sw.Stop();
            long mem1 = GC.GetTotalMemory(false);
            double ms = sw.Elapsed.TotalMilliseconds / n;
            string alloc = GC.CollectionCount(0) != gc0 ? "(gc ran)" : ((mem1 - mem0) / n) + " B";
            string line = "Bench " + name.PadRight(34) + ms.ToString("0.0000").PadLeft(10) + " ms   alloc " + alloc;
            benchOut.AppendLine(line);
            Note(line);
            return ms;
        }

        /// <summary>
        /// 大地圖壓力測試：96×96 的荒野、60 個敵人。量生成、建網格、畫一幀、跑一輪各要多久，
        /// 以及「遠處沒事的人不佔回合時間」省下多少等待。
        /// </summary>
        static void StressBench(object gc)
        {
            // 迷霧是照主場景的地圖算的，套不到這張測試地圖上：量的時候先關掉
            bool fogWas = (bool)Get(gc, "fogOn");
            Call(gc, "SetFog", false);
            const int Size = 96, Foes = 60;
            var sw = System.Diagnostics.Stopwatch.StartNew();
            var w = MapGen.Wild(Size, Size);
            double genMs = sw.Elapsed.TotalMilliseconds;
            var b = Scenario.Stress(w, Foes);
            int foes = 0;
            foreach (var u in b.units) if (u.team == 1) foes++;

            // 畫面：建在遠離主場景的地方，量完就拆掉
            var root = new GameObject("Stress").transform;
            root.position = new Vector3(0, 0, 3000);
            sw.Restart();
            TerrainMesher.Build(w, root, new Color(0.875f, 0.865f, 0.820f));
            double meshMs = sw.Elapsed.TotalMilliseconds;
            int pieces = root.GetComponentsInChildren<MeshRenderer>().Length;
            sw.Restart();
            var views = new List<UnitView>();
            foreach (var u in b.units)
            {
                var v = new UnitView(u, w, root);
                v.root.position = Vis.Cell(w, b.CellOf(u)) + root.position;
                views.Add(v);
            }
            double unitsMs = sw.Elapsed.TotalMilliseconds;
            Note("Stress: " + Size + "x" + Size + " map with " + foes + " foes; world generated in " + genMs.ToString("0") + " ms, terrain meshes built in " + meshMs.ToString("0")
                + " ms as " + pieces + " pieces, " + views.Count + " character models built in " + unitsMs.ToString("0") + " ms");

            var cam = Camera.main;
            Vector3 pos0 = cam.transform.position;
            Quaternion rot0 = cam.transform.rotation;
            var tex0 = cam.targetTexture;
            var rt = new RenderTexture(1600, 900, 24, RenderTextureFormat.ARGB32);
            cam.targetTexture = rt;
            Func<string, Vector3, Vector3, double> look = (name, from, at) =>
            {
                cam.transform.position = from + root.position;
                cam.transform.LookAt(at + root.position);
                return Measure("stress render, " + name, 10, () => cam.Render());
            };
            double corner = look("corner, play distance", new Vector3(6, 11, -6), new Vector3(9, 1.5f, 9));
            double centre = look("centre, play distance", new Vector3(48, 11, 34), new Vector3(48, 1.5f, 48));
            double whole = look("whole map from above", new Vector3(48, 80, 20), new Vector3(48, 0, 48));
            foreach (var v in views) v.root.gameObject.SetActive(false);
            double bare = look("centre, characters hidden", new Vector3(48, 11, 34), new Vector3(48, 1.5f, 48));
            Call(gc, "SetFog", fogWas);
            cam.targetTexture = tex0;
            cam.transform.position = pos0;
            cam.transform.rotation = rot0;
            rt.Release();
            foreach (var v in views) v.Dispose();
            UnityEngine.Object.Destroy(root.gameObject);

            // 規則：開戰，然後整整一輪（三位俠客都按結束回合），看要算多久、畫面要等多久
            sw.Restart();
            b.Start();
            double startMs = sw.Elapsed.TotalMilliseconds;
            b.Drain();
            b.dormantTurns = 0;
            int r0 = b.round, guard = 0;
            sw.Restart();
            while (b.over == 0 && b.round == r0 && guard++ < 10) b.EndTurn();
            double roundMs = sw.Elapsed.TotalMilliseconds;
            int waitMs = 0, turns = 0;
            foreach (var e in b.Drain())
            {
                if (e.type == EvType.Wait) waitMs += e.n;
                if (e.type == EvType.TurnStart && e.a.team == 1) turns++;
            }
            int asleep = b.dormantTurns;
            Note("Stress round: computed in " + roundMs.ToString("0.0") + " ms (battle start " + startMs.ToString("0.0") + " ms); of " + foes + " foes " + asleep + " were skipped as far-away and idle, " + turns
                + " took a turn; the player waits " + (waitMs / 1000f).ToString("0.0") + " s for foes instead of " + (foes * 0.55f).ToString("0.0") + " s");
            string summary = "Bench stress " + Size + "x" + Size + "/" + foes + " foes: gen " + genMs.ToString("0") + " ms, mesh " + meshMs.ToString("0") + " ms in " + pieces + " pieces, models " + unitsMs.ToString("0")
                + " ms, round " + roundMs.ToString("0.0") + " ms, skipped " + asleep + ", wait " + (waitMs / 1000f).ToString("0.0") + " s";
            benchOut.AppendLine(summary);
            File.WriteAllText(Path.Combine(outDir, "bench.txt"), benchOut.ToString(), Encoding.UTF8);
            if (pieces < 40) problems.Add("stress: the terrain should be split into many pieces so off-screen parts are culled (got " + pieces + ")");
            if (asleep < foes / 2) problems.Add("stress: far-away idle foes should be skipped (only " + asleep + " of " + foes + ")");
            if (waitMs > foes * 550 / 3) problems.Add("stress: the player still waits " + waitMs + " ms for unseen foes");
            if (whole < centre * 0.5) Note("Stress note: the whole-map view was not slower than the close view (" + whole.ToString("0.0") + " vs " + centre.ToString("0.0") + " ms)");
            Note("Stress render summary: corner " + corner.ToString("0.0") + " ms, centre " + centre.ToString("0.0") + " ms, whole map " + whole.ToString("0.0") + " ms, centre without characters " + bare.ToString("0.0") + " ms");
        }

        /// <summary>量測規則層與畫面層的熱點。數字寫進 result.txt 與 bench.txt，方便改動前後比較。</summary>
        static void Bench(object gc, Battle battle)
        {
            benchOut.Length = 0;
            var w = battle.world;
            var u = battle.active;
            var views = (List<UnitView>)Get(gc, "views");

            // 畫面上有多少個要畫的物件
            int total = UnityEngine.Object.FindObjectsByType<Renderer>(FindObjectsSortMode.None).Length, onUnits = 0;
            foreach (var v in views) onUnits += v.root.GetComponentsInChildren<MeshRenderer>(true).Length;
            string who = "Bench active unit: " + u.name + " (jump " + u.Jump + ", move left " + u.moveLeft + ", reach " + battle.pf.reach.Count + " cells)";
            benchOut.AppendLine(who); Note(who);
            string head = "Bench renderers: " + total + " in the scene, " + onUnits + " on the " + views.Count + " characters (" + (onUnits / (float)views.Count).ToString("0.0") + " each)";
            benchOut.AppendLine(head); Note(head);

            // 畫一幀要多久（含剔除與送出繪製指令；陰影也算在內）
            var cam = Camera.main;
            var rt = new RenderTexture(1600, 900, 24, RenderTextureFormat.ARGB32);
            cam.targetTexture = rt;
            Measure("render one frame 1600x900", 40, () => cam.Render());
            // 一幀的時間花在哪：關掉陰影、藏起角色各量一次
            var q0 = QualitySettings.shadows;
            QualitySettings.shadows = ShadowQuality.Disable;
            Measure("render, shadows off", 40, () => cam.Render());
            QualitySettings.shadows = q0;
            {
                // 三段畫質各要多久（量完還原）
                int q1 = (int)Get(gc, "quality");
                for (int level = 0; level <= 2; level++)
                {
                    Call(gc, "SetQuality", level);
                    for (int k = 0; k < 4; k++) cam.Render(); // 換設定後頭幾幀要重建陰影貼圖，不算
                    Measure("render, quality " + level, 40, () => cam.Render());
                }
                string picked = "Bench default quality on this machine: " + q1 + " (0 = no real-time shadows)";
                benchOut.AppendLine(picked); Note(picked);
                Call(gc, "SetQuality", q1);
            }
            foreach (var v in views) v.root.gameObject.SetActive(false);
            Measure("render, characters hidden", 40, () => cam.Render());
            foreach (var v in views) v.root.gameObject.SetActive(!v.dead);
            Call(gc, "UpdateFog");
            string qs = "Bench quality: shadow cascades " + QualitySettings.shadowCascades + ", distance " + QualitySettings.shadowDistance + ", resolution " + QualitySettings.shadowResolution
                + ", AA " + QualitySettings.antiAliasing + ", pixel lights " + QualitySettings.pixelLightCount + ", gpu " + SystemInfo.graphicsDeviceName;
            benchOut.AppendLine(qs); Note(qs);
            int mergedParts = 0;
            foreach (var v in views) mergedParts += v.MergedCount;
            string mg = "Bench merged character parts: " + mergedParts;
            benchOut.AppendLine(mg); Note(mg);
            cam.targetTexture = null;
            rt.Release();
            string stats = "Bench last frame: batches " + UnityEditor.UnityStats.batches + ", draw calls " + UnityEditor.UnityStats.drawCalls + ", set-pass " + UnityEditor.UnityStats.setPassCalls
                + ", shadow casters " + UnityEditor.UnityStats.shadowCasters + ", tris " + UnityEditor.UnityStats.triangles;
            benchOut.AppendLine(stats); Note(stats);

            // 畫面層：每走一步、每次游標移動會做的事
            Measure("view UpdateFog", 200, () => Call(gc, "UpdateFog"));
            int far = w.Idx(18, 14, w.TopStand(18, 14));
            Set(gc, "hover", far);
            Measure("view RedrawMarkers (far hover)", 100, () => Call(gc, "RedrawMarkers"));
            Measure("view UpdateTip (far hover)", 200, () => Call(gc, "UpdateTip"));
            int nearCell = battle.pf.reach.Count > 0 ? battle.pf.reach[battle.pf.reach.Count / 2] : far;
            Set(gc, "hover", nearCell);
            Measure("view RedrawMarkers (near hover)", 200, () => Call(gc, "RedrawMarkers"));
            Measure("view UpdateTip (near hover)", 200, () => Call(gc, "UpdateTip"));
            Measure("view Refresh", 100, () => Call(gc, "Refresh"));
            Set(gc, "hover", -1);
            Call(gc, "Refresh");
            ((Hud)Get(gc, "hud")).HideTip();

            // 建一個角色模型要多久（換裝、創角時每改一次就重建）
            var holder = new GameObject("BenchHolder").transform;
            Measure("build one character model", 20, () => { var v = new UnitView(battle.units[0], w, holder); v.Dispose(); });
            UnityEngine.Object.Destroy(holder.gameObject);

            // 規則層（固定用沈青嵐量，才不會因為誰先攻而每次不同）
            var h0 = battle.units[0];
            Measure("rules Flood (move 6, jump 2)", 2000, () => battle.pf.Flood(battle.CellOf(h0), 6, h0.Jump, h0.team, battle.units));
            Measure("rules Flood (budget 120)", 300, () => battle.pf.Flood(battle.CellOf(h0), 120, h0.Jump, h0.team, battle.units));
            battle.ComputeReach(u);
            Measure("rules Observe", 2000, () => battle.Observe());
            Measure("rules UpdateVision", 1000, () => battle.UpdateVision());
            var foe = battle.units[6];
            Measure("rules CoverBonus", 20000, () => battle.CoverBonus(Db.Bow, foe.x, foe.y, foe.z, u.x, u.y, u.z));
            battle.Drain();
            Measure("rules whole auto battle", 5, () =>
            {
                var b2 = Scenario.Create();
                b2.autoHeroes = true; b2.maxRounds = 80;
                b2.Start();
                b2.Drain();
            });
            File.WriteAllText(Path.Combine(outDir, "bench.txt"), benchOut.ToString(), Encoding.UTF8);
        }

        // ───────── 裝備與道具的模型 ─────────

        static void Wear(Battle b, Unit u, params Gear[] set)
        {
            foreach (var g in set) b.Equip(u, g.slot == Slot.Charm1 && u.gear[(int)Slot.Charm1] != null ? Slot.Charm2 : g.slot, g);
        }

        /// <summary>讓一位俠客換上幾套不同的裝備各拍一張，確認每件穿上身都有模型；拍完換回原樣。</summary>
        static void GearPortraits(object gc, Battle b, Unit hero)
        {
            var original = (Gear[])hero.gear.Clone();
            var sets = new[]
            {
                new[] { Gears.Halberd, Gears.Helmet, Gears.Plate, Gears.Tassets, Gears.IronBoots, Gears.Vambraces, Gears.Mirror },
                new[] { Gears.SoftSword, Gears.RattanShield, Gears.Hood, Gears.NightSuit, Gears.Trousers, Gears.SwiftBoots, Gears.Cloak, Gears.Satchel, Gears.Jade },
                new[] { Gears.NineWhip, Gears.Chain, Gears.Greaves, Gears.Wraps, Gears.Sash, Gears.CloudBoots, Gears.Tally, Gears.Quiver },
                new[] { Gears.MeteorHammer, Gears.IronShield, Gears.Leather, Gears.Greaves },
                new[] { Gears.WolfClub, Gears.Robe }, new[] { Gears.DarkIron }, new[] { Gears.SerpentSpear }, new[] { Gears.CosmosFan }, new[] { Gears.SleeveBolt }, new[] { Gears.JudgeBrush },
            };
            string[] names = { "E1-plate-halberd", "E2-night-softsword-shield", "E3-chain-whip", "E4-meteor-ironshield", "E5-wolfclub", "E6-darkiron", "E7-serpentspear", "E8-cosmosfan", "E9-sleevebolt", "E10-judgebrush" };
            // 測試要用到、但行李裡沒有的，先放進去，拍完再拿走
            var lent = new List<Gear>();
            foreach (var set in sets)
                foreach (var g in set)
                    if (!b.stash.Contains(g) && Array.IndexOf(hero.gear, g) < 0 && !lent.Contains(g)) { b.stash.Add(g); lent.Add(g); }
            for (int k = 0; k < sets.Length; k++)
            {
                // 先全部卸下，再穿上這一套
                for (int i = 0; i < hero.gear.Length; i++) if (hero.gear[i] != null) b.Equip(hero, (Slot)i, null);
                Wear(b, hero, sets[k]);
                foreach (var g in sets[k])
                    if (Array.IndexOf(hero.gear, g) < 0 && !(g.slot == Slot.OffHand && hero.Weapon != null && hero.Weapon.twoHanded)) problems.Add("gear portrait: could not equip " + g.name);
                Call(gc, "RebuildView", hero);
                int renderers = ViewOf(gc, hero).root.GetComponentsInChildren<MeshRenderer>().Length;
                Note("Gear portrait " + names[k] + ": " + renderers + " parts");
                Portrait(gc, hero, names[k], false);
            }
            for (int i = 0; i < hero.gear.Length; i++) if (hero.gear[i] != null) b.Equip(hero, (Slot)i, null);
            for (int i = 0; i < original.Length; i++) if (original[i] != null) b.Equip(hero, (Slot)i, original[i]);
            for (int i = 0; i < original.Length; i++) if (hero.gear[i] != original[i]) problems.Add("gear portrait: slot " + i + " was not restored");
            foreach (var g in lent) b.stash.Remove(g);
            b.Drain();
            Call(gc, "RebuildView", hero);
        }

        /// <summary>把所有裝備與道具的圖示排成一張總表，方便一眼看完每個模型。</summary>
        static void IconSheet()
        {
            var texes = new List<Texture2D>();
            var labels = new List<string>();
            foreach (var g in Gears.All) { texes.Add(Icons.Of(g)); labels.Add(g.name); }
            foreach (var it in new[] { Item.Salve, Item.QiPill, Item.Antidote, Item.Lime, Item.SmokeBomb, Item.Thunder, Item.Caltrops, Item.Venom, Item.Grapnel }) { texes.Add(Icons.Of(it)); labels.Add(it.name); }

            const int cols = 10, cell = 104;
            int rows = (texes.Count + cols - 1) / cols;
            var sheet = new Texture2D(cols * cell, rows * cell, TextureFormat.RGB24, false);
            var bg = new Color32(38, 32, 26, 255);
            var fill = new Color32[cols * cell * rows * cell];
            for (int i = 0; i < fill.Length; i++) fill[i] = bg;
            sheet.SetPixels32(fill);
            int blank = 0, missing = 0;
            var order = new StringBuilder();
            for (int k = 0; k < texes.Count; k++)
            {
                order.Append(k % cols == 0 ? "\n  " : "、").Append(labels[k]);
                var t = texes[k];
                if (t == null) { missing++; problems.Add("no icon for " + labels[k]); continue; }
                var px = t.GetPixels32();
                int solid = 0;
                int ox = (k % cols) * cell + 4, oy = (rows - 1 - k / cols) * cell + 4;
                for (int y = 0; y < t.height; y++)
                    for (int x = 0; x < t.width; x++)
                    {
                        var c = px[x + y * t.width];
                        if (c.a < 128) continue;
                        solid++;
                        sheet.SetPixel(ox + x, oy + y, c);
                    }
                if (solid < 60) { blank++; problems.Add("icon for " + labels[k] + " is empty (" + solid + " px)"); }
            }
            sheet.Apply();
            File.WriteAllBytes(Path.Combine(outDir, "A1-icons.png"), sheet.EncodeToPNG());
            UnityEngine.Object.DestroyImmediate(sheet);
            Note("Icon sheet: " + texes.Count + " icons (" + Gears.All.Count + " gear + 9 items), missing " + missing + ", blank " + blank + "; order left to right, top to bottom:" + order);
        }

        // ───────── 名器特效、新道具與新狀態 ─────────

        static void ExpectF(bool cond, string what) { if (!cond) problems.Add("fx scenario: " + what); }

        // 換上兵器（戰鬥中換要用掉隨手互動，測試時每次補回）
        static void Arm(Battle b, Unit u, Gear g)
        {
            u.freeLeft = true;
            if (u.Weapon != g && !b.stash.Contains(g)) b.stash.Add(g); // 有些名器平常在兵器架上，測試直接借來
            if (u.Weapon != g) b.Equip(u, Slot.MainHand, g);
        }

        // 反覆用基本攻擊打 t，直到 done() 成立或打了 max 次；每次先把目標補滿血
        static int Until(Battle b, Unit u, Unit t, int max, Func<bool> done)
        {
            int n = 0;
            while (n < max && !done())
            {
                n++;
                t.hp = t.maxHp = 300;
                u.actionLeft = true;
                b.UseSkill(u, u.skills[0], t, -1);
            }
            return n;
        }

        static float MeanDie(Battle b, Skill sk, int n)
        {
            var m = typeof(Battle).GetMethod("RollDamage", Any);
            long sum = 0;
            for (int i = 0; i < n; i++) sum += (int)m.Invoke(b, new object[] { sk, 1 });
            return sum / (float)n;
        }

        static void FxScenarios()
        {
            var log = new StringBuilder();
            var b = Scenario.Create();
            var w = b.world;
            b.Start();
            Unit sword = b.units[0], brawler = b.units[1], knife = b.units[2], f1 = b.units[3], f2 = b.units[4], archer = b.units[6];

            int px = -1, py = -1, pz = -1;
            for (int y = 0; y < w.D && px < 0; y++)
                for (int x = 0; x < w.W; x++)
                {
                    int z;
                    if (FlatPatch(b, x, y, 3, 5, out z)) { px = x; py = y; pz = z; break; }
                }
            if (px < 0) { problems.Add("fx scenario: no flat patch to test on"); return; }
            Func<int, int, int> at = (dx, dy) => w.Idx(px + dx, py + dy, pz);

            // ── 名器 ──
            Teleport(b, sword, at(1, 0));
            Teleport(b, f1, at(1, 1));
            sword.stealth = -99; b.Observe();

            Arm(b, sword, Gears.SoftSword);
            int softReach = sword.skills[0].reach;
            f1.tangle = 0;
            Until(b, sword, f1, 80, () => f1.tangle > 0);
            bool tangled = f1.tangle == 2 && b.AdvReasons(f1, f1.skills[0], f1.x, f1.y, f1.z, sword).Contains("被纏住");
            f1.tangle = 0;

            Arm(b, sword, Gears.Halberd);
            Teleport(b, f1, at(1, 2));
            Until(b, sword, f1, 80, () => b.CellOf(f1) != at(1, 2));
            bool hooked = b.CellOf(f1) == at(1, 1) && w.occ[at(1, 2)] < 0 && w.occ[at(1, 1)] == f1.id;

            Arm(b, sword, Gears.WolfClub);
            f1.bleed = 0;
            Until(b, sword, f1, 80, () => f1.bleed > 0);
            int hpB = f1.hp;
            bool bleeding = f1.bleed == 3;
            Call(b, "TickWounds", f1);
            bool bled = bleeding && f1.hp < hpB && f1.bleed == 2;
            f1.bleed = 0;

            Arm(b, sword, Gears.JudgeBrush);
            f1.stun = false;
            int sealTries = Until(b, sword, f1, 200, () => f1.stun);
            bool sealedUp = f1.stun;
            f1.stun = false;

            Arm(b, sword, Gears.DarkIron);
            float heavyMean = MeanDie(b, sword.skills[0], 4000);
            Arm(b, sword, Gears.LongSword);
            float plainMean = MeanDie(b, sword.skills[0], 4000);

            // 遠程的名器：站開一點
            Teleport(b, f1, at(1, 3));
            b.Observe();
            Arm(b, sword, Gears.SleeveBolt);
            var bolt = sword.skills[0];
            f1.poison = 0;
            Until(b, sword, f1, 120, () => f1.poison > 0);
            bool poisoned = f1.poison == 3;
            int hpP = f1.hp;
            Call(b, "TickWounds", f1);
            bool poisonHurts = poisoned && f1.hp < hpP;
            f1.poison = 0;

            Arm(b, sword, Gears.TideFlute);
            var flute = sword.skills[0];
            f1.fright = 0;
            Until(b, sword, f1, 200, () => f1.fright > 0);
            bool dazed = f1.fright == 2;
            f1.fright = 0;

            Arm(b, sword, Gears.BoneNeedles);
            f1.stun = false;
            b.Drain();
            bool critSeen = false, stunOnCrit = false, stunWithoutCrit = false;
            for (int i = 0; i < 600 && !critSeen; i++)
            {
                f1.hp = f1.maxHp = 300; f1.stun = false;
                sword.actionLeft = true;
                b.UseSkill(sword, sword.skills[0], f1, -1);
                bool crit = false;
                foreach (var e in b.Drain()) if (e.type == EvType.Attack && e.flag) crit = true;
                if (crit) { critSeen = true; stunOnCrit = f1.stun; }
                else if (f1.stun) stunWithoutCrit = true;
            }
            f1.stun = false;

            // 乾坤扇：弓手射過來時自動撥擋一次
            Arm(b, sword, Gears.CosmosFan);
            archer.knownCell = b.CellOf(archer);
            Teleport(b, archer, at(1, 4));
            Teleport(b, f1, at(0, 4));
            sword.reactionLeft = true;
            b.Drain();
            Call(b, "Attack", archer, archer.skills[0], sword);
            var sbD = new StringBuilder(); Dump(b, sbD);
            bool deflected = sbD.ToString().Contains("撥擋") && !sword.reactionLeft;
            Call(b, "Attack", archer, archer.skills[0], sword);
            var sbD2 = new StringBuilder(); Dump(b, sbD2);
            bool onlyOnce = !sbD2.ToString().Contains("撥擋");
            log.Append(sbD).Append(sbD2);

            Note("Fx scenario named weapons: soft sword reach " + softReach + " tangles " + tangled + "; halberd hooks a foe 2 cells away to the front " + hooked
                + "; wolf club bleeds for 3 turns " + bled + "; judge's brush seals " + sealedUp + " (after " + sealTries + " hits or misses)"
                + "; dark iron sword mean die " + heavyMean.ToString("0.00") + " vs plain sword " + plainMean.ToString("0.00")
                + "; sleeve bolt range " + bolt.range + " one-handed " + !Gears.SleeveBolt.twoHanded + " poisons " + poisonHurts
                + "; tide flute is ranged " + (!flute.melee && flute.range == 4) + " dazes " + dazed
                + "; bone needles stun on a crit " + stunOnCrit + " (crit seen " + critSeen + "), never otherwise " + !stunWithoutCrit
                + "; cosmos fan deflects one shot a round " + (deflected && onlyOnce));
            ExpectF(softReach == 2 && tangled, "the soft sword should reach 2 cells and tangle its target");
            ExpectF(hooked, "the halberd should hook a target 2 cells away to the adjacent cell");
            ExpectF(bled, "the wolf-tooth club should cause 3 turns of bleeding that hurts at turn start");
            ExpectF(sealedUp, "the judge's brush should be able to seal a target");
            ExpectF(heavyMean > 6.05f && heavyMean < 6.55f && plainMean > 4.3f && plainMean < 4.7f, "the dark iron sword should reroll 1s and 2s (mean about 6.3 on a d10)");
            ExpectF(bolt.range == 5 && !bolt.melee && poisonHurts, "the sleeve bolt should be a short one-handed ranged weapon that poisons");
            ExpectF(!flute.melee && flute.range == 4 && dazed, "the tide flute should attack at range 4 and frighten");
            ExpectF(critSeen && stunOnCrit && !stunWithoutCrit, "bone needles should stun on a crit and only on a crit");
            ExpectF(deflected && onlyOnce, "the cosmos fan should deflect one ranged attack per round");
            int plain = 0, named = 0;
            foreach (var g in Gears.All) if (g.IsWeapon) { if (g.Named) named++; else plain++; }
            Note("Fx scenario catalogue: " + plain + " plain weapons without effects, " + named + " named weapons with one each");
            ExpectF(named == 9 && plain >= 20 && Gears.LongSword.fx == GearFx.None, "plain weapons should have no effect; 9 named weapons should");

            // ── 道具 ──
            b = Scenario.Create(); w = b.world; b.Start();
            sword = b.units[0]; brawler = b.units[1]; knife = b.units[2]; f1 = b.units[3]; f2 = b.units[4];
            px = -1;
            for (int y = 0; y < w.D && px < 0; y++)
                for (int x = 0; x < w.W; x++)
                {
                    int z;
                    if (FlatPatch(b, x, y, 3, 5, out z)) { px = x; py = y; pz = z; break; }
                }
            if (px < 0) { problems.Add("fx scenario: no flat patch for the item tests"); return; }
            at = (dx, dy) => w.Idx(px + dx, py + dy, pz);
            Teleport(b, knife, at(1, 0));
            Teleport(b, sword, at(0, 0));
            Teleport(b, brawler, at(2, 0));
            Teleport(b, f1, at(1, 3));
            Teleport(b, f2, at(2, 4));
            knife.stealth = sword.stealth = brawler.stealth = -99; b.Observe();

            // 石灰粉
            b.Give(knife, Item.Lime, 40);
            f1.blind = 0;
            int limeTries = 0;
            while (f1.blind == 0 && limeTries++ < 40) { knife.actionLeft = knife.bonusLeft = true; b.UseItem(knife, Item.Lime, f1); }
            bool blinded = f1.blind == 2 && b.AdvReasons(f1, f1.skills[0], f1.x, f1.y, f1.z, knife).Contains("目盲（劣勢）")
                && b.AdvReasons(knife, knife.skills[0], knife.x, knife.y, knife.z, f1).Contains("目標目盲（優勢）");
            bool limeFar = b.WhyNotUse(knife, Item.Lime, f2) != null; // f2 在 4 格外
            f1.blind = 0;

            // 淬毒藥
            knife.bonusLeft = true;
            bool venomOn = b.UseItem(knife, Item.Venom, null) && knife.venom && b.WhyNotUse(knife, Item.Venom, null) != null;
            Until(b, knife, f1, 80, () => !knife.venom);
            bool venomSpent = !knife.venom;
            // 解毒丹
            b.Give(sword, Item.Antidote);
            bool cureRefused = b.WhyNotUse(sword, Item.Antidote, null) != null;
            sword.poison = 3; sword.actionLeft = true;
            bool cured = b.UseItem(sword, Item.Antidote, null) && sword.poison == 0;

            // 霹靂彈：炸 f1 與 f2 之間，兩人都在 3×3 內
            f1.hp = f1.maxHp = 200; f2.hp = f2.maxHp = 200;
            Teleport(b, f2, at(2, 3));
            b.Forget(brawler);
            brawler.actionLeft = true;
            int hpS = sword.hp;
            bool boom = b.UseItem(brawler, Item.Thunder, null, at(1, 4));
            bool bombHit = boom && f1.hp < 200 && f2.hp < 200 && sword.hp == hpS && brawler.knownCell >= 0;

            // 鐵蒺藜：撒在身邊，敵人踏進去就觸發
            sword.actionLeft = true;
            bool farRefused = b.WhyNotUse(sword, Item.Caltrops, null, at(0, 2)) != null;
            bool laid = b.UseItem(sword, Item.Caltrops, null, at(0, 1));
            Prop spikes = b.PropAt(at(0, 1));
            Teleport(b, f2, at(0, 2));
            f2.moveLeft = 5; f2.hp = f2.maxHp = 200;
            b.ComputeReach(f2);
            bool stepped = laid && spikes != null && spikes.kind == PropKind.Caltrops && b.Move(f2, at(0, 1)) && spikes.gone && b.CellOf(f2) == at(0, 1);
            bool spikeOutcome = f2.hp == 200 ? f2.moveLeft > 0 : f2.moveLeft == 0; // 豁免成功沒事；失敗受傷且走不動

            // 飛爪
            sword.actionLeft = true;
            bool nearRefused = b.WhyNotUse(sword, Item.Grapnel, null, at(1, 1)) != null;
            int from = b.CellOf(sword);
            bool swung = b.UseItem(sword, Item.Grapnel, null, at(1, 2)) && b.CellOf(sword) == at(1, 2) && w.occ[from] < 0 && w.occ[at(1, 2)] == sword.id && !sword.actionLeft;
            Dump(b, log);

            Note("Fx scenario items: lime blinds " + blinded + " (after " + limeTries + " throws), out of range refused " + limeFar + "; venom applied " + venomOn + " and spent on the next hit " + venomSpent
                + "; antidote refused when healthy " + cureRefused + " cures " + cured + "; thunder bomb hits both foes, spares the hero outside and reveals the thrower " + bombHit
                + "; caltrops must be adjacent " + farRefused + ", triggered by a foe " + stepped + ", outcome consistent " + spikeOutcome
                + "; grapnel refuses 1 cell " + nearRefused + " and swings 2+ cells " + swung);
            ExpectF(blinded && limeFar, "lime should blind a foe within 3 cells (attack disadvantage, attacked with advantage)");
            ExpectF(venomOn && venomSpent, "venom should coat the weapon and be spent on the next hit");
            ExpectF(cureRefused && cured, "the antidote should cure poison and be refused when not poisoned");
            ExpectF(bombHit, "the thunder bomb should damage everyone in the 3×3 area and reveal the thrower");
            ExpectF(farRefused && stepped && spikeOutcome, "caltrops should be laid next to the user and trigger when a foe steps in");
            ExpectF(nearRefused && swung, "the grapnel should swing the user to a visible cell 2 to 5 cells away");

            // 煙霧彈：擋住視線，下一輪結束後散去
            b = Scenario.Create(); w = b.world; b.Start();
            knife = b.units[2];
            px = -1;
            for (int y = 0; y < w.D && px < 0; y++)
                for (int x = 0; x < w.W; x++)
                {
                    int z;
                    if (FlatPatch(b, x, y, 3, 5, out z)) { px = x; py = y; pz = z; break; }
                }
            if (px >= 0)
            {
                Teleport(b, knife, w.Idx(px + 1, py, pz));
                bool before = VoxelRay.Los(w, px + 1, py, pz, px + 1, py + 4, pz);
                knife.actionLeft = knife.bonusLeft = true;
                int r0 = b.round;
                bool thrown = b.UseItem(knife, Item.SmokeBomb, null, w.Idx(px + 1, py + 2, pz));
                bool blocked = !VoxelRay.Los(w, px + 1, py, pz, px + 1, py + 4, pz);
                bool inside = !VoxelRay.Los(w, px + 1, py + 2, pz, px + 1, py + 4, pz); // 站在煙裡也看不出去
                bool besideOk = VoxelRay.Los(w, px + 1, py, pz, px, py, pz);            // 煙外的近處不受影響
                int clouds = b.SmokeCount;
                int guard = 0;
                while (b.over == 0 && b.round <= r0 + 2 && guard++ < 60) b.EndTurn();
                bool cleared = b.SmokeCount == 0 && VoxelRay.Los(w, px + 1, py, pz, px + 1, py + 4, pz);
                Dump(b, log);
                Note("Fx scenario smoke: line of sight " + before + " → blocked " + blocked + ", blind from inside " + inside + ", clear beside it " + besideOk + ", clouds " + clouds
                    + ", gone two rounds later " + cleared + " (round " + r0 + " → " + b.round + ")");
                ExpectF(before && thrown && blocked && inside && besideOk && clouds == 1, "a smoke bomb should block line of sight through and out of the cloud");
                ExpectF(cleared || b.over != 0, "smoke should clear after the next round");
            }
            // ── 掉落物 ──
            b = Scenario.Create(); w = b.world; b.Start();
            {
                Unit hero = b.units[0], foe = b.units[3], chief = b.units[8], other = b.units[4];
                // 身無長物的人倒下不會留下東西
                other.bag.Clear(); other.silver = 0;
                for (int k = 0; k < other.gear.Length; k++) other.gear[k] = null;
                int oc = b.CellOf(other);
                Call(b, "Damage", other, 999, false);
                bool none = b.PropAt(oc) == null;
                int fc = b.CellOf(foe);
                Gear blade = foe.Weapon;
                int purse = foe.silver, silver0 = b.silver;
                Call(b, "Damage", foe, 999, false);
                Prop loot = b.PropAt(fc);
                bool dropped = loot != null && loot.kind == PropKind.Loot && loot.item != null && !w.blocked[fc]
                    && loot.gears.Contains(blade) && loot.silver == purse && purse > 0 && foe.bag.Count == 0;
                int side = dropped ? Orth(b, fc) : -1;
                bool picked = false, remote = false;
                if (side >= 0)
                {
                    int had = b.BagCount(hero, loot.item);
                    remote = b.WhyNot(hero, loot) != null;       // 離得遠不能撿
                    Teleport(b, hero, side);
                    hero.moveLeft = 6;
                    b.ComputeReach(hero);
                    picked = b.Move(hero, fc) && loot.gone && b.BagCount(hero, loot.item) == had + 1 && b.PropAt(fc) == null
                        && b.stash.Contains(blade) && b.silver == silver0 + purse;
                }
                int bc = b.CellOf(chief);
                Call(b, "Damage", chief, 999, false);
                Prop big = b.PropAt(bc);
                bool bossDrop = big != null && big.item == Item.Thunder;
                Dump(b, log);
                Note("Fx scenario loot: nothing from an empty-handed foe " + none + ", a fallen bandit leaves his items, gear and silver " + dropped + (dropped ? " (" + loot.item.name + ")" : "")
                    + ", cannot be taken from afar " + remote + ", picked up by walking onto it " + picked + ", the boss always drops a thunder bomb " + bossDrop);
                ExpectF(none && dropped && remote && picked, "fallen bandits should drop loot that a hero picks up by walking onto it");
                ExpectF(bossDrop, "the boss should always drop his item");
            }
            File.WriteAllText(Path.Combine(outDir, "fx-scenarios.txt"), log.ToString(), Encoding.UTF8);
        }

        /// <summary>只畫 3D 場景的高解析截圖（不含介面），用來檢查模型、光影與霧。</summary>
        static void ShotWorld(string name, int w, int h)
        {
            var cam = Camera.main;
            var canvas = UnityEngine.Object.FindFirstObjectByType<Canvas>();
            canvas.enabled = false;
            var rt = new RenderTexture(w, h, 24, RenderTextureFormat.ARGB32) { antiAliasing = 4 };
            cam.targetTexture = rt;
            cam.Render();
            RenderTexture.active = rt;
            var tex = new Texture2D(w, h, TextureFormat.RGB24, false);
            tex.ReadPixels(new Rect(0, 0, w, h), 0, 0);
            tex.Apply();
            RenderTexture.active = null;
            cam.targetTexture = null;
            canvas.enabled = true;
            File.WriteAllBytes(Path.Combine(outDir, name + ".png"), tex.EncodeToPNG());
            UnityEngine.Object.DestroyImmediate(tex);
            rt.Release();
            Note("shot " + name);
        }

        /// <summary>把幾個角色擺成走路、出招、受擊的姿勢各拍一張，檢查關節動作。</summary>
        static void PoseShots(object gc, Battle battle)
        {
            var views = (System.Collections.Generic.List<UnitView>)Get(gc, "views");
            foreach (var v in views)
            {
                string n = v.unit.name;
                if (n == "沈青嵐") { v.PoseAttack(0.36f, true); ShotClose("P-劍客-高舉", v.root); v.PoseAttack(0.58f, true); ShotClose("P-劍客-揮下", v.root); }
                else if (n == "石破山") { v.PoseWalk(1.35f); ShotClose("P-力士-走路", v.root); }
                else if (n == "唐小蝶") { v.PoseHurt(1f); ShotClose("P-暗器-受擊", v.root); }
                else if (n == "弓手甲") { v.PoseAttack(0.5f, false); ShotClose("P-弓手-引弓", v.root); }
                else if (n == "厲無咎") { v.PoseWalk(4.5f); ShotClose("P-寨主-走路", v.root); }
                else continue;
                v.PoseIdle();
            }
        }

        static UnitView ViewOf(object gc, Unit u)
        {
            return ((System.Collections.Generic.List<UnitView>)Get(gc, "views"))[u.id];
        }

        static void Portrait(object gc, Unit u, string name, bool face)
        {
            var t = ViewOf(gc, u).root;
            if (face) ShotScenic(name, t.position + Vector3.up * 0.93f + t.forward * 0.78f + t.right * 0.20f, t.position + Vector3.up * 0.88f);
            else ShotScenic(name, t.position + Vector3.up * 0.85f + t.forward * 2.3f + t.right * 0.8f, t.position + Vector3.up * 0.55f);
        }

        /// <summary>創角畫面、五官調整、男女體態、全部預設造型，逐一拍照。</summary>
        static void CreatorShots(object gc, Battle battle)
        {
            var creator = Get(gc, "creator");
            Shot("0a-creator-body");
            Call(creator, "SelectTab", 1); Shot("0b-creator-eyes");
            Call(creator, "SelectTab", 4); Shot("0c-creator-outfit");
            Call(creator, "SelectTab", 0);

            var hero = battle.units[0];
            Look original = hero.look;

            // 五官：同一個人改三種臉
            hero.look = Looks.Swordsman.Clone(); hero.look.headwear = Headwear.None;
            Call(gc, "RebuildView", hero); Portrait(gc, hero, "F1-face-default", true);

            var l = hero.look;
            l.eyes = EyeStyle.Big; l.eyeSize = 1.4f; l.eyeSpacing = 0.6f; l.brow = Brow.Calm; l.browHeight = 0.6f;
            l.nose = NoseStyle.Small; l.mouth = MouthStyle.Smile; l.mouthSize = 1.3f; l.faceLength = 0.9f; l.faceWidth = 1.1f;
            Call(gc, "RebuildView", hero); Portrait(gc, hero, "F2-face-big-eyes-smile", true);

            l.eyes = EyeStyle.Narrow; l.eyeSize = 0.9f; l.eyeSpacing = -0.6f; l.eyeHeight = 0.5f; l.brow = Brow.Fierce; l.browSize = 1.5f; l.browHeight = -0.3f;
            l.nose = NoseStyle.Wide; l.noseSize = 1.4f; l.mouth = MouthStyle.Frown; l.mouthHeight = -0.6f; l.faceLength = 1.18f; l.faceWidth = 0.9f;
            l.beard = Beard.LongBeard; l.hairColor = 0xE6E6E0; l.hair = HairStyle.Topknot;
            Call(gc, "RebuildView", hero); Portrait(gc, hero, "F3-face-narrow-eyes-beard", true);

            // 體態：男女各兩種
            hero.look = Looks.Swordsman.Clone(); hero.look.headwear = Headwear.None; hero.look.outfit = Outfit.ShortJacket; hero.look.sleeve = Sleeve.Narrow;
            Call(gc, "RebuildView", hero); Portrait(gc, hero, "B1-male-standard", false);
            hero.look.Body(BodyType.Burly); hero.look.chest = 1.25f; hero.look.shoulder = 1.3f; hero.look.sleeve = Sleeve.Bare;
            Call(gc, "RebuildView", hero); Portrait(gc, hero, "B2-male-burly", false);
            hero.look = Looks.Swordswoman.Clone(); hero.look.headwear = Headwear.None; hero.look.outfit = Outfit.ShortJacket; hero.look.sleeve = Sleeve.Narrow;
            Call(gc, "RebuildView", hero); Portrait(gc, hero, "B3-female-standard", false);
            hero.look.waist = 0.86f; hero.look.hips = 1.22f; hero.look.legs = 1.12f; hero.look.height = 1.08f; hero.look.outfit = Outfit.Robe; hero.look.sleeve = Sleeve.Wide;
            Call(gc, "RebuildView", hero); Portrait(gc, hero, "B4-female-tall-robe", false);

            hero.look = original;
            Call(gc, "RebuildView", hero);
            Call(creator, "Show", hero.look, 0);

            GearPortraits(gc, battle, hero);
            IconSheet();
            Wardrobe(battle);
            Note("creator shots done");
        }

        /// <summary>衣櫃展示：把全部預設造型排成四個一組的人偶拍照。</summary>
        static void Wardrobe(Battle battle)
        {
            var w = battle.world;
            var parent = new GameObject("Wardrobe").transform;
            for (int group = 0; group * 4 < Looks.All.Length; group++)
            {
                var made = new System.Collections.Generic.List<UnitView>();
                float topY = 0;
                for (int i = 0; i < 4 && group * 4 + i < Looks.All.Length; i++)
                {
                    int k = group * 4 + i, x = 2 + i, y = 22, z = w.TopStand(x, y);
                    var u = new Unit { id = 0, name = Looks.Names[k], team = (k >= 3 && k <= 5) || k == 15 ? 1 : 0, look = Looks.All[k].Clone(), x = x, y = y, z = z, hp = 1, maxHp = 1 };
                    var v = new UnitView(u, w, parent);
                    v.root.rotation = Quaternion.identity; // 面向 +Z，也就是鏡頭
                    made.Add(v);
                    topY += v.root.position.y / 4f;
                }
                ShotScenic("G" + (group + 1) + "-wardrobe", new Vector3(4.0f, topY + 1.35f, 26.3f), new Vector3(4.0f, topY + 0.52f, 22.5f));
                foreach (var v in made) v.Dispose();
            }
            UnityEngine.Object.Destroy(parent.gameObject);
        }

        /// <summary>低角度的風景照：檢查遠山、霧與場景物件的整體氛圍。</summary>
        static void ShotScenic(string name, Vector3 from, Vector3 lookAt)
        {
            var cam = Camera.main;
            var canvas = UnityEngine.Object.FindFirstObjectByType<Canvas>();
            Vector3 p0 = cam.transform.position; Quaternion r0 = cam.transform.rotation;
            cam.transform.position = from;
            cam.transform.LookAt(lookAt);
            canvas.enabled = false;
            var rt = new RenderTexture(1600, 900, 24, RenderTextureFormat.ARGB32) { antiAliasing = 4 };
            cam.targetTexture = rt;
            cam.Render();
            RenderTexture.active = rt;
            var tex = new Texture2D(1600, 900, TextureFormat.RGB24, false);
            tex.ReadPixels(new Rect(0, 0, 1600, 900), 0, 0);
            tex.Apply();
            RenderTexture.active = null;
            cam.targetTexture = null;
            canvas.enabled = true;
            cam.transform.SetPositionAndRotation(p0, r0);
            File.WriteAllBytes(Path.Combine(outDir, name + ".png"), tex.EncodeToPNG());
            UnityEngine.Object.DestroyImmediate(tex);
            rt.Release();
            Note("shot " + name);
        }

        /// <summary>角色特寫：把鏡頭暫時移到模型前方（下一幀鏡頭控制會自動復位）。</summary>
        static void ShotClose(string name, Transform target)
        {
            var cam = Camera.main;
            var canvas = UnityEngine.Object.FindFirstObjectByType<Canvas>();
            Vector3 p0 = cam.transform.position; Quaternion r0 = cam.transform.rotation;
            Vector3 focus = target.position + Vector3.up * 0.6f;
            cam.transform.position = focus + target.forward * 2.0f + target.right * 1.1f + Vector3.up * 0.9f;
            cam.transform.LookAt(focus);
            canvas.enabled = false;
            var rt = new RenderTexture(1000, 800, 24, RenderTextureFormat.ARGB32) { antiAliasing = 4 };
            cam.targetTexture = rt;
            cam.Render();
            RenderTexture.active = rt;
            var tex = new Texture2D(1000, 800, TextureFormat.RGB24, false);
            tex.ReadPixels(new Rect(0, 0, 1000, 800), 0, 0);
            tex.Apply();
            RenderTexture.active = null;
            cam.targetTexture = null;
            canvas.enabled = true;
            cam.transform.SetPositionAndRotation(p0, r0);
            File.WriteAllBytes(Path.Combine(outDir, name + ".png"), tex.EncodeToPNG());
            UnityEngine.Object.DestroyImmediate(tex);
            rt.Release();
            Note("shot " + name);
        }

        /// <summary>掀頂前後，從正上方點涼亭中央，應分別點到屋頂與亭內地面。</summary>
        static void CheckCoverPick(object gc, VoxelWorld w)
        {
            Call(gc, "SetCoverMode", 2); // 全部顯示
            int shown = VoxelRay.PickCell(w, 6.5f, 9.5f, 15.9f, 0, 0, -1);
            Call(gc, "SetCoverMode", 1); // 全部掀開
            int hidden = VoxelRay.PickCell(w, 6.5f, 9.5f, 15.9f, 0, 0, -1);
            Shot("4b-all-cover-hidden");
            Call(gc, "SetCoverMode", 0); // 回自動

            Note("Pick pavilion centre from above: cover shown → z " + (shown < 0 ? -1 : w.Z(shown)) + ", cover hidden → z " + (hidden < 0 ? -1 : w.Z(hidden)));
            if (shown != w.Idx(6, 9, 8)) problems.Add("pick with roof shown should hit roof top (6,9,8)");
            if (hidden != w.Idx(6, 9, 3)) problems.Add("pick with roof hidden should hit pavilion floor (6,9,3)");
            int hiddenCount = 0;
            foreach (bool h in w.coverHidden) if (h) hiddenCount++;
            Note("Auto mode: " + hiddenCount + " structure(s) hidden for the active unit");
        }

        /// <summary>把鏡頭與介面一起畫到貼圖並存成 PNG（批次模式沒有 Game 視窗可截）。</summary>
        static void Shot(string name)
        {
            var cam = Camera.main;
            var canvas = UnityEngine.Object.FindFirstObjectByType<Canvas>();
            int w = Screen.width, h = Screen.height;
            var rt = new RenderTexture(w, h, 24, RenderTextureFormat.ARGB32);
            var prevMode = canvas.renderMode;
            canvas.renderMode = RenderMode.ScreenSpaceCamera;
            canvas.worldCamera = cam;
            canvas.planeDistance = 1;
            Canvas.ForceUpdateCanvases();
            cam.targetTexture = rt;
            cam.Render();
            RenderTexture.active = rt;
            var tex = new Texture2D(w, h, TextureFormat.RGB24, false);
            tex.ReadPixels(new Rect(0, 0, w, h), 0, 0);
            tex.Apply();
            RenderTexture.active = null;
            cam.targetTexture = null;
            canvas.renderMode = prevMode;
            File.WriteAllBytes(Path.Combine(outDir, name + ".png"), tex.EncodeToPNG());
            UnityEngine.Object.DestroyImmediate(tex);
            rt.Release();
            Note("shot " + name);
        }

        static void Finish()
        {
            EditorApplication.update -= Tick;
            SessionState.SetBool(Key, false);
            report.AppendLine();
            report.AppendLine(problems.Count == 0 ? "RESULT: OK, no errors or exceptions" : "RESULT: " + problems.Count + " problem(s)");
            foreach (var p in problems) report.AppendLine("  " + p);
            File.WriteAllText(Path.Combine(outDir, "result.txt"), report.ToString(), Encoding.UTF8);
            if (Application.isBatchMode) EditorApplication.Exit(problems.Count == 0 ? 0 : 1);
            else EditorApplication.ExitPlaymode();
        }
    }
}
