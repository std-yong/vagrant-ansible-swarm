# 사건 #1 — Vagrant + Ansible을 한 사이클로 묶기

## 문제

처음엔 Vagrant로 VM만 띄우고 SSH 접속해 Docker를 수동 설치했다. VM이 3대니 같은 작업을 3번 반복. 한 명령으로 "VM 생성 → OS 설정 → Docker 설치 → Swarm 구성"까지 한 사이클로 묶고 싶었다.

## 해결

Playbook을 **목적별 3개로 분리**해 디버깅 단위를 작게 잡았다.

| Playbook | 책임 |
|---|---|
| `swarm_setup.yml` | 모든 노드 공통 — Docker 설치, vagrant 유저 docker 그룹 추가 |
| `swarm_manager.yml` | manager — `docker swarm init`, worker join token을 파일로 저장 |
| `swarm_worker.yml` | worker — manager에서 토큰 fetch, `docker swarm join` |

가장 까다로웠던 부분은 **worker가 manager의 토큰을 어떻게 가져오는가**.

```yaml
- name: Fetch join token from manager
  fetch:
    src: /tmp/worker-join-token.txt
    dest: /tmp/worker-join-token.txt
    flat: yes
  delegate_to: "{{ groups['manager'][0] }}"

- name: Join Docker Swarm
  shell: |
    docker swarm join \
      --token {{ lookup('file', '/tmp/worker-join-token.txt') }} \
      {{ manager_ip }}:2377
```

Ansible의 `delegate_to`로 worker task 중 **manager에 접근해 파일을 가져오는 단계**를 끼워 넣었다. 이 한 줄이 "토큰 공유"를 사람 손에서 떼어내는 핵심이었다.

## 배운 점

자동화는 "한 번 짜고 끝"이 아니라 **"재실행을 견디는 구조"**가 핵심이다. Ansible의 멱등성(같은 Playbook을 여러 번 돌려도 같은 결과)이 task 한 줄 한 줄에 녹아 있어야 했다.
