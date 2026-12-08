#!/bin/bash
# Launcher for AI Chinese Tutor on the Arch live ISO / installed system.
# Creates the Python venv on first run (needs network + python-pip).
TUTOR_DIR="/opt/ai-chinese-tutor"
export TUTOR_PORT="${TUTOR_PORT:-8123}" TUTOR_MODEL="${TUTOR_MODEL:-gemini-2.0-flash}"
VENV="${TUTOR_DIR}/.venv"

if ! curl -sf "http://127.0.0.1:${TUTOR_PORT}/api/health" >/dev/null 2>&1; then
  [ -x "${VENV}/bin/python" ] || { python -m venv "${VENV}" && "${VENV}/bin/pip" install --quiet flask requests; }
  "${VENV}/bin/python" "${TUTOR_DIR}/app.py" >/dev/null 2>&1 &
  for _ in $(seq 1 20); do
    curl -sf "http://127.0.0.1:${TUTOR_PORT}/api/health" >/dev/null 2>&1 && break
    sleep 0.5
  done
fi
xdg-open "http://127.0.0.1:${TUTOR_PORT}" >/dev/null 2>&1
