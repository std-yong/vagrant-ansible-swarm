# vagrant-ansible-swarm

**Vagrant + Ansible로 Docker Swarm 클러스터(매니저 1 + 워커 2)를 한 사이클에 자동 프로비저닝하는 학습 프로젝트의 정리 레포.**

- **기간**: 2023년 카카오클라우드스쿨 초반 · 개인 프로젝트 (1인)
- **역할**: Vagrantfile, Ansible Playbook, Swarm 클러스터 구성, Portainer/Visualizer 검증, 회고 문서 모두 본인 작성
- **다음 프로젝트로의 연결**:
  - 컨테이너 오케스트레이션 → [`infra-eks-gitops`](https://github.com/std-yong/infra-eks-gitops) (EKS + GitOps)
  - 멀티 클러스터 / 트래픽 제어 → [`multicluster-istio-mesh`](https://github.com/std-yong/multicluster-istio-mesh) (Istio Service Mesh)

---

## 한 줄 요약

수동으로 반복하면 한 번에 30분씩 걸리던 Docker Swarm 클러스터 구성을, **Vagrant + Ansible로 manager 1 + worker 2 노드를 자동 프로비저닝**하는 사이클로 만들었습니다. **컨테이너 오케스트레이션 개념을 처음 잡은 출발점**이자, 이후 EKS / Istio Multi-Cluster로 학습이 이어지는 연결점.

---

## 아키텍처

![Architecture](docs/images/architecture.png)

사용자가 `vagrant up`을 실행 → Vagrant가 Ubuntu 20.04 VM 3대(manager 1 + worker 2)를 private network에 띄움 → Ansible Playbook이 SSH로 붙어 Docker 엔진 설치 + Swarm init + worker join 자동화.

자세한 흐름: [docs/architecture.md](docs/architecture.md)

---

## 디렉토리

```
.
├── Vagrantfile                            # manager 1 + worker 2 VM 정의
├── ansible/
│   ├── inventory/hosts.ini                # 정적 인벤토리 (manager / workers)
│   └── playbooks/
│       ├── swarm_setup.yml                # 공통 — Docker 엔진 + Python docker SDK
│       ├── swarm_manager.yml              # manager — docker swarm init, 토큰 저장
│       ├── swarm_worker.yml               # worker — delegate_to로 토큰 fetch + join
│       └── services.yml                   # Portainer / Visualizer (선택)
├── scripts/
│   └── clean_known_hosts.sh               # 사건 #2 — vagrant destroy 후 SSH 키 충돌 방지
├── docs/
│   ├── architecture.md                    # 전체 흐름 / 네트워크·포트 / 핵심 결정
│   └── incidents/                         # 마주친 4건의 의사결정 기록
│       ├── 01-vagrant-ansible-cycle.md
│       ├── 02-ssh-known-hosts.md
│       ├── 03-ansible-docker-sdk.md
│       └── 04-ssh-race-condition.md
└── AUTHORS.md
```

---

## 실행

```bash
# 1) 매 사이클 앞단 — 같은 IP에 새 호스트 키가 발급되므로 known_hosts 재시드 (사건 #2)
./scripts/clean_known_hosts.sh

# 2) VM 3대 생성
vagrant up

# 3) Swarm 구성 (Playbook 3단계)
ansible-playbook -i ansible/inventory/hosts.ini ansible/playbooks/swarm_setup.yml
ansible-playbook -i ansible/inventory/hosts.ini ansible/playbooks/swarm_manager.yml
ansible-playbook -i ansible/inventory/hosts.ini ansible/playbooks/swarm_worker.yml

# 4) (선택) Portainer + Visualizer 배포 — http://localhost:9000, http://localhost:8081
ansible-playbook -i ansible/inventory/hosts.ini ansible/playbooks/services.yml

# 5) 정리
vagrant destroy -f
```

> `vagrant up` + Ansible 통합(`config.vm.provision :ansible`)은 미완성 — [incidents/04](docs/incidents/04-ssh-race-condition.md) 참고.

---

## 주요 결정

| 결정 | 이유 | 자세히 |
|---|---|---|
| Playbook을 3개로 분리 (setup/manager/worker) | 디버깅 단위 축소 + 단계별 재실행 | [docs/architecture.md](docs/architecture.md) |
| Worker join 토큰을 `delegate_to`로 manager에서 fetch | 호스트 간 조정을 사람 손에서 떼어냄 | [incidents/01](docs/incidents/01-vagrant-ansible-cycle.md) |
| 매 사이클 앞단에 `clean_known_hosts.sh` | 자동화의 "재실행 경로" 보장 | [incidents/02](docs/incidents/02-ssh-known-hosts.md) |
| `swarm_setup`에 `pip install docker` 명시 | community.docker 모듈의 호스트 의존성 책임 | [incidents/03](docs/incidents/03-ansible-docker-sdk.md) |

---

## 검증

`docker node ls` — manager + worker 2개 모두 Ready/Active:

![docker node ls](docs/images/docker-node-ls.png)

`docker service scale helloworld=4` — replica가 manager/worker에 자동 분산:

![service scaling](docs/images/service-scaling.png)

---

## 인프라 엔지니어 관점에서의 의미

학습 환경(VirtualBox VM 3대, 호스트 전용 네트워크)에서 Swarm 클러스터 구성을 코드로 옮기고, 그 과정에서 막힌 문제를 원인과 처리 방식으로 나눠 기록한 프로젝트입니다.

- **구성을 코드로 남김**: VM 정의는 `Vagrantfile`, 대상 호스트는 `ansible/inventory/hosts.ini`, Docker 설치부터 Swarm init과 worker join까지는 `ansible/playbooks/`의 Playbook 3개에 있습니다. 결과는 위 "검증" 절의 스크린샷 2장으로 남겼습니다.
- **재실행을 고려한 구성**: `swarm_manager.yml`과 `swarm_worker.yml`은 Swarm 상태를 먼저 확인하고 이미 active면 init과 join을 건너뜁니다. join 토큰은 `delegate_to`로 manager에서 가져옵니다([사건 #1](docs/incidents/01-vagrant-ansible-cycle.md)). Playbook을 단계별로 나눈 이유는 [docs/architecture.md](docs/architecture.md)에 있습니다.
- **장애 원인 추적과 처리 기록**
  - [사건 #2](docs/incidents/02-ssh-known-hosts.md): VM 재생성 후 호스트 키 충돌, `scripts/clean_known_hosts.sh`로 처리
  - [사건 #3](docs/incidents/03-ansible-docker-sdk.md): 대상 호스트의 Python `docker` SDK 누락, `swarm_setup.yml`에 설치 task 추가
  - [사건 #4](docs/incidents/04-ssh-race-condition.md): `vagrant up` 직후 SSH 접속 타이밍 문제, 해결안만 정리하고 미적용
- **임시 우회와 구조적 해결의 구분**: 사건 #2에서는 known_hosts 재등록을 학습 환경용 우회로 두고 운영용 대안(`accept-new`, CA 서명 호스트 인증서)을 따로 적었습니다. 사건 #3에서는 손으로 한 배포와 Playbook에 반영한 해결을 나눠 적었습니다.

---

## 한계와 의도된 다음 단계

- **Docker Swarm의 산업 채택률** — Swarm은 K8s에 비해 운영 채택률이 낮음. 이 프로젝트의 의미는 "Swarm을 다룬다"가 아니라 **"오케스트레이션 개념을 처음 잡은 단계"**라는 점에 있음. K8s 학습은 이후 별도 프로젝트(`infra-eks-gitops`, `multicluster-istio-mesh`)로 이어졌습니다.
- **Auto Scaling 미구현** — Swarm은 K8s HPA 같은 메트릭 기반 자동 확장이 표준 기능에 없음. 외부 도구 연동이 다음 과제였지만 학습 시간 밖.
- **모니터링 깊이 부족** — Portainer/Visualizer는 학습용 UI. 운영용 메트릭(Prometheus·Grafana)은 이후 `infra-eks-gitops`에서 본격 도입.
- **`vagrant up` + Ansible 통합 미완성** — `config.vm.provision :ansible` 블록 활용이 다음 개선 ([incidents/04](docs/incidents/04-ssh-race-condition.md)).
- **학습 환경 기준의 단순화**: worker join 토큰을 manager(권한 0644)와 Ansible 실행 호스트의 `/tmp`에 파일로 둠(`swarm_manager.yml`, `swarm_worker.yml`). SSH는 Vagrant 기본 insecure key 경로 사용(`hosts.ini`). Portainer, Visualizer 이미지는 `:latest` 태그(`services.yml`). 운영에 쓰려면 바꿔야 하는 부분.

---

## 지금 다시 한다면

2023년의 구성을 2026년 시점에서 재평가하면:

- **VirtualBox → Multipass / Lima / OrbStack** — ARM Mac에서 동작, 더 가벼움
- **Vagrant + Ansible → Terraform + cloud-init** — 클라우드 VM과 같은 톤으로 작성
- **Docker Swarm → K3s / kind** — 같은 학습 비용으로 K8s API에 손이 익음
- **수동 명령 5단계 → Makefile 또는 `just` 한 타겟** — `make up` 한 줄로 끝
- **검증을 사람 눈으로 → goss / inspec 같은 인프라 테스트** — 클러스터가 "Ready/Active"인지 코드로 단언
