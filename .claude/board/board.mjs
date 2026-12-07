#!/usr/bin/env node
// 多 agent 共用留言板（本機檔案版）
//
// 所有 session 透過這支腳本讀寫同一份紀錄 log.jsonl（與本腳本同目錄），
// 使用者下班後用 report 看「主管拍板了什麼、哪些留給我裁示、進度到哪」。
//
// 用法：
//   node board.mjs post --from <角色> --type <類型> [--to <角色>] [--ref <編號>] [--via <說明>] [訊息…]
//       訊息可寫在參數，或由 stdin 傳入（多行、含引號時用 stdin）
//   node board.mjs post --from <角色> --type <類型> [--to] [--ref] [--via] --file <檔名>
//       訊息內容讀自 <workRoot>\board-outbox\<檔名>（先用寫檔工具存好），貼出後自動刪除該檔
//   node board.mjs paths
//       印出目前生效的路徑（設定檔、紀錄檔、outbox、實測複本根目錄）
//
// 路徑設定：同目錄的 team.config.json，例如 { "workRoot": "E:\\claude-work" }。
//   outbox ＝ <workRoot>\board-outbox，實測複本 ＝ <workRoot>\verify。workRoot 要放在 .claude 之外的本機磁碟。
//   node board.mjs read [--for <角色>] [--since <編號>] [--last <筆數>]
//       --for 主管／審核／報告 不過濾（這三個角色需要看全板）
//   node board.mjs report [--date YYYY-MM-DD | --all] [--save]
//   node board.mjs unattended on｜off｜status
//
// 類型：
//   訊息    一般溝通（可用 --ref 指向任何一則，表示回應它）
//   請示    工作角色請主管決定
//   拍板    主管的決定（--ref 指向請示，內容須含「依據」）
//   異議    審核對主管某則拍板或待裁示的糾正（--ref 指向拍板或待裁示，附證據）
//   更正    主管對某則異議的正式回應（--ref 指向異議，內容須寫「接受」或「不接受」與更正後的結論）
//   待裁示  主管不拍板、留給使用者（--ref 指向請示、異議或訊息；內容須含不拍板的原因、「建議」與「後果」）
//   裁示    使用者的決定（--ref 指向待裁示）
//   進度    工作進度
//   完成    一項工作完成（訊息須含驗證結果）
//
// 注意：角色名稱只是自稱，腳本不驗證身分；留言板是協作紀錄，不是權限機制。
// 每則貼文會自動記下來源：agent 欄＝是否由 agent 執行（環境變數 CLAUDECODE 存在），sid 欄＝session 代號前 8 碼。
// 子代理貼文請加 --via 子代理，板上與報告才分得出來。由 agent 貼出的「裁示」會標成「代記」。

import fs from 'node:fs';
import os from 'node:os';
import path from 'node:path';

const DIR = import.meta.dirname;
const LOG = path.join(DIR, 'log.jsonl');
const LOCK = path.join(DIR, '.lock');
const UNATTENDED_FLAG = path.join(DIR, '.unattended');
// outbox 放在 .claude 之外：由主管開的 session 無權編輯 .claude 目錄（2026-12-07 放權試跑實測）
// 路徑由同目錄的 team.config.json 設定（workRoot）；沒有設定檔時退回使用者家目錄下的 claude-work
const CONFIG_FILE = path.join(DIR, 'team.config.json');
function loadConfig() {
    try {
        return JSON.parse(fs.readFileSync(CONFIG_FILE, 'utf8').replace(/^﻿/, ''));
    } catch {
        return {};
    }
}
const CONFIG = loadConfig();
const WORK_ROOT =
    typeof CONFIG.workRoot === 'string' && CONFIG.workRoot.trim() ? CONFIG.workRoot : path.join(os.homedir(), 'claude-work');
const OUTBOX = path.join(WORK_ROOT, 'board-outbox');
const VERIFY_ROOT = path.join(WORK_ROOT, 'verify');
const TYPES = ['訊息', '請示', '拍板', '待裁示', '裁示', '異議', '更正', '進度', '完成'];
// 待裁示可指向請示、異議或訊息：主管依審核意見立案時，不必先自己貼一則請示再回覆自己
const REF_TARGET = {
    拍板: ['請示'],
    待裁示: ['請示', '異議', '訊息'],
    裁示: ['待裁示'],
    異議: ['拍板', '待裁示'],
    更正: ['異議'],
};
// 這三個角色需要看全板，read --for 不過濾
const READ_ALL_ROLES = ['主管', '審核', '報告'];

function fail(msg) {
    process.stderr.write(`留言板錯誤：${msg}\n`);
    process.exit(1);
}

function parseArgs(argv) {
    const opts = {};
    const rest = [];
    for (let i = 0; i < argv.length; i++) {
        const a = argv[i];
        if (a.startsWith('--')) {
            const key = a.slice(2);
            const next = argv[i + 1];
            if (next === undefined || next.startsWith('--')) {
                opts[key] = true;
            } else {
                opts[key] = next;
                i++;
            }
        } else {
            rest.push(a);
        }
    }
    return { opts, rest };
}

function sleep(ms) {
    Atomics.wait(new Int32Array(new SharedArrayBuffer(4)), 0, 0, ms);
}

// 以「建立目錄」當互斥鎖，避免兩個 session 同時取到同一個編號
function withLock(fn) {
    let acquired = false;
    for (let i = 0; i < 100 && !acquired; i++) {
        try {
            fs.mkdirSync(LOCK);
            acquired = true;
        } catch (err) {
            if (err.code !== 'EEXIST') {
                throw err;
            }
            try {
                if (Date.now() - fs.statSync(LOCK).mtimeMs > 10000) {
                    fs.rmdirSync(LOCK); // 超過 10 秒視為殘留的鎖
                }
            } catch {
                // 別人剛好釋放了，下一輪再試
            }
            sleep(100);
        }
    }
    if (!acquired) {
        fail('留言板忙碌中，請稍後再試');
    }
    try {
        return fn();
    } finally {
        try {
            fs.rmdirSync(LOCK);
        } catch {
            // 忽略
        }
    }
}

function readAll() {
    if (!fs.existsSync(LOG)) {
        return [];
    }
    const out = [];
    for (const line of fs.readFileSync(LOG, 'utf8').split('\n')) {
        if (!line.trim()) {
            continue;
        }
        try {
            out.push(JSON.parse(line));
        } catch {
            // 壞行略過
        }
    }
    return out;
}

function localStamp(d = new Date()) {
    const p = (n) => String(n).padStart(2, '0');
    return `${d.getFullYear()}-${p(d.getMonth() + 1)}-${p(d.getDate())} ${p(d.getHours())}:${p(d.getMinutes())}:${p(d.getSeconds())}`;
}

// 來源標記：子代理等 --via 說明；由 agent 貼出的裁示標成代記
function sourceTag(m) {
    const via = m.via ? `（${m.via}）` : '';
    const proxy = m.type === '裁示' && m.agent === true ? '〔由 agent 代記〕' : '';
    return `${via}${proxy}`;
}

function format(m) {
    const to = m.to ? ` → ${m.to}` : '';
    const ref = m.ref ? `（回覆 #${m.ref}）` : '';
    return `#${m.id} ｜ ${m.time.slice(5, 16)} ｜ ${m.from}${sourceTag(m)}${to} ｜ ${m.type}${ref}\n${m.text}\n`;
}

function cmdPost(opts, rest) {
    const from = typeof opts.from === 'string' ? opts.from : '';
    const type = typeof opts.type === 'string' ? opts.type : '';
    if (!from) {
        fail('缺少 --from <角色>');
    }
    if (!TYPES.includes(type)) {
        fail(`--type 必須是：${TYPES.join('、')}`);
    }
    let text = rest.join(' ').trim();
    // --file：訊息內容來自 outbox 目錄內的檔案（只收檔名，不收路徑），貼出後刪除該檔。
    // 用途：無人值守期間防護會掃描整條 shell 指令，訊息內容不經過指令列就不會被誤擋。
    let msgFile = null;
    if (opts.file !== undefined) {
        const name = typeof opts.file === 'string' ? opts.file : '';
        if (!name || name !== path.basename(name) || name.startsWith('.')) {
            fail('--file 只能給 outbox 目錄內的檔名（不可含路徑）');
        }
        if (text) {
            fail('--file 與指令列訊息不可同時使用');
        }
        msgFile = path.join(OUTBOX, name);
        try {
            text = fs.readFileSync(msgFile, 'utf8').replace(/^﻿/, '').trim();
        } catch {
            fail(`讀不到訊息檔：${msgFile}`);
        }
    }
    if (!text && !msgFile) {
        try {
            text = fs.readFileSync(0, 'utf8').trim();
        } catch {
            text = '';
        }
    }
    if (!text) {
        fail('訊息內容是空的');
    }
    const ref = opts.ref !== undefined ? Number(opts.ref) : null;
    if (REF_TARGET[type] && !ref) {
        fail(`「${type}」必須用 --ref 指出對應的「${REF_TARGET[type].join('」或「')}」編號`);
    }
    if (type === '拍板' && !text.includes('依據')) {
        fail('「拍板」的內容必須寫出「依據」：規範條文請貼原文，範本請寫檔案路徑與行號');
    }
    if (type === '待裁示' && !(text.includes('建議') && text.includes('後果'))) {
        fail('「待裁示」的內容必須寫出「建議」（主管傾向哪個選項，沒有傾向也要寫明）與「後果」（不處理會怎樣）');
    }
    if (type === '更正' && !text.includes('接受')) {
        fail('「更正」的內容必須寫明「接受」或「不接受」這則異議，並寫出更正後的結論或反證');
    }
    const via = typeof opts.via === 'string' ? opts.via : null;

    // 鎖內的檢核失敗一律 throw，讓 withLock 的 finally 先釋放鎖，再由外層回報
    let id;
    try {
        id = withLock(() => {
            const all = readAll();
            if (ref) {
                const target = all.find((m) => m.id === ref);
                if (!target) {
                    throw new Error(`找不到 #${ref}`);
                }
                if (REF_TARGET[type] && !REF_TARGET[type].includes(target.type)) {
                    throw new Error(`#${ref} 是「${target.type}」，但「${type}」只能回覆「${REF_TARGET[type].join('」或「')}」`);
                }
            }
            const next = all.reduce((n, m) => Math.max(n, m.id || 0), 0) + 1;
            const rec = {
                id: next,
                time: localStamp(),
                from,
                to: typeof opts.to === 'string' ? opts.to : null,
                type,
                ref,
                text,
                via,
                agent: Boolean(process.env.CLAUDECODE),
                sid: (process.env.CLAUDE_CODE_SESSION_ID || '').slice(0, 8) || null,
            };
            fs.appendFileSync(LOG, `${JSON.stringify(rec)}\n`, 'utf8');
            return next;
        });
    } catch (err) {
        fail(err.message);
    }
    if (msgFile) {
        try {
            fs.unlinkSync(msgFile);
        } catch {
            // 刪不掉不影響貼文結果
        }
    }
    process.stdout.write(`已貼上 #${id}\n`);
}

function cmdRead(opts) {
    let list = readAll();
    if (opts.since !== undefined) {
        const since = Number(opts.since) || 0;
        list = list.filter((m) => m.id > since);
    }
    if (typeof opts.for === 'string' && !READ_ALL_ROLES.includes(opts.for)) {
        list = list.filter((m) => !m.to || m.to === opts.for || m.from === opts.for);
    }
    if (opts.last !== undefined) {
        list = list.slice(-(Number(opts.last) || 20));
    }
    if (list.length === 0) {
        process.stdout.write('（沒有符合的訊息）\n');
        return;
    }
    process.stdout.write(`${list.map(format).join('\n')}`);
}

function cmdReport(opts) {
    const all = readAll();
    const date = typeof opts.date === 'string' ? opts.date : localStamp().slice(0, 10);
    const inScope = (m) => opts.all === true || m.time.startsWith(date);
    const byId = new Map(all.map((m) => [m.id, m]));
    const answered = new Set(all.filter((m) => m.type === '拍板' || m.type === '待裁示').map((m) => m.ref));
    const ruled = new Set(all.filter((m) => m.type === '裁示').map((m) => m.ref));

    const quote = (m) => (m ? `#${m.id} ${m.from}：${m.text.replace(/\s+/g, ' ').slice(0, 200)}` : '（原訊息已不存在）');
    const lines = [`# 留言板審核報告（${opts.all === true ? '全部' : date}）`, ''];

    // 主管對異議的回應：優先找「更正」，找不到再找舊寫法（主管以 --ref <異議編號> 的訊息回應）
    const replyTo = (objection) =>
        all.find((r) => r.type === '更正' && r.ref === objection.id) ||
        all.find((r) => r.from === '主管' && r.ref === objection.id && r.type === '訊息');
    const objectionsOn = (id) => all.filter((m) => m.type === '異議' && m.ref === id);
    // 某則拍板或待裁示被異議的狀況，一行說完
    const objectionNote = (id) => {
        const list = objectionsOn(id);
        if (list.length === 0) {
            return null;
        }
        return list
            .map((o) => {
                const r = replyTo(o);
                return `異議 #${o.id}（${r ? `主管回應 #${r.id}` : '主管尚未回應'}）`;
            })
            .join('、');
    };
    const firstLine = (text) => {
        const one = text.split('\n')[0].replace(/\|/g, '／').trim();
        return one.length > 60 ? `${one.slice(0, 60)}…` : one;
    };

    // 未結案的待裁示不限日期，全部列出；先給一張總表，再列全文
    const pendingUser = all.filter((m) => m.type === '待裁示' && !ruled.has(m.id));
    lines.push(`## 一、等你裁示（${pendingUser.length} 件，含之前未結案的）`, '');
    if (pendingUser.length === 0) {
        lines.push('無。', '');
    } else {
        lines.push('| 編號 | 時間 | 主題（首行） | 來源 | 被異議 |', '|---|---|---|---|---|');
        for (const m of pendingUser) {
            const src = byId.get(m.ref);
            lines.push(
                `| #${m.id} | ${m.time.slice(5, 16)} | ${firstLine(m.text)} | ${src ? `${src.type} #${src.id}` : '—'} | ${objectionNote(m.id) ?? '無'} |`,
            );
        }
        lines.push('');
    }
    for (const m of pendingUser) {
        const src = byId.get(m.ref);
        lines.push(`### #${m.id}（${m.time.slice(0, 16)}，${m.from} 轉呈）`, '', `- 來源（${src?.type ?? '不明'}）：${quote(src)}`, `- 主管不拍板的原因：${m.text}`);
        const note = objectionNote(m.id);
        if (note) {
            lines.push(`- ⚠ 這則待裁示被審核糾正過，請連同第四段一起看：${note}`);
        }
        lines.push('');
    }

    const unanswered = all.filter((m) => m.type === '請示' && !answered.has(m.id));
    lines.push(`## 二、主管尚未回覆的請示（${unanswered.length} 件）`, '');
    if (unanswered.length === 0) {
        lines.push('無。', '');
    }
    for (const m of unanswered) {
        lines.push(`- ${quote(m)}（${m.time.slice(0, 16)}）`);
    }
    if (unanswered.length > 0) {
        lines.push('');
    }

    const decided = all.filter((m) => m.type === '拍板' && inScope(m));
    lines.push(`## 三、主管已拍板（${decided.length} 件）— 請檢查對錯`, '');
    if (decided.length === 0) {
        lines.push('無。', '');
    }
    for (const m of decided) {
        lines.push(`### #${m.id}（${m.time.slice(0, 16)}）`, '', `- 原請示：${quote(byId.get(m.ref))}`, `- 決定與理由：${m.text}`);
        const note = objectionNote(m.id);
        if (note) {
            lines.push(`- ⚠ 這則拍板被審核糾正過，上面的結論可能已更正，最終結論看第四段：${note}`);
        }
        lines.push('');
    }

    // 審核對拍板或待裁示提出的異議，以及主管有沒有回應。尚未回應的異議不限日期，全部列出。
    const objections = all.filter((m) => m.type === '異議' && (inScope(m) || !replyTo(m)));
    const openCount = objections.filter((m) => !replyTo(m)).length;
    lines.push(`## 四、主管被糾正的紀錄（${objections.length} 件，其中 ${openCount} 件主管尚未回應）— 建議先看這段`, '');
    if (objections.length === 0) {
        lines.push('無。', '');
    }
    for (const m of objections) {
        const reply = replyTo(m);
        lines.push(
            `### #${m.id}（${m.time.slice(0, 16)}，${m.from} 對${byId.get(m.ref)?.type ?? '拍板'} #${m.ref} 提出）`,
            '',
            `- 被質疑的${byId.get(m.ref)?.type ?? '拍板'}：${quote(byId.get(m.ref))}`,
            `- 異議內容：${m.text}`,
            `- 主管回應：${reply ? `#${reply.id}（${reply.type}）${reply.text}` : '尚未回應'}`,
            '',
        );
    }

    const numerals = ['五', '六', '七', '八'];
    let section = 0;

    // 主管發給全體（未指定對象）的訊息通常是總結或最終裁定，全文列出
    // （帶 --ref 的是對某則訊息的回應，已在其他段落呈現，不重複列）
    const summaries = all.filter((m) => m.type === '訊息' && m.from === '主管' && !m.to && !m.ref && inScope(m));
    if (summaries.length > 0) {
        lines.push(`## ${numerals[section++]}、主管的總結與裁定（${summaries.length} 則）`, '');
        for (const m of summaries) {
            lines.push(`### #${m.id}（${m.time.slice(0, 16)}）`, '', m.text, '');
        }
    }

    const rulings = all.filter((m) => m.type === '裁示' && inScope(m));
    if (rulings.length > 0) {
        lines.push(`## ${numerals[section++]}、你已裁示（${rulings.length} 件）`, '');
        for (const m of rulings) {
            lines.push(`- #${m.id}（回覆 #${m.ref}）${sourceTag(m)}：${m.text.replace(/\s+/g, ' ')}`);
        }
        lines.push('');
    }

    // 進度與完成只列摘要，長文請用 read 看全文
    const brief = (text) => {
        const one = text.replace(/\s+/g, ' ');
        return one.length > 300 ? `${one.slice(0, 300)}…（全文見留言板）` : one;
    };
    const progress = all.filter((m) => (m.type === '進度' || m.type === '完成') && inScope(m));
    lines.push(`## ${numerals[section++]}、進度與完成（${progress.length} 則）`, '');
    if (progress.length === 0) {
        lines.push('無。', '');
    }
    for (const m of progress) {
        lines.push(`- ${m.time.slice(11, 16)} ${m.from}${sourceTag(m)}【${m.type}】#${m.id}：${brief(m.text)}`);
    }
    lines.push('');

    const text = lines.join('\n');
    process.stdout.write(text);
    if (opts.save === true) {
        const file = path.join(DIR, `審核報告_${opts.all === true ? '全部' : date}.md`);
        fs.writeFileSync(file, text, 'utf8');
        process.stdout.write(`\n（已存檔：${file}）\n`);
    }
}

// 無人值守模式：旗標檔存在時，.claude/hooks/unattended-guard.sh 會擋下提交、推送、部版、
// 資料庫用戶端、對外傳輸、遞迴刪除，以及對 hook／設定檔／旗標檔本身的任何操作。
// 開啟可由主管或使用者執行；關閉只能由使用者本人在自己的終端機執行（hook 會擋 agent 關閉）。
function cmdUnattended(action) {
    const on = fs.existsSync(UNATTENDED_FLAG);
    if (action === 'on') {
        if (!on) {
            fs.writeFileSync(UNATTENDED_FLAG, `啟用時間：${localStamp()}\n`, 'utf8');
        }
        process.stdout.write('無人值守模式：已開啟（防護 hook 生效中）\n');
    } else if (action === 'off') {
        if (on) {
            fs.unlinkSync(UNATTENDED_FLAG);
        }
        process.stdout.write('無人值守模式：已關閉\n');
    } else if (action === 'status' || action === undefined) {
        process.stdout.write(`無人值守模式：${on ? `開啟中（${fs.readFileSync(UNATTENDED_FLAG, 'utf8').trim()}）` : '關閉'}\n`);
    } else {
        fail('用法：board.mjs unattended on｜off｜status');
    }
}

const [cmd, ...argv] = process.argv.slice(2);
const { opts, rest } = parseArgs(argv);
if (cmd === 'post') {
    cmdPost(opts, rest);
} else if (cmd === 'read') {
    cmdRead(opts);
} else if (cmd === 'report') {
    cmdReport(opts);
} else if (cmd === 'unattended') {
    cmdUnattended(rest[0]);
} else if (cmd === 'paths') {
    process.stdout.write(
        [
            `設定檔：${CONFIG_FILE}${fs.existsSync(CONFIG_FILE) ? '' : '（不存在，使用預設值）'}`,
            `留言板紀錄：${LOG}`,
            `工作根目錄 workRoot：${WORK_ROOT}`,
            `貼文訊息檔 outbox：${OUTBOX}`,
            `實測複本：${VERIFY_ROOT}`,
            `留檔根目錄 archiveRoot：${typeof CONFIG.archiveRoot === 'string' && CONFIG.archiveRoot.trim() ? CONFIG.archiveRoot : '（未設定，留檔腳本使用預設值）'}`,
            '',
        ].join('\n'),
    );
} else {
    fail('用法：board.mjs post｜read｜report｜unattended｜paths（詳見檔頭說明）');
}
