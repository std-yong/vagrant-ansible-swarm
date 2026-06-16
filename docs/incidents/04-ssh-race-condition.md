# 사건 #4 — `vagrant up` 직후 Ansible이 SSH에 못 붙는다

## 문제

이상적인 흐름은 `vagrant up`이 끝나자마자 Ansible이 자동 실행되는 것. 그런데 **VM이 막 부팅된 직후 sshd가 listen을 시작하기 전에 Ansible이 SSH 접속을 시도** → connection timeout.

## 원인

VM 부팅 → 커널 로딩 → 네트워크 인터페이스 활성화 → sshd 시작 — 이 윈도우에서 Ansible이 너무 빠르게 붙는다. 운영 자동화에서 흔히 만나는 **race condition**.

도구마다 "준비됨"의 정의가 다르다:
- Vagrant: "VM이 부팅됐다" — 사용자 공간 서비스 상태는 모름
- Ansible: "SSH가 listen 중이다" — sshd가 떴는지를 직접 확인해야 함

## 해결안 (대안)

Vagrantfile의 `config.vm.provision :ansible` 블록을 사용하면 **Vagrant가 SSH 준비를 확인한 뒤 Ansible을 호출**한다. 즉 Vagrant 자체가 "준비됨" 신호를 봐주는 구조.

```ruby
config.vm.provision "ansible" do |ansible|
  ansible.playbook = "ansible/playbooks/swarm_setup.yml"
  ansible.inventory_path = "ansible/inventory/hosts.ini"
  ansible.limit = "all"
end
```

또는 Playbook 앞단에 `wait_for`를 끼워 sshd 포트가 열릴 때까지 기다리는 방법:

```yaml
- name: Wait for SSH to come up
  wait_for:
    host: "{{ ansible_host }}"
    port: 22
    state: started
    delay: 5
    timeout: 60
  delegate_to: localhost
```

## 실제 처리 (학습 시간 제약)

위 통합 단계까지 손이 못 가서, **`vagrant up` → 수동 대기 → `ansible-playbook` 2단계 실행**으로 진행했다. 미완성 통합 항목으로 회고에 남김.

## 배운 점

도구마다 "준비됨" 신호의 정의가 달라서 **도구 경계에서 race condition이 발생**한다. retry/`wait_for`/readiness check를 어디에 끼워 넣느냐가 자동화 안정성을 결정한다.

이 패턴은 컨테이너 오케스트레이션에서도 그대로 반복된다 — Kubernetes의 `readinessProbe`/`startupProbe`가 결국 같은 문제를 푸는 도구. 이후 [`multicluster-istio-mesh`](https://github.com/std-yong/multicluster-istio-mesh)에서 Outlier Detection 임계값을 잡을 때 같은 사고 방식이 그대로 옮겨갔다.
