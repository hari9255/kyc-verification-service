#!/usr/bin/env bash
# Installs eksctl into ~/bin in AWS CloudShell (docker, kubectl, aws, git are preinstalled).
set -euo pipefail
mkdir -p ~/bin
curl -sL "https://github.com/eksctl-io/eksctl/releases/latest/download/eksctl_Linux_amd64.tar.gz" | tar -xz -C ~/bin
grep -q 'HOME/bin' ~/.bashrc || echo 'export PATH=$HOME/bin:$PATH' >> ~/.bashrc
export PATH=$HOME/bin:$PATH
eksctl version; kubectl version --client | head -1; docker --version
