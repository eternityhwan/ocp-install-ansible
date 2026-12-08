# OpenShift Bare Metal Bastion Automation

## 1. Overview

폐쇄망 환경에서 OpenShift Container Platform(UPI Bare Metal)을 설치하기 위한 Bastion 서버 구성 자동화 프로젝트.

Shell Script, Ansible Playbook 및 Jinja2 Template을 사용하여 반복적인 Bastion 구축 작업을 자동화하고, 설정 오류를 최소화하는 것을 목적으로 한다.

### 자동화 범위

- Local YUM Repository 구성
- Ansible Core 및 필수 패키지 설치
- Bastion Hostname 및 Network 설정
- HTTPD 설정
- DNS 정방향 및 역방향 설정
- HAProxy 설정
- SELinux 및 Firewalld 설정
- SSH Key 생성
- Mirror Registry 설치 지원
- oc-mirror 이미지 Push 지원
- install-config.yaml 생성

본 프로젝트는 완전 자동 설치 도구가 아니며, OpenShift 설치 절차를 이해하고 있는 엔지니어를 대상으로 한다.

## 2. Tested Environment

| Component | Version |
|---|---|
| OS | RHEL 9.8 |
| Ansible Core | 2.14.18 |
| OpenShift | 4.22.9 설치 대상 |
| Installation Type | Disconnected Bare Metal UPI |
| Network | OVNKubernetes |
| Registry | Mirror Registry for Red Hat OpenShift |

## 3. 사전 준비 사항

설치 전 다음 항목을 준비한다.

- RHEL DVD ISO 또는 설치 USB
- RHCOS Live ISO
- 고객사 네트워크 정보(IP, Gateway, Subnet, Domain)
- OpenShift 설치 바이너리
- Mirror Registry 설치 파일
- oc-mirror 이미지 아카이브 및 ImageSetConfiguration
- Registry 인증서
- 설치 파일이 포함된 rockplace 디렉터리

디스크 용량 및 설치 미디어를 확인한다.

```bash
df -hT
lsblk
```

## 4. Directory Structure

```text
ansible-baremetal-bastion-setting/
├── yum-repository.sh
├── 00_bastion-network-setting.yaml
├── 01_yum-reposetting.yaml
├── 02_httpd-setting.yaml
├── 03_dns-setting.yaml
├── 04_haproxy-setting.yaml
├── 05_quay-standalone-setting.yaml
├── 06_container-image-push.yaml
├── 06-1_generate_ssh-key.yaml
├── 07_make-install-config.yaml
├── 100_security-disable.yaml
├── 101_security-enable.yaml
├── ansible.cfg
├── inventory.ini
├── roles/
├── templates/
└── vars/
    ├── bastion-vars.yaml
    ├── network-vars.yaml
    ├── dns-vars.yaml
    ├── haproxy-vars.yaml
    └── install-vars.yaml
```

## 5. Execution Order

| 순서 | 파일명 | 작업 |
|---|---|---|
| 1 | yum-repository.sh | Local Repository 및 Ansible 설치 |
| 2 | 00_bastion-network-setting.yaml | Hostname 및 Network 설정 |
| 3 | 01_yum-reposetting.yaml | Repository 및 패키지 검증 |
| 4 | 02_httpd-setting.yaml | HTTPD 설정 |
| 5 | 03_dns-setting.yaml | DNS 설정 |
| 6 | 04_haproxy-setting.yaml | HAProxy 설정 |
| 7 | 06-1_generate_ssh-key.yaml | SSH Key 생성 |
| 8 | 수동 작업 또는 05번 Playbook | 인증서 생성 및 Mirror Registry 설치 |
| 9 | 수동 작업 또는 06번 Playbook | Registry 로그인 및 이미지 Push |
| 10 | 07_make-install-config.yaml | install-config.yaml 생성 |

각 작업을 개별적으로 실행하고 결과를 확인한 후 다음 단계로 진행한다.

Ansible Playbook 실행 결과에서 `failed=0`, `unreachable=0`인지 확인한다.

## 6. Local YUM Repository 구성

RHEL 신규 설치 시 ansible-core가 기본적으로 설치되어 있지 않을 수 있으므로 Shell Script를 먼저 실행한다.

설치 미디어 장치명 및 디렉터리 경로를 확인한다.

```bash
lsblk
vi yum-repository.sh
```

다음 변수들을 설치 환경에 맞게 수정한다.

```bash
USB_DEVICE="/dev/sr0"
MOUNT_POINT="/data/mountpoint"
REPO_PATH="/data/hwan/nongachongongsa/rockplace/01_Instance_Setting/local-repo"
```

물리 서버에서 USB를 사용하는 경우 `/dev/sr0`이 아닌 다른 장치명으로 인식될 수 있으므로 반드시 확인한다.

```bash
chmod +x yum-repository.sh
bash yum-repository.sh
```

스크립트는 BaseOS 및 AppStream을 로컬 디스크에 복사한 후 Repository 설정과 필수 패키지 설치를 진행한다.

정상 설치 여부를 확인한다.

```bash
ansible --version
dnf repolist
```

## 7. Bastion Network 설정

### 사전 확인

```bash
nmcli con show
nmcli device status
ip -br addr
ip route
```

### 변수 설정

`vars/network-vars.yaml`을 수정한다.

```yaml
network_connection: eno1
network_con_name: bastion-network

bastion_ip: 192.168.56.10
network_prefix: 24
network_gateway: 192.168.56.1
network_dns: 192.168.56.10

domain: nongachongongsa.poc
```

- network_connection: 기존 NetworkManager Connection 이름
- network_con_name: 변경할 Connection 이름
- bastion_ip: Bastion Static IP
- network_prefix: Subnet Prefix
- network_gateway: Gateway IP
- network_dns: DNS 서버 IP
- domain: 전체 클러스터 도메인(clusterName.baseDomain)

위 IP는 예시이며 실제 고객사 정보로 변경해야 한다.

### 실행

```bash
ansible-playbook 00_bastion-network-setting.yaml
```

### 검증

```bash
hostname
nmcli con show
ip -br addr
ip route
cat /etc/resolv.conf
```

**주의사항**

- 네트워크 변경 중 SSH 연결이 끊어질 수 있으므로 최초 실행은 서버 콘솔에서 진행하는 것을 권장한다.
- Connection 이름 변경 후 재실행할 경우 기존 Connection 이름 변수를 수정해야 한다.
- Gateway는 고객사 네트워크 정보를 기준으로 설정한다.
- DNS 서버가 구축되기 전까지 도메인 조회가 정상적으로 동작하지 않을 수 있다.

## 8. Repository 및 Package 검증

```bash
ansible-playbook 01_yum-reposetting.yaml
```

BaseOS, AppStream Repository 및 필수 패키지 설치 상태를 확인한다.

## 9. HTTPD 설정

HTTPD는 RHCOS 설치 파일 및 Ignition 파일 등을 제공하기 위한 웹 서버로 사용한다.

HAProxy의 80번 포트와 충돌하지 않도록 HTTPD는 81번 포트를 사용한다.

실행 전 `02_httpd-setting.yaml`과 `templates/httpd.conf`의 디렉터리 경로를 확인한다.

```bash
ansible-playbook 02_httpd-setting.yaml --syntax-check
ansible-playbook 02_httpd-setting.yaml
```

### 검증

```bash
systemctl status httpd
ss -lntp | grep httpd
curl http://localhost:81/rhcos/
```

인증서 개인키, Pull Secret 및 기타 민감정보가 HTTPD를 통해 외부에 노출되지 않도록 주의한다.

## 10. DNS 설정

### 변수 설정

`vars/dns-vars.yaml`을 고객사 환경에 맞게 수정한다.

```yaml
domain: nongachongongsa.poc
zone_serial: 2026120101

bastion_name: bastion
bastion_ip: 192.168.56.10
api_ip: 192.168.56.10
api_int_ip: 192.168.56.10
apps_ip: 192.168.56.10
registry_ip: 192.168.56.10

forwarders: []

nodes:
  master01: 192.168.56.11
  master02: 192.168.56.12
  master03: 192.168.56.13
  worker01: 192.168.56.16
  worker02: 192.168.56.17
  bootstrap: 192.168.56.18
```

폐쇄망 환경에서 Forwarder가 필요하지 않은 경우 빈 리스트로 설정한다.

### 실행

```bash
ansible-playbook 03_dns-setting.yaml --syntax-check
ansible-playbook 03_dns-setting.yaml
```

### 생성되는 설정 파일

```text
/etc/named.conf
/etc/named/nongachongongsa.poc.zones
/var/named/nongachongongsa.poc.db
/var/named/56.168.192.in-addr.arpa.db
```

### 검증

```bash
named-checkconf -z
systemctl status named

dig @127.0.0.1 api.nongachongongsa.poc
dig @127.0.0.1 test.apps.nongachongongsa.poc
dig @127.0.0.1 -x 192.168.56.11
```

Playbook에서 API, API-INT, Registry, Wildcard Apps 및 전체 노드의 정방향·역방향 DNS 조회 결과를 자동 검증한다.

**주의사항**

- 현재 Reverse Zone 자동 생성 방식은 단일 /24 네트워크를 기준으로 한다.
- 여러 Subnet을 사용하는 환경은 별도의 Reverse Zone 구성이 필요하다.
- 다른 서버에서도 Bastion DNS로 정상 조회되는지 확인한다.
- network-vars.yaml과 dns-vars.yaml의 Bastion IP 및 Domain이 일치해야 한다.

## 11. HAProxy 설정

### 변수 설정

`vars/haproxy-vars.yaml`을 수정한다.

```yaml
haproxy_stats_bind: "0.0.0.0:1936"

haproxy_include_bootstrap: true
bootstrap_name: bootstrap

haproxy_ingress_on_masters: true

master_nodes:
  - master01
  - master02
  - master03

ingress_nodes:
  - worker01
  - worker02
```

노드 IP는 dns-vars.yaml에 정의된 값을 참조한다.

### 실행

```bash
ansible-playbook 04_haproxy-setting.yaml --syntax-check
ansible-playbook 04_haproxy-setting.yaml
```

### Port 구성

| Port | Description |
|---|---|
| 6443 | Kubernetes API Server |
| 22623 | Machine Config Server |
| 80 | Ingress HTTP |
| 443 | Ingress HTTPS |
| 1936 | HAProxy Statistics |

기존 HAProxy 로드밸런싱 정책은 `balance source`를 사용한다.

### 검증

```bash
haproxy -c -f /etc/haproxy/haproxy.cfg
systemctl status haproxy
ss -lntp | grep haproxy
```

HAProxy Stats 페이지:

```text
http://<BASTION_IP>:1936/
```

클러스터 설치 이전에 Backend 서버가 DOWN으로 표시되는 것은 정상이다.

Stats 페이지는 관리망에서만 접근할 수 있도록 구성하는 것을 권장한다.

### Bootstrap 완료 후 설정

Bootstrap 완료 여부를 확인한다.

```bash
openshift-install wait-for bootstrap-complete --dir=<INSTALL_DIR>
```

완료 후 다음 변수를 변경한다.

```yaml
haproxy_include_bootstrap: false
```

```bash
ansible-playbook 04_haproxy-setting.yaml
```

### Worker Ingress 전환

Master에서 Ingress Router를 먼저 구동하는 구성에서는 최초 설치 시 Master Backend를 활성화한다.

Worker에 Ingress Router가 정상 배치된 이후 다음 설정으로 변경한다.

```yaml
haproxy_ingress_on_masters: false
```

```bash
ansible-playbook 04_haproxy-setting.yaml
```

Ingress Router 배치 확인:

```bash
oc get pods -n openshift-ingress -o wide
oc get co ingress
```

Master에서 Ingress Router가 동작하려면 Master가 스케줄링 가능한 구성이어야 한다.

## 12. SSH Key 생성

```bash
ansible-playbook 06-1_generate_ssh-key.yaml
```

또는 수동으로 생성한다.

```bash
ssh-keygen -N ""
```

공개키 생성 여부를 확인한다.

```bash
ls -al /root/.ssh/
```

기존 SSH Key가 존재한다면 불필요하게 덮어쓰지 않는다.

## 13. Mirror Registry 설치

인증서 생성 및 설치 경로 확인은 수동으로 진행한다.

Mirror Registry 설치 디렉터리로 이동한 후 기존 install.sh의 설정을 확인한다.

```bash
cd <QUAY_INSTALL_PATH>
vi install.sh
```

다음 항목을 확인한다.

- quayHostname
- quayRoot
- quayStorage
- sqliteStorage
- initUser / initPassword
- sslCert / sslKey

```bash
bash install.sh
```

설치 결과 확인:

```bash
podman ps
ss -lntp | grep 5000
```

Registry 인증서의 SAN과 실제 Registry FQDN이 일치해야 한다.

Registry 인증서 또는 Root CA를 Bastion의 신뢰 저장소에 등록한다.

05_quay-standalone-setting.yaml을 사용할 경우 설치 경로와 인증서 경로를 반드시 확인한다.

## 14. Container Image Push

Registry 로그인 및 인증 파일 위치를 확인한다.

```bash
podman login --verbose registry.nongachongongsa.poc:5000
```

로그인 완료 후 출력되는 인증 파일 경로를 확인한다.

oc-mirror v2를 사용하여 반입한 컨테이너 이미지를 Mirror Registry로 Push한다.

```bash
oc-mirror \
    --config <IMAGESET_CONFIG_PATH> \
    --from file://<MIRROR_ARCHIVE_DIRECTORY> \
    --authfile <AUTH_FILE_PATH> \
    docker://registry.nongachongongsa.poc:5000 \
    --v2
```

대용량 이미지 Push는 tmux 환경에서 실행하는 것을 권장한다.

06_container-image-push.yaml을 사용할 경우 Archive 경로, 인증 파일 경로 및 Registry 주소를 확인한다.

Push 완료 후 생성되는 cluster-resources 디렉터리의 IDMS, ITMS, CatalogSource 등을 확인한다.

## 15. install-config.yaml 생성

### 사전 준비 사항

- Root CA 인증서
- Registry 로그인 인증 파일
- SSH 공개키
- 이미지 Push 완료
- 실제 Mirror Repository 경로 확인

### 변수 설정

`vars/install-vars.yaml`을 수정한다.

```yaml
cluster_name: nongachongongsa
base_domain: poc

machine_network: 192.168.56.0/24
cluster_network: 10.128.0.0/14
service_network: 172.30.0.0/16
host_prefix: 20

registry_address: "registry.{{ cluster_name }}.{{ base_domain }}:5000"

ca_cert_path: /data/rockplace/02_Ssl/root/root.crt
pull_secret_path: /run/containers/0/auth.json
ssh_key_path: /root/.ssh/id_rsa.pub

install_dir: /data/rockplace/01_Instance_Setting/rhcos/ignition
```

모든 파일 경로는 실제 설치 환경에 맞게 수정한다.

### Pull Secret 경로 확인

Podman 인증 파일은 실행 환경에 따라 저장 위치가 달라질 수 있다.

```bash
podman login --verbose registry.nongachongongsa.poc:5000
```

일반적으로 사용되는 경로:

```text
/run/user/0/containers/auth.json
/run/containers/0/auth.json
```

`$XDG_RUNTIME_DIR` 환경변수가 설정되지 않은 경우도 있으므로 실제 로그인 결과를 기준으로 경로를 지정한다.

YAML 변수 파일에서 `$XDG_RUNTIME_DIR`을 문자열로 입력해도 자동으로 환경변수가 치환되지는 않는다.

### 실행

```bash
ansible-playbook 07_make-install-config.yaml --syntax-check
ansible-playbook 07_make-install-config.yaml
```

Jinja2 Template을 사용하여 다음 항목을 자동 삽입한다.

- Cluster Name 및 Base Domain
- Cluster / Service / Machine Network
- Mirror Registry 주소
- Root CA 인증서
- Pull Secret
- SSH 공개키

인증서, Pull Secret 및 SSH 공개키의 YAML 들여쓰기는 자동으로 처리한다.

### 주의사항

- UPI 설치 기준으로 Master replicas는 3, Worker replicas는 0으로 구성한다.
- imageDigestSources는 실제 oc-mirror 결과의 Mirror Repository 경로와 일치해야 한다.
- 더미 Pull Secret은 템플릿 테스트 용도로만 사용한다.
- YAML 문법 검증과 OpenShift Installer의 유효성 검증은 별개이다.
- openshift-install 실행 전 install-config.yaml을 별도로 백업한다.
- 실제 인증정보가 포함된 install-config.yaml을 GitHub에 업로드하지 않는다.

## 16. Security Playbooks

```text
100_security-disable.yaml
101_security-enable.yaml
```

SELinux 및 Firewalld 설정 변경을 위한 별도 Playbook이다.

기본 설치 절차에는 포함하지 않으며, 고객사 보안 정책과 작업 목적에 따라 필요한 경우에만 실행한다.

일반적인 Bastion 구성에서는 SELinux Enforcing 상태를 유지하고 서비스에 필요한 포트만 허용한다.

## 17. Troubleshooting

### Playbook 문법 검사

```bash
ansible-playbook <PLAYBOOK_NAME> --syntax-check
```

### 상세 로그 확인

```bash
ansible-playbook <PLAYBOOK_NAME> -vvv
```

### DNS 및 HAProxy 설정 확인

```bash
named-checkconf -z
haproxy -c -f /etc/haproxy/haproxy.cfg
```

### 서비스 로그 확인

```bash
journalctl -u named -n 100 --no-pager
journalctl -u haproxy -n 100 --no-pager
journalctl -u httpd -n 100 --no-pager
```

오류 발생 시 다음 Playbook을 실행하지 않고 원인을 확인한 후 해당 Playbook을 재실행한다.

## 18. Limitations

- 기존 rockplace 설치 파일 및 디렉터리 구조에 의존한다.
- 고객사별 변수 및 파일 경로를 사전에 수정해야 한다.
- 인증서 생성과 일부 Registry 관련 작업은 수동으로 진행한다.
- 다중 Subnet Reverse DNS 구성은 별도의 수정이 필요하다.
- OpenShift 클러스터 설치 자체는 자동화 범위에 포함하지 않는다.
- 개별 Playbook은 VirtualBox 환경에서 검증했으며, 신규 물리 서버에서의 전체 통합 검증은 별도로 진행해야 한다.

## 19. Purpose

본 프로젝트의 목적은 폐쇄망 OpenShift Bastion 구축 시 반복적인 수동 작업을 줄이고, 고객사별 환경 차이를 변수로 관리하여 구축 시간 단축 및 설정 표준화를 달성하는 것이다.