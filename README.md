# ai-cli-setup

Personal AI CLI stack installer for Linux (Ubuntu 20.04+).
Installs **Ollama** (local models) + **llm** (multi-provider router) + **aider**
(coding agent) and a shell helper `ai()` with automatic offline/quota fallback.

## What you get

- `ollama` running as a systemd service with two preloaded models:
  - `qwen2.5-coder:14b` — coding (9 GB)
  - `llama3.1:8b` — general (4.9 GB)
- `llm` with plugins for Gemini, Groq, OpenRouter, Ollama
- `aider-chat` for in-repo coding sessions
- Shell shortcuts in `~/.bashrc`:
  - `ai "..."` — auto: offline → local; online → Gemini → Groq → OpenRouter → local
  - `ai-local`, `ai-chat` — local Ollama models
  - `ai-fast` — Groq (cloud, fastest)
  - `ai-smart` — Gemini 2.5 Pro
  - `ai-code` — `aider` with Gemini 2.5 Pro

## Requirements

- Ubuntu 20.04+ (or compatible Debian-based distro)
- `curl`, `sudo`, `bash`
- ~20 GB free disk
- 12+ GB RAM recommended (for the 14B model)
- Internet (for install + cloud models; local models work offline once pulled)

## Install

```bash
git clone https://github.com/tjjung-jtj/ai-cli-setup.git
cd ai-cli-setup
./install-ai-cli.sh
```

The script is idempotent — safe to re-run. It will:

1. Install `uv` (manages Python 3.11)
2. Install Ollama via the official installer (asks for `sudo` once)
3. Install `llm` + plugins via `uv tool install`
4. Install `aider-chat` via `uv tool install`
5. Pull the two default models (~14 GB total)
6. Append the `ai()` helpers to `~/.bashrc`

After install:

```bash
source ~/.bashrc
ai-local "hello world in python"
```

### Install options

```bash
./install-ai-cli.sh                # full install
./install-ai-cli.sh --tools-only   # skip model downloads (~5 min)
./install-ai-cli.sh --models-only  # only pull models
./install-ai-cli.sh --verify       # check current state, no changes
```

## Register cloud API keys (optional)

Local models work without any keys. To enable cloud fallback:

```bash
./setup-ai-keys.sh
```

The script walks you through:

- **Gemini** (recommended, free 1000 req/day) — https://aistudio.google.com/apikey
- **Groq** (optional, very fast) — https://console.groq.com/keys
- **OpenRouter** (optional, free models) — https://openrouter.ai/keys

Press Enter to skip any provider. Re-run any time to add or replace keys.

## Customize

To pull different/extra models, edit the `MODELS` array near the top of
`install-ai-cli.sh` and re-run with `--models-only`.

To change the routing chain or shortcuts, edit the `=== BEGIN ai-cli ===`
block in `~/.bashrc`.

## Troubleshooting

**`ollama pull` fails with EOF mid-download**
The installer retries up to 3 times and cleans up partial blobs between attempts.
If it still fails, network is the likely cause — re-run with `--models-only`.

**`llm` / `aider` not found after install**
`uv` installs to `~/.local/bin`. The installer adds this to `PATH` in
`~/.bashrc`; either `source ~/.bashrc` or open a new shell.

**"API key not found" for cloud models**
Run `llm keys` to list registered keys; re-register with `setup-ai-keys.sh`.

## Layout

```
ai-cli-setup/
├── install-ai-cli.sh    # installs ollama + llm + aider + bashrc helpers
├── setup-ai-keys.sh     # interactive API key registration for llm
└── README.md
```
