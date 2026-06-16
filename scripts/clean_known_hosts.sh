#!/usr/bin/env bash
# 사건 #2 회고 — vagrant destroy 후 같은 IP에 새 호스트 키가 발급되면
# 로컬 known_hosts 잔존 키와 충돌해 Ansible이 즉시 멈춘다.
# 자동화의 "재실행 경로"를 보장하기 위해 매 사이클 앞단에 이 스크립트를 둔다.

set -euo pipefail

IPS=(192.168.56.10 192.168.56.11 192.168.56.12)

for ip in "${IPS[@]}"; do
  ssh-keygen -f "$HOME/.ssh/known_hosts" -R "$ip" >/dev/null 2>&1 || true
done

for ip in "${IPS[@]}"; do
  ssh-keyscan -H "$ip" >> "$HOME/.ssh/known_hosts" 2>/dev/null
done

echo "known_hosts re-seeded for: ${IPS[*]}"
