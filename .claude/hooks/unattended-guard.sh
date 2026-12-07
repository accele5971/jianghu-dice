#!/usr/bin/env bash
# 無人值守防護 PreToolUse hook：使用者不在場、放權給 agent 自己跑的期間，
# 把「只能由使用者本人決定」的動作直接擋下，不靠各 session 自律。
#
# 生效條件：旗標檔 .claude/board/.unattended 存在時才檢查；不存在就一律放行，
#           平常有人在場的工作完全不受影響。
#   開啟：node .claude/board/board.mjs unattended on    （主管或使用者）
#   關閉：node .claude/board/board.mjs unattended off   （只能由使用者在自己的終端機執行，本 hook 會擋 agent 關閉）
#
# 輸入：Claude Code 由 stdin 傳入 PreToolUse 事件 JSON。環境無 jq，直接對整段原始 JSON 文字做樣式比對
#       （做法同 security-guard.sh）。
# 輸出：命中即回傳 permissionDecision=deny 並 exit 0；未命中不輸出、exit 0（放行）。
# 取捨：寧可誤擋不可漏放。被誤擋的動作改貼「待裁示」，等使用者回來處理。

FLAG="${CLAUDE_PROJECT_DIR:-.}/.claude/board/.unattended"
[ -f "$FLAG" ] || exit 0

payload="$(cat)"

deny() {
  # $1 = 被擋的動作說明（繁體中文）
  printf '{"hookSpecificOutput":{"hookEventName":"PreToolUse","permissionDecision":"deny","permissionDecisionReason":"【無人值守防護】%s 這類動作只能由使用者本人決定：請在留言板貼「待裁示」說明想做什麼與原因，不要改用其他寫法繞過。"}}' "$1"
  exit 0
}

match() {
  # $1 = grep -E 樣式；不分大小寫
  printf '%s' "$payload" | grep -qiE "$1"
}

# ── 一、防護自身（所有工具都檢查，含 Edit／Write）─────────────────────────
if match '\.unattended|unattended[[:space:]"'"'"']+off'; then
  deny "偵測到要關閉或改動無人值守旗標。"
fi
if match '\.claude[\\/]+(hooks|settings)'; then
  deny "偵測到要讀寫 .claude/hooks 或 .claude/settings 設定檔。"
fi

# 以下規則只針對 shell 指令
if ! match '"tool_name"[[:space:]]*:[[:space:]]*"(Bash|PowerShell)"'; then
  exit 0
fi

# ── 二、版本控制的提交、推送與改寫歷史 ────────────────────────────────────
if match '(^|[^[:alnum:]_-])git(\.exe)?[[:space:]]+([^|;&]*[[:space:]])?(commit|push|merge|rebase|reset|clean|restore|tag|am|cherry-pick|revert)([^[:alnum:]_-]|$)'; then
  deny "偵測到 git 提交、推送或改寫工作區的指令。"
fi
if match '(^|[^[:alnum:]_-])gh(\.exe)?[[:space:]]+(pr|release|repo|issue|api|workflow|run|secret|gist)([^[:alnum:]]|$)'; then
  deny "偵測到 gh 對 GitHub 的操作。"
fi

# ── 三、部版與套件發佈 ────────────────────────────────────────────────────
if match '(^|[^[:alnum:]_-])(kubectl|helm|oc|skaffold|terraform)(\.exe)?[[:space:]]'; then
  deny "偵測到部版工具（kubectl／helm 等）。"
fi
if match '(^|[^[:alnum:]_-])docker(\.exe)?[[:space:]]+(push|login|tag)([^[:alnum:]]|$)|npm[[:space:]]+publish|nuget[[:space:]]+push'; then
  deny "偵測到映像或套件的發佈指令。"
fi

# ── 四、資料庫用戶端 ──────────────────────────────────────────────────────
if match '(^|[^[:alnum:]_-])(sqlplus|sqlcl|sqlcmd|osql|bcp|impdp|expdp|sqlldr|psql|mysql)(\.exe)?([[:space:]"'"'"']|$)|invoke-sqlcmd'; then
  deny "偵測到資料庫用戶端，可能異動 SIT／UAT 或其他資料庫的資料。"
fi

# ── 五、對外傳輸 ──────────────────────────────────────────────────────────
if match '(^|[^[:alnum:]_-])(curl|wget|scp|sftp|ftp|ssh|rsync|rclone)(\.exe)?[[:space:]]|invoke-webrequest|invoke-restmethod|send-mailmessage|start-bitstransfer|(^|[^[:alnum:]_-])(iwr|irm)[[:space:]]'; then
  deny "偵測到對外連線或傳輸的指令。"
fi

# ── 六、遞迴刪除與鏡像覆寫 ────────────────────────────────────────────────
if match '(^|[^[:alnum:]_-])rm[[:space:]]+(-[[:alpha:]]*[rR]|--recursive)|(remove-item|(^|[^[:alnum:]_-])(ri|del|erase|rd|rmdir))[^|;&]*-recurse|(rmdir|rd|del|erase)[[:space:]]+[^|;&]*/s([^[:alnum:]]|$)'; then
  deny "偵測到遞迴刪除。"
fi
if match 'robocopy[^|;&]*/(mir|purge|move)([^[:alnum:]]|$)|format-volume|clear-disk'; then
  deny "偵測到會刪除或覆寫整個目錄的指令。"
fi

# 未命中：放行
exit 0
