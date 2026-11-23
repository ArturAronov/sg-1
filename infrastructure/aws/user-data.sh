#!/bin/bash
set -euo pipefail
# No application secrets, SSH keys, or source credentials in EC2 user data.
dnf install -y docker jq postgresql17
systemctl enable --now docker
install -d -m 0700 /opt/sg1
install -d -m 0755 /usr/local/lib/docker/cli-plugins
COMPOSE_VERSION=v2.31.0
trap 'rm -f /opt/sg1/docker-compose /opt/sg1/compose-checksums.txt' EXIT
curl --fail --silent --show-error --location "https://github.com/docker/compose/releases/download/${COMPOSE_VERSION}/docker-compose-linux-x86_64" -o /opt/sg1/docker-compose
curl --fail --silent --show-error --location "https://github.com/docker/compose/releases/download/${COMPOSE_VERSION}/checksums.txt" -o /opt/sg1/compose-checksums.txt
cd /opt/sg1
grep -E ' \*?docker-compose-linux-x86_64$' /opt/sg1/compose-checksums.txt | sed 's/docker-compose-linux-x86_64$/docker-compose/' | sha256sum --check --status
install -m 0755 /opt/sg1/docker-compose /usr/local/lib/docker/cli-plugins/docker-compose
