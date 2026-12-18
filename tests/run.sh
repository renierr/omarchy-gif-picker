#!/bin/bash
# Runs the backend against canned API responses (no network) and the JS model tests.
set -u
here=$(cd "$(dirname "$0")" && pwd)
tmp=$(mktemp -d); trap 'rm -rf "$tmp"' EXIT
export XDG_CONFIG_HOME=$tmp/cfg XDG_CACHE_HOME=$tmp/cache
mkdir -p "$tmp/bin"
# Fake curl: prints the fixture named in $FIXTURE and records the request config.
cat > "$tmp/bin/curl" <<'SH'
#!/bin/bash
cat > "$CURL_LOG"
cat "$FIXTURE"
SH
chmod +x "$tmp/bin/curl"
# No-op clipboard and keyboard so insert never types into the real desktop.
printf '#!/bin/bash\ncat >/dev/null\n' > "$tmp/bin/wl-copy"
printf '#!/bin/bash\nexit 0\n' > "$tmp/bin/wtype"
printf '#!/bin/bash\nexit 0\n' > "$tmp/bin/omarchy-notification-send"
chmod +x "$tmp/bin/wl-copy" "$tmp/bin/wtype" "$tmp/bin/omarchy-notification-send"
export XDG_STATE_HOME=$tmp/state
export PATH="$tmp/bin:$PATH" CURL_LOG=$tmp/curl.log
gp="$here/../bin/gif-picker"
fail=0
check() { if eval "$2"; then echo "ok   $1"; else echo "FAIL $1"; fail=1; fi; }

"$gp" key giphy abcdefghijKEY123 >/dev/null
out=$(FIXTURE=$here/fixtures/giphy.json "$gp" search 'cats & "dogs"')
check "giphy keeps only safe items" '[[ $(jq ".items | length" <<<"$out") == 2 ]]'
check "giphy ids" '[[ $(jq -c "[.items[].id]" <<<"$out") == "[\"ok1\",\"ok2\"]" ]]'
check "giphy query is url-encoded" 'grep -q "q=cats%20%26%20%22dogs%22" "$CURL_LOG"'
check "key passed via curl config on stdin" 'grep -q "^url = \"https://api.giphy.com/v1/gifs/search?api_key=abcdefghijKEY123" "$CURL_LOG"'
out=$(FIXTURE=$here/fixtures/giphy.json "$gp" search '')
check "empty query uses trending" 'grep -q "/v1/gifs/trending" "$CURL_LOG"'

"$gp" key klipy klipyKEY1234567 >/dev/null
out=$(FIXTURE=$here/fixtures/klipy.json "$gp" search wave)
check "klipy parses data.data" '[[ $(jq -c "[.items[].id]" <<<"$out") == "[\"101\"]" ]]'
check "klipy picks sm preview, md url" '[[ $(jq -r ".items[0].preview + \" \" + .items[0].url" <<<"$out") == "https://static.klipy.com/sm.gif https://static.klipy.com/md.gif" ]]'
check "klipy key in path" 'grep -q "/api/v1/klipyKEY1234567/gifs/search" "$CURL_LOG"'

printf 'not json' > "$tmp/bad.json"
out=$(FIXTURE=$tmp/bad.json "$gp" search x)
check "bad response -> request-failed" '[[ $(jq -r .error <<<"$out") == request-failed ]]'

check "rejects bad key" '! "$gp" key giphy "a b" 2>/dev/null'
check "insert refuses http" '! "$gp" insert "http://x.invalid/a.gif" 2>/dev/null'
check "config is private" '[[ $(stat -c %a "$XDG_CONFIG_HOME/gif-picker/config.json") == 600 ]]'

u1=https://static.klipy.com/a.gif; u2=https://static.klipy.com/b.gif
"$gp" insert "$u1" klipy https://static.klipy.com/a-sm.gif "A" && "$gp" insert "$u2" klipy https://static.klipy.com/b-sm.gif "B" && "$gp" insert "$u1" klipy https://static.klipy.com/a-sm.gif "A"
check "recent: newest first, deduplicated" '[[ $("$gp" recent | jq -c "[.[].title]") == "[\"A\",\"B\"]" ]]'
"$gp" insert https://static.klipy.com/c.gif klipy 'javascript:alert(1)' "C"
check "recent: unsafe preview not stored" '[[ $("$gp" recent | jq length) == 2 ]]'
check "status carries recent" '[[ $("$gp" status | jq ".recent | length") == 2 ]]'
"$gp" recent remove "$u2"
check "recent remove" '[[ $("$gp" recent | jq -c "[.[].url]") == "[\"$u1\"]" ]]'
"$gp" set showRecent false; "$gp" insert "$u2" klipy https://static.klipy.com/b-sm.gif B
check "showRecent=false stops recording" '[[ $("$gp" recent | jq length) == 1 ]]'
"$gp" recent clear
check "recent clear" '[[ $("$gp" recent) == "[]" ]]'
"$gp" key-remove klipy
check "key-remove" '[[ $("$gp" status | jq .keys.klipy) == false ]]'

node "$here/model.test.mjs" || fail=1
exit $fail
