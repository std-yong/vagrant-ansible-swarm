# 사건 #3 — Ansible `community.docker` 모듈이 호스트의 Python SDK를 요구한다

## 문제

Portainer 컨테이너를 Ansible의 `community.docker` 모듈로 배포하려 했는데:

```
ModuleNotFoundError: No module named 'docker'
```

## 원인 추적

1. Ansible의 docker 관련 모듈은 **대상 호스트(manager 노드)에 Python `docker` SDK 패키지가 설치돼 있어야** 동작.
2. 그런데 `swarm_setup.yml`에서는 **Docker 엔진만 설치**, Python SDK는 빠뜨림.
3. Ansible이 모듈 실행을 시도하다가 모듈 import에서 실패.

Ansible 모듈은 SSH로 붙어 대상 호스트의 Python으로 실행된다. 그 Python 환경에 무엇이 깔려 있는지를 의식적으로 관리해야 한다.

## 학습 시간 내 처리

Playbook 앞단에 `pip install docker`를 추가하기 전, 시간이 부족해 manager 노드에 직접 SSH해 `docker service create`로 우회:

```bash
docker service create \
  --name portainer \
  --publish 9000:9000 \
  --constraint 'node.role == manager' \
  --mount type=bind,src=/var/run/docker.sock,dst=/var/run/docker.sock \
  portainer/portainer-ce:latest
```

## 본 레포에서 적용한 구조적 해결

`swarm_setup.yml`에 Python SDK 설치 task를 명시적으로 추가:

```yaml
- name: Install Python docker SDK (required by community.docker modules — incident #3)
  pip:
    name: docker
    executable: pip3
```

`services.yml`이 `community.docker.docker_swarm_service` 모듈로 Portainer/Visualizer를 선언적으로 띄운다.

## 배운 점

"자동화 도구의 모듈을 쓴다"는 건 **그 모듈이 요구하는 호스트 측 의존성을 함께 책임진다는 의미**다. 의존성 부트스트랩을 별도 Playbook(`bootstrap.yml`)으로 더 깔끔하게 분리하는 게 다음 단계.
