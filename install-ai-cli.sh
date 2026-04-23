#!/usr/bin/env bash
# Install personal AI CLI stack: ollama + llm + aider + shell helpers.
# Safe to re-run (idempotent). Tested on Ubuntu 20.04+.
#
# What it does:
#   1) install uv (Python 3.11 manager) into ~/.local
#   2) install ollama systemd service (needs sudo)
#   3) install llm + plugins (gemini, groq, openrouter, ollama) via uv tool
#   4) install aider-chat via uv tool
#   5) pull models: qwen2.5-coder:14b (9 GB), llama3.1:8b (4.9 GB)
#   6) add ai() shell function + shortcuts to ~/.bashrc
#
# Usage:
#   ./install-ai-cli.sh                # full install
#   ./install-ai-cli.sh --tools-only   # skip model downloads
#   ./install-ai-cli.sh --models-only  # only pull models
#   ./install-ai-cli.sh --verify       # only verify current state

set -u

# --- config ---
MODELS=("qwen2.5-coder:14b" "llama3.1:8b")
PYTHON_VERSION="3.11"
LLM_PLUGINS=("llm-gemini" "llm-groq" "llm-openrouter" "llm-ollama")
PULL_RETRIES=3
MARKER="BEGIN ai-cli"   # loose match — tolerates dated variants

# --- args ---
DO_TOOLS=1; DO_MODELS=1; DO_VERIFY=1
case "${1:-}" in
  --tools-only)  DO_MODELS=0 ;;
  --models-only) DO_TOOLS=0 ;;
  --verify)      DO_TOOLS=0; DO_MODELS=0 ;;
  --help|-h)     sed -n '2,20p' "$0"; exit 0 ;;
  "") ;;
  *) echo "unknown option: $1 (--help for usage)"; exit 2 ;;
esac

# --- ui ---
G=$'\033[32m'; R=$'\033[31m'; Y=$'\033[33m'; C=$'\033[36m'; B=$'\033[1m'; N=$'\033[0m'
ok()    { printf "%s✓%s %s\n" "$G" "$N" "$*"; }
warn()  { printf "%s!%s %s\n" "$Y" "$N" "$*"; }
err()   { printf "%s✗%s %s\n" "$R" "$N" "$*"; }
step()  { printf "\n%s▶ %s%s\n" "$B$C" "$*" "$N"; }
hr()    { printf "%s%s%s\n" "$C" "────────────────────────────────────────" "$N"; }

export PATH="$HOME/.local/bin:$PATH"

# --- preflight ---
preflight() {
  step "사전 점검"
  command -v curl   >/dev/null || { err "curl 필요"; exit 1; }
  command -v sudo   >/dev/null || { err "sudo 필요"; exit 1; }
  command -v bash   >/dev/null || { err "bash 필요"; exit 1; }
  ok "필수 명령 확인"

  local free_gb
  free_gb=$(df -BG "$HOME" | awk 'NR==2 {gsub(/G/,"",$4); print $4}')
  if [ "${free_gb:-0}" -lt 20 ]; then
    err "여유 디스크 ${free_gb} GB — 최소 20 GB 권장"
    exit 1
  fi
  ok "디스크 여유 ${free_gb} GB"

  local ram_gb
  ram_gb=$(free -g | awk '/^Mem:/ {print $2}')
  if [ "${ram_gb:-0}" -lt 12 ]; then
    warn "RAM ${ram_gb} GB — 14B 모델은 추론 시 ~10 GB 사용. 여유 부족할 수 있음"
  else
    ok "RAM ${ram_gb} GB"
  fi
}

# --- step: uv ---
install_uv() {
  step "uv (Python 3.11 관리자) 설치"
  if command -v uv >/dev/null 2>&1; then
    ok "uv 이미 설치됨: $(uv --version)"
  else
    curl -LsSf https://astral.sh/uv/install.sh | sh >/dev/null 2>&1
    [ -f "$HOME/.local/bin/env" ] && source "$HOME/.local/bin/env"
    command -v uv >/dev/null || { err "uv 설치 실패"; exit 1; }
    ok "uv 설치 완료: $(uv --version)"
  fi

  if ! uv python list --only-installed 2>/dev/null | grep -q "$PYTHON_VERSION"; then
    uv python install "$PYTHON_VERSION" >/dev/null 2>&1
  fi
  ok "Python $PYTHON_VERSION 준비됨"
}

# --- step: ollama ---
install_ollama() {
  step "Ollama 설치 + 서비스 시작"
  if command -v ollama >/dev/null 2>&1; then
    ok "ollama 이미 설치됨: $(ollama --version 2>&1 | head -1)"
  else
    warn "sudo 비밀번호가 필요합니다 (다음 한 번)"
    curl -fsSL https://ollama.com/install.sh -o /tmp/ollama_install.sh
    sudo bash /tmp/ollama_install.sh
    rm -f /tmp/ollama_install.sh
    command -v ollama >/dev/null || { err "ollama 설치 실패"; exit 1; }
    ok "ollama 설치 완료"
  fi

  if ! systemctl is-active --quiet ollama 2>/dev/null; then
    sudo systemctl start ollama
    sleep 2
  fi
  systemctl is-active --quiet ollama && ok "ollama 서비스 가동 중" \
    || { err "ollama 서비스 시작 실패"; exit 1; }

  for _ in 1 2 3 4 5; do
    curl -sf http://localhost:11434/api/tags >/dev/null 2>&1 && break
    sleep 1
  done
}

# --- step: llm + plugins ---
install_llm() {
  step "llm + 플러그인 설치"
  local with_args=""
  for p in "${LLM_PLUGINS[@]}"; do
    with_args="$with_args --with $p"
  done
  # shellcheck disable=SC2086
  uv tool install --python "$PYTHON_VERSION" --force $with_args llm >/dev/null 2>&1
  command -v llm >/dev/null || { err "llm 설치 실패"; exit 1; }
  ok "llm 설치 완료: $(llm --version)"

  local count
  count=$(llm models 2>/dev/null | grep -ciE "Gemini|Groq|OpenRouter|Ollama")
  ok "프로바이더 모델 $count개 인식됨"
}

# --- step: aider ---
install_aider() {
  step "aider 설치"
  if command -v aider >/dev/null 2>&1; then
    ok "aider 이미 설치됨: $(aider --version 2>&1 | head -1)"
  else
    uv tool install --python "$PYTHON_VERSION" aider-chat >/dev/null 2>&1
    command -v aider >/dev/null || { err "aider 설치 실패"; exit 1; }
    ok "aider 설치 완료: $(aider --version 2>&1 | head -1)"
  fi
}

# --- step: pull models with retry ---
pull_model() {
  local model="$1" attempt=1
  while [ "$attempt" -le "$PULL_RETRIES" ]; do
    if ollama list 2>/dev/null | awk 'NR>1 {print $1}' | grep -qx "$model"; then
      ok "$model 이미 있음"
      return 0
    fi
    printf "  [시도 %d/%d] %s 다운로드 중...\n" "$attempt" "$PULL_RETRIES" "$model"
    if ollama pull "$model"; then
      # double-check
      if ollama list 2>/dev/null | awk 'NR>1 {print $1}' | grep -qx "$model"; then
        ok "$model 다운로드 완료"
        return 0
      fi
      warn "$model: pull은 끝났지만 list에 안 보임 — partial blob 정리 후 재시도"
    else
      warn "$model: 네트워크 에러 — 재시도"
    fi
    # cleanup partial blobs and retry
    sudo find /usr/share/ollama/.ollama/models/blobs/ -name "*-partial-*" -delete 2>/dev/null
    attempt=$((attempt + 1))
    sleep 2
  done
  err "$model 다운로드 ${PULL_RETRIES}회 실패"
  return 1
}

pull_models() {
  step "모델 다운로드"
  local fail=0
  for m in "${MODELS[@]}"; do
    pull_model "$m" || fail=1
  done
  [ "$fail" -eq 0 ] || { err "일부 모델 실패. 네트워크 확인 후 재실행"; return 1; }
}

# --- step: bashrc ---
setup_bashrc() {
  step "셸 함수 + PATH (~/.bashrc)"
  if grep -qF "$MARKER" "$HOME/.bashrc" 2>/dev/null; then
    ok "이미 설정되어 있음 (덮어쓰기 원하면 ~/.bashrc 수동 정리 후 재실행)"
    return 0
  fi

  cat >> "$HOME/.bashrc" <<'BASHRC_EOF'

# === BEGIN ai-cli ===
# uv-managed tools live in ~/.local/bin
case ":$PATH:" in
  *":$HOME/.local/bin:"*) ;;
  *) export PATH="$HOME/.local/bin:$PATH" ;;
esac

# ai: route prompt through fallback chain
ai() {
  if [ $# -eq 0 ]; then
    echo "usage: ai <prompt>   (variants: ai-local, ai-fast, ai-smart, ai-chat, ai-code)" >&2
    return 1
  fi
  if ! curl -sf --max-time 2 https://generativelanguage.googleapis.com >/dev/null 2>&1; then
    llm -m qwen2.5-coder:14b "$@"; return
  fi
  llm -m gemini-2.5-flash "$@" 2>/dev/null \
    || llm -m groq-llama-3.3-70b "$@" 2>/dev/null \
    || llm -m openrouter/deepseek/deepseek-chat-v3.1:free "$@" 2>/dev/null \
    || llm -m qwen2.5-coder:14b "$@"
}

ai-local() { llm -m qwen2.5-coder:14b "$@"; }
ai-chat()  { llm -m llama3.1:8b "$@"; }
ai-fast()  { llm -m groq-llama-3.3-70b "$@"; }
ai-smart() { llm -m gemini-2.5-pro "$@"; }
ai-code()  { aider --model gemini/gemini-2.5-pro "$@"; }
# === END ai-cli ===
BASHRC_EOF
  ok "~/.bashrc 업데이트 완료"
}

# --- verify ---
verify() {
  step "최종 검증"
  local issues=0

  command -v uv      >/dev/null && ok "uv: $(uv --version)"               || { err "uv 없음"; issues=$((issues+1)); }
  command -v ollama  >/dev/null && ok "ollama: $(ollama --version 2>&1 | head -1)" || { err "ollama 없음"; issues=$((issues+1)); }
  command -v llm     >/dev/null && ok "llm: $(llm --version)"             || { err "llm 없음"; issues=$((issues+1)); }
  command -v aider   >/dev/null && ok "aider: $(aider --version 2>&1 | head -1)" || { err "aider 없음"; issues=$((issues+1)); }

  systemctl is-active --quiet ollama 2>/dev/null && ok "ollama 서비스 가동" || { err "ollama 서비스 비활성"; issues=$((issues+1)); }

  if curl -sf http://localhost:11434/api/tags >/dev/null 2>&1; then
    local n; n=$(ollama list 2>/dev/null | tail -n +2 | wc -l)
    ok "ollama 모델 $n개"
    ollama list 2>/dev/null | tail -n +2 | awk '{printf "    - %s (%s %s)\n", $1, $3, $4}'
  else
    err "ollama API 응답 없음"; issues=$((issues+1))
  fi

  grep -qF "$MARKER" "$HOME/.bashrc" 2>/dev/null \
    && ok "~/.bashrc ai() 함수 등록됨" \
    || { err "~/.bashrc 미설정"; issues=$((issues+1)); }

  hr
  if [ "$issues" -eq 0 ]; then
    ok "모든 항목 정상"
    echo
    echo "사용 시작:"
    echo "  ${C}source ~/.bashrc${N}                # 새 셸이면 한 번만"
    echo "  ${C}ai-local \"hello world in python\"${N}"
    echo
    echo "클라우드 모델은 API 키 등록 후 사용:"
    echo "  ${C}~/work/setup-ai-keys.sh${N}"
    return 0
  else
    err "$issues 개 항목 문제 — 위 출력 확인"
    return 1
  fi
}

# --- main ---
preflight

if [ "$DO_TOOLS" -eq 1 ]; then
  install_uv
  install_ollama
  install_llm
  install_aider
  setup_bashrc
fi

if [ "$DO_MODELS" -eq 1 ]; then
  pull_models || exit 1
fi

if [ "$DO_VERIFY" -eq 1 ]; then
  verify
fi
