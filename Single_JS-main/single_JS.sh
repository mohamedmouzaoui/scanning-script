#!/bin/bash
 
# ================================
# JS Enum: Process a single JS URL (no archive endpoints)
# Author: Mo.Life
# ================================

if [ $# -ne 1 ]; then
  echo "Usage: ./single_JS.sh <url>"
  exit 1
fi

TARGET_URL="$1"
TARGET_HOST="$(echo "$TARGET_URL" | awk -F/ '{print $3}')"

RAW_JS_FILE="$(mktemp)"
BEAUTIFIED_JS_FILE="$(mktemp)"

# Download JS for analysis
curl -skL "$TARGET_URL" -o "$RAW_JS_FILE"

# --- Optional beautify for readable greps (falls back to raw if not available)
if command -v js-beautify >/dev/null 2>&1; then
  js-beautify -f "$RAW_JS_FILE" -o "$BEAUTIFIED_JS_FILE" >/dev/null 2>&1 || cp "$RAW_JS_FILE" "$BEAUTIFIED_JS_FILE"
elif command -v prettier >/dev/null 2>&1; then
  prettier --parser babel "$RAW_JS_FILE" > "$BEAUTIFIED_JS_FILE" 2>/dev/null || cp "$RAW_JS_FILE" "$BEAUTIFIED_JS_FILE"
else
  cp "$RAW_JS_FILE" "$BEAUTIFIED_JS_FILE"
fi

# --- Keyword/grepping (reads ./js_terms.txt if present; else sensible defaults)
KEYWORDS_FILE="./js_terms.txt"
declare -a KEYWORDS
if [ -f "$KEYWORDS_FILE" ]; then
  mapfile -t KEYWORDS < "$KEYWORDS_FILE"
else
KEYWORDS=(
  "link" "key" "token" "apikey" "api_key"
  "secret" "app_key" "app_id" "config" "connectionstring"
  "accessToken" "accessKey" "access_token" "access_key"
  "ssh:" "auth" "password" "passwd" "pwd" "pasword"
  "://" "http://" "https://" "ftp"
  "id:" "id=" "id :" "id =" "'id'" "id\""
  "url:" "url=" "url :" "url =" "'url'" "url\""
  "api:" "api=" "api :" "api =" "'api'" "api\""
  "login:" "login=" "login :" "login =" "'login'" "login\""
  "user:" "user=" "user :" "user =" "'user'" "user\""
  "host:" "host=" "host :" "host =" "'host'" "host\""
  "REGION=" "REGION =" "REGION :" "REGION:" "'REGION'" "REGION\""
  "client:" "client :" "client=" "client =" "'client'" "client\""
  "smtp"
  "sql"
  "credentials" "server" "username" "dbuser"
  "aws" "azure" "gcp"
  "admin" "gsecr" "sandbox" "private" "bearer" "jdbc" "amazon" "amzn"
  "pgp" "rsa" "AKIA" "A3T" "AGPA" "AIDA" "AROA" "AIPA" "ANPA" "ANVA" "ASIA" "AIZA"
  ".mws" "s3-website" "aes" "hmac" "gcm" "privatekey" "publickey"
  "firebase" ".appspot" "jwt" "jwk" "pem" "p12" "ppk" "ovpn" "bucket"
  "MAIL_PORT" "MAIL_HOST" "MEMCACHED_HOST"
  "DB_HOST" "DB_PORT" "DB_DATABASE"
  "connection" "azurestorage" "BlobStorageConnection" "CloudStorageConnection"
)
fi

# Colors for terminal highlighting (8-bit ANSI)
HIGHLIGHT_COLORS=(196 208 220 82 51 201 45 226)
color_for_idx() { # echo color code by index
  local idx="$1"; local total="${#HIGHLIGHT_COLORS[@]}"
  echo "${HIGHLIGHT_COLORS[$(( idx % total ))]}"
}

highlight_line() {
  # $1=keyword  $2=color  (reads line from stdin, prints colorized line)
  local keyword="$1"; local color="$2"
  awk -v t="$keyword" -v c="$color" '
    {
      l=$0
      tl=tolower(l); tt=tolower(t)
      pos=index(tl,tt)
      if (pos==0) { print l; next }
      pre=substr(l,1,pos-1)
      mid=substr(l,pos,length(t))
      post=substr(l,pos+length(t))
      printf "%s\033[38;5;%sm%s\033[0m%s\n", pre, c, mid, post
    }
  '
}

KEYWORD_HITS_FILE="keyword_hits.txt"
{
  echo "## JS URL: $TARGET_URL"
  for idx in "${!KEYWORDS[@]}"; do
    keyword="${KEYWORDS[$idx]}"
    color_code="$(color_for_idx "$idx")"
    match_lines="$(grep -n -i -F -- "$keyword" "$BEAUTIFIED_JS_FILE" || true)"
    if [ -n "$match_lines" ]; then
      echo "-> Term: $keyword"
      printf "%s\n" "$match_lines" | highlight_line "$keyword" "$color_code"
      echo
    fi
  done
  echo
} >> "$KEYWORD_HITS_FILE"

# Also mirror same colored block to terminal
if [ -t 1 ]; then
  cat "$KEYWORD_HITS_FILE"
fi

# ------------------
# LinkFinder integration (adapted from your archive script)
# ------------------
# Run LinkFinder on the downloaded JS and categorize endpoints into:
#  - js_endpoints.txt         (same-host endpoints, normalized)
#  - urls_of_third-party.txt  (endpoints whose host != JS host)

: > js_endpoints.txt
: > urls_of_third-party.txt

python3 ~/Desktop/tools/LinkFinder/linkfinder.py -i "$RAW_JS_FILE" -o cli 2>/dev/null \
  | grep -viE '\.jpg|\.png|\.svg|w3\.org' \
  | while read -r endpoint; do
    [ -z "$endpoint" ] && continue
    if [[ "$endpoint" =~ ^https?:// ]]; then
      endpoint_host="$(echo "$endpoint" | awk -F/ '{print $3}')"
      if [ "$endpoint_host" = "$TARGET_HOST" ]; then
        # same-host absolute URL -> keep in js_endpoints
        echo "$endpoint" >> "js_endpoints.txt"
      else
        # third-party absolute URL -> keep in third-party list
        echo "$endpoint" >> "urls_of_third-party.txt"
      fi
    else
      # relative URL -> normalize to same-host and keep as same-host endpoint
      echo "$TARGET_HOST/${endpoint#/}" >> "js_endpoints.txt"
    fi
  done

# Run gitleaks → per-URL JSON output
{
  echo "## JS URL: $TARGET_URL"
  gitleaks detect --no-banner --no-git --source "$RAW_JS_FILE" \
     -c "/root/Desktop/tools/secrets-patterns-db/gitleaks-config.toml" \
     --report-format json --report-path /dev/stdout \
  | jq '[.[] | {Description, Match, Secret}]'
  echo ""
} >> "common-regex-secrets.json"

rm -f "$RAW_JS_FILE" "$BEAUTIFIED_JS_FILE"

# Group third-party URLs by host (no spacing, duplicates preserved)
sort -t/ -k3,3 urls_of_third-party.txt -o urls_of_third-party.txt

echo "[+] Done for $TARGET_URL"
