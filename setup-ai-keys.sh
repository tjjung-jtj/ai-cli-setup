#!/usr/bin/env bash
# Interactive helper to register AI API keys for the local llm/ai CLI stack.
# Safe to re-run. Skip any provider with Enter.

set -u
export PATH="$HOME/.local/bin:$PATH"

GREEN=$'\033[32m'; RED=$'\033[31m'; YELLOW=$'\033[33m'; CYAN=$'\033[36m'; BOLD=$'\033[1m'; OFF=$'\033[0m'
say()  { printf "%s\n" "$*"; }
ok()   { printf "%s✓%s %s\n" "$GREEN" "$OFF" "$*"; }
warn() { printf "%s!%s %s\n" "$YELLOW" "$OFF" "$*"; }
err()  { printf "%s✗%s %s\n" "$RED" "$OFF" "$*"; }
hr()   { printf "%s%s%s\n" "$CYAN" "────────────────────────────────────────" "$OFF"; }

# --- preflight ---
if ! command -v llm >/dev/null 2>&1; then
  err "llm 명령을 찾을 수 없음. ~/.local/bin이 PATH에 있는지 확인."
  echo "  fix: source ~/.bashrc"
  exit 1
fi
ok "llm 발견: $(llm --version 2>&1)"
hr

# --- prompt helper ---
# Reads a secret without echoing. Returns empty string if user just presses Enter.
read_key() {
  local prompt="$1" key=""
  printf "%s" "$prompt" >&2
  read -rs key
  printf "\n" >&2
  printf "%s" "$key"
}

# --- per-provider setup ---
register() {
  local provider="$1" url="$2" prefix="$3" model="$4" already_have

  hr
  printf "%s%s 키 등록%s\n" "$BOLD" "$provider" "$OFF"

  # Already registered?
  if llm keys 2>/dev/null | grep -qx "$provider"; then
    already_have=1
    warn "$provider 키가 이미 등록되어 있습니다."
    printf "  덮어쓸까요? [y/N]: "
    read -r ans
    case "$ans" in
      y|Y|yes) ;;
      *) say "  → 건너뜀"; return 0 ;;
    esac
  fi

  say "  발급 페이지: ${CYAN}${url}${OFF}"
  say "  키 형식: ${prefix}..."
  say "  ${YELLOW}건너뛰려면 Enter만 누르세요.${OFF}"

  local key
  key="$(read_key "  키 붙여넣기 (입력 숨김): ")"
  if [ -z "$key" ]; then
    say "  → 건너뜀"
    return 0
  fi

  # Sanity: prefix check
  case "$key" in
    "$prefix"*) : ;;
    *) warn "키가 '$prefix'로 시작하지 않습니다. 그래도 등록 진행..." ;;
  esac

  # Register
  if printf "%s\n" "$key" | llm keys set "$provider" >/dev/null 2>&1; then
    ok "$provider 키 저장됨"
  else
    err "키 저장 실패"
    return 1
  fi

  # Verify with a tiny call
  printf "  → 동작 테스트 중 (모델: %s)... " "$model"
  local out
  if out="$(llm -m "$model" "Reply with the single word: OK" 2>&1)"; then
    if printf "%s" "$out" | grep -qiE "ok|okay"; then
      ok "응답 확인"
    else
      warn "응답은 받았지만 예상과 다름:"
      printf "    %s\n" "$(printf "%s" "$out" | head -c 200)"
    fi
  else
    err "API 호출 실패"
    printf "    %s\n" "$(printf "%s" "$out" | head -c 200)"
    warn "키가 잘못됐을 수 있습니다. 다시 시도하려면 이 스크립트를 재실행."
    return 1
  fi
}

# --- main ---
say "${BOLD}AI CLI 키 등록 스크립트${OFF}"
say "각 프로바이더 발급 페이지를 브라우저에서 열고 키를 복사해 오세요."
say "건너뛰고 싶은 항목은 Enter만 누르면 됩니다."

register "gemini" \
  "https://aistudio.google.com/apikey" \
  "AIzaSy" \
  "gemini-2.5-flash"

register "groq" \
  "https://console.groq.com/keys" \
  "gsk_" \
  "groq-llama-3.3-70b"

register "openrouter" \
  "https://openrouter.ai/keys" \
  "sk-or-v1-" \
  "openrouter/deepseek/deepseek-chat-v3.1:free"

# --- summary ---
hr
say "${BOLD}최종 등록 상태${OFF}"
llm keys 2>/dev/null | sed 's/^/  /'
hr
say "사용:"
say "  ${CYAN}ai${OFF} \"질문\"          # 자동 폴백 (오프라인이면 로컬)"
say "  ${CYAN}ai-smart${OFF} \"질문\"    # Gemini 2.5 Pro"
say "  ${CYAN}ai-fast${OFF} \"질문\"     # Groq (빠름)"
say "  ${CYAN}ai-local${OFF} \"질문\"    # 로컬 ollama (오프라인 OK)"
say "  ${CYAN}ai-code${OFF}             # aider 코딩 에이전트"
say ""
ok "완료. 새 셸이면 'source ~/.bashrc' 한 번 실행하세요."
