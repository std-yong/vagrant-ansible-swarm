# 사건 #2 — `vagrant destroy` 후 재기동 시 SSH known_hosts 충돌

## 문제

가장 자주 마주친 사고. VM을 destroy하고 다시 띄우면 **같은 IP에 새 호스트 키가 발급**되는데, 로컬 `~/.ssh/known_hosts`에는 옛 키가 그대로 남아 있어 Ansible이 `Host key verification failed`로 즉시 중단됐다.

```
@@@@@@@@@@@@@@@@@@@@@@@@@@@@@@@@@@@@@@@@@@@@@@@@@@@@@@@@@@@
@    WARNING: REMOTE HOST IDENTIFICATION HAS CHANGED!     @
@@@@@@@@@@@@@@@@@@@@@@@@@@@@@@@@@@@@@@@@@@@@@@@@@@@@@@@@@@@
Someone could be eavesdropping on you right now (man-in-the-middle attack)!
Host key verification failed.
```

## 원인

SSH는 보안을 위해 같은 IP에 다른 host key가 나타나면 거부한다. 정당한 보안 동작이지만, 학습 환경에선 매번 막힌다.

## 해결

자동화 스크립트 앞단에 **known_hosts 정리 단계를 명시적으로 포함** — `scripts/clean_known_hosts.sh`.

```bash
# 기존 키 일괄 제거
for ip in 192.168.56.10 192.168.56.11 192.168.56.12; do
  ssh-keygen -f ~/.ssh/known_hosts -R "$ip"
done

# 새 키 재등록
for ip in 192.168.56.10 192.168.56.11 192.168.56.12; do
  ssh-keyscan -H "$ip" >> ~/.ssh/known_hosts
done
```

매 사이클 앞에 이 스크립트를 한 번 돌리면 충돌이 사라진다.

## 배운 점

**자동화 파이프라인은 "성공 경로"만큼 "재실행 경로"가 중요하다.** 멱등성을 깨는 작은 상태(known_hosts 잔존) 하나가 전체 흐름을 막는다. 운영 자동화에서 "재실행 가능한가?"를 항상 먼저 물어야 한다.

## 더 나은 처리

운영에서는 known_hosts에 의존하지 않는 방향이 정석:

- SSH `StrictHostKeyChecking=accept-new` — 새 호스트는 자동 등록, 변경된 호스트만 거부
- CA-signed host certificates — 호스트 키가 아니라 CA를 신뢰. 키 회전 자동 처리

학습 환경의 임시 우회와 운영 환경의 구조적 해결은 다르다는 점을 명시.
