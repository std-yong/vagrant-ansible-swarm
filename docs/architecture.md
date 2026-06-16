# 아키텍처

![Architecture](images/architecture.png)

## 구성 흐름

1. 사용자가 `vagrant up`을 실행한다.
2. Vagrant가 `Vagrantfile`을 읽고 VirtualBox에 **manager 1 + worker 2 = 3 VMs**를 띄운다. 모두 Ubuntu 20.04 LTS, 같은 호스트-온리 private network(`192.168.56.0/24`)에 묶인다.
3. Ansible이 inventory(`ansible/inventory/hosts.ini`)를 기준으로 SSH로 붙어 다음을 순서대로 실행한다.
   - `swarm_setup.yml` — 모든 노드 공통: Docker 엔진, Python docker SDK, vagrant 유저 docker 그룹 추가
   - `swarm_manager.yml` — manager에서 `docker swarm init`, worker join token을 `/tmp/worker-join-token.txt`로 저장
   - `swarm_worker.yml` — worker가 `delegate_to`로 manager에서 토큰 파일을 fetch한 뒤 `docker swarm join`
   - (선택) `services.yml` — Portainer + Visualizer를 manager 노드에 스택으로 배포
4. `docker node ls` 결과: manager + worker1 + worker2 모두 Ready/Active.

## 네트워크 / 포트

| 호스트 → 게스트 | 용도 |
|---|---|
| `localhost:9000` → manager:9000 | Portainer Web UI |
| `localhost:8081` → manager:8081 | Swarm Visualizer (노드별 컨테이너 배치) |
| private 192.168.56.10 | manager (advertise-addr) |
| private 192.168.56.11~12 | workers |
| 2377/tcp (manager → workers) | Swarm control plane |
| 7946/tcp+udp | Swarm node-to-node communication |
| 4789/udp | overlay network data plane |

호스트-온리 네트워크라 호스트(맥/윈도) 외부에서 노드들로 직접 접근할 수 없다. 학습 환경 격리 목적.

## 핵심 결정

### 1. Playbook을 3개로 분리

`swarm_setup` / `swarm_manager` / `swarm_worker`로 책임을 갈랐다.

| 이유 | 설명 |
|---|---|
| 디버깅 단위 | "어디서 실패했는가"가 한눈에 보임. 단일 거대 Playbook은 stack trace에서 어느 단계인지 잘 안 보임 |
| 재실행 | Manager만 다시 init하고 싶거나 Worker만 재조인하고 싶을 때 단계별로 호출 가능 |
| 멱등성 검증 | 각 Playbook이 `swarm_state`를 먼저 확인해 같은 명령을 두 번 돌려도 동작이 같음 |

### 2. Worker가 토큰을 얻는 방법 — `delegate_to`

```yaml
- name: Fetch join token from manager
  fetch:
    src: /tmp/worker-join-token.txt
    dest: /tmp/worker-join-token.txt
    flat: yes
  delegate_to: "{{ groups['manager'][0] }}"
```

Worker용 task인데 `delegate_to`로 한 줄에 manager로 점프해 파일을 가져온다. **호스트 간 조정을 사람 손에서 떼어내는 핵심**. 이게 없으면 토큰을 손으로 manager에서 복사해 worker에 붙여넣어야 한다.

### 3. `services.yml`은 `community.docker.docker_swarm_service` 모듈 사용

`docker service create`를 shell로 호출하지 않고 모듈을 쓴다. 모듈은 "서비스가 이미 같은 스펙으로 떠 있으면 변경 없음"을 자동으로 판단한다 → 멱등성. 단, 대상 노드에 Python `docker` SDK가 깔려 있어야 한다 (`swarm_setup.yml`의 `pip install docker`).

## 검증

`docker node ls` — manager + worker 2개 모두 Ready/Active:

![docker node ls](images/docker-node-ls.png)

`docker service scale helloworld=4` — 매니저/워커에 replica가 자동 분산 배치:

![service scaling](images/service-scaling.png)

## 한계

- VirtualBox 의존 → ARM Mac에서 동작 안 함 (다음 개선: libvirt/QEMU 또는 Multipass로 교체)
- `vagrant up` ↔ `ansible-playbook` 통합 미완성 — 현재는 2단계 수동 실행. `config.vm.provision :ansible` 블록 도입이 다음 과제 ([incidents/04](incidents/04-ssh-race-condition.md))
- Swarm autoscaling은 표준 기능에 없음 — 외부 도구(swarm-autoscaler) 연동이 필요한데 학습 범위 밖
