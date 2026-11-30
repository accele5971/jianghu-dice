using System;
using System.Collections.Generic;

namespace Jianghu
{
    /// <summary>
    /// 一張地圖的定義：叫什麼、怎麼建出來、有哪些入口。
    /// 地形與上面的人、物都由 build 產生（目前各張地圖各自一個函式）；入口是別的地圖過來時落腳的地方。
    /// </summary>
    public sealed class MapDef
    {
        public string id, name, blurb = "";
        public bool indoor;            // 室內：一進門就看得到全貌、鏡頭拉近
        public bool listed = true;     // 會不會出現在世界地圖上（室內不列）
        public Func<Battle> build;
        public string arrive = "start"; // 趕路過來時用哪個入口
        public readonly Dictionary<string, int[]> entries = new Dictionary<string, int[]>(); // 入口名稱 → (x, y)

        public MapDef Entry(string name, int x, int y) { entries[name] = new[] { x, y }; return this; }
    }

    /// <summary>所有地圖。id 是空字串的那一張是主地圖（青石谷）。</summary>
    public static class Maps
    {
        public static readonly MapDef Valley = new MapDef { id = "", name = "青石谷", blurb = "山谷、村子與黑風寨的前寨。", build = Scenario.Create }
            .Entry("start", 3, 18).Entry("village", 6, 30).Entry("east-road", 32, 19);
        public static readonly MapDef Camp = new MapDef { id = "camp", name = "黑風後寨", blurb = "山道盡頭的後寨，柵牆圍著聚義廳。", build = Scenario.Camp, arrive = "gate" }
            .Entry("gate", 2, 15);
        public static readonly MapDef Inn = new MapDef { id = "inn", name = "食樓", indoor = true, listed = false, build = () => Scenario.Interior("inn"), arrive = "door" }.Entry("door", 5, 7);
        public static readonly MapDef Weaver = new MapDef { id = "weaver", name = "繡坊", indoor = true, listed = false, build = () => Scenario.Interior("weaver"), arrive = "door" }.Entry("door", 4, 6);

        public static readonly MapDef[] All = { Valley, Camp, Inn, Weaver };

        /// <summary>依 id 找地圖；找不到（或 null）回傳主地圖。</summary>
        public static MapDef Find(string id)
        {
            if (!string.IsNullOrEmpty(id)) foreach (var m in All) if (m.id == id) return m;
            return Valley;
        }

        public static bool Known(string id) { foreach (var m in All) if (m.id == (id ?? "")) return true; return false; }
    }

    public sealed partial class Battle
    {
        /// <summary>
        /// 地圖集：去過的其他地圖各自的現況（一張地圖一份存檔，JSON 文字，由畫面層產生與解讀）。
        /// 離開一張地圖時把它存進來，回去時取出來還原——開過的箱子、倒下的人都還是那樣。
        /// </summary>
        public readonly Dictionary<string, string> atlas = new Dictionary<string, string>();

        public MapDef Map { get { return Maps.Find(place); } }
        /// <summary>人在室內場景。</summary>
        public bool Indoors { get { return Map.indoor; } }
        /// <summary>人不在主地圖（青石谷）上。</summary>
        public bool Away { get { return place.Length > 0; } }

        /// <summary>
        /// 把還站著的我方全部挪到名為 entry 的入口附近（從別的地圖過來時用）。
        /// 找不到這個入口回傳 false，人留在原地。
        /// </summary>
        public bool PlaceParty(string entry)
        {
            int[] at;
            if (entry == null || !Map.entries.TryGetValue(entry, out at)) return false;
            var w = world;
            foreach (var u in units) if (u.team == 0 && u.alive) w.occ[CellOf(u)] = -1;
            // 先擺站著的，再擺倒地的（倒地的人被同伴帶著走，躺在入口旁，不佔格子）
            var party = new List<Unit>();
            foreach (var u in units) if (u.team == 0 && u.alive) party.Add(u);
            foreach (var u in units) if (u.team == 0 && u.down) party.Add(u);
            foreach (var u in party)
            {
                int cell = -1;
                for (int r = 0; r < 6 && cell < 0; r++)
                    for (int dy = -r; dy <= r && cell < 0; dy++)
                        for (int dx = -r; dx <= r && cell < 0; dx++)
                        {
                            if (Math.Max(Math.Abs(dx), Math.Abs(dy)) != r) continue;
                            int x = at[0] + dx, y = at[1] + dy;
                            // 落在地面上：最低的可站格（不要站到屋頂、樹冠上）
                            for (int z = 1; z < w.H - 1; z++)
                            {
                                if (!w.Standable(x, y, z)) continue;
                                int c = w.Idx(x, y, z);
                                if (w.occ[c] < 0 && !w.blocked[c]) cell = c;
                                break;
                            }
                        }
                if (cell < 0) cell = CellOf(u); // 實在沒地方：留在原地
                Place(u, cell);
                if (!u.alive) continue;        // 倒地的人只挪位置
                w.occ[cell] = (short)u.id;
                // 面向地圖中央
                SetFacing(u, w.W / 2 - u.x, w.D / 2 - u.y);
                u.homeCell = cell;
            }
            UpdateVision();
            Observe();
            return true;
        }
    }
}
