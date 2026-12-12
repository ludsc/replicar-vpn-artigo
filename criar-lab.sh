#!/bin/bash
set -e

IMAGE_PATH="/var/lib/libvirt/images/ubuntu-24.04-cloud.qcow2"
NET_NAME="vpn-hostonly"

# 1. Baixa a imagem cloud do Ubuntu 24.04 LTS (se ainda não existir)
if [ ! -f "$IMAGE_PATH" ]; then
    echo "Baixando imagem Ubuntu 24.04 LTS..."
    sudo wget -O "$IMAGE_PATH" https://cloud-images.ubuntu.com/releases/24.04/release/ubuntu-24.04-server-cloudimg-amd64.img
fi

# 2. Cria a rede host-only (isolada) 192.168.56.0/24 no libvirt
if ! sudo virsh net-info "$NET_NAME" &>/dev/null; then
    echo "Criando rede host-only $NET_NAME (192.168.56.0/24)..."
    cat <<EOF > /tmp/${NET_NAME}.xml
<network>
  <name>${NET_NAME}</name>
  <bridge name='virbr56' stp='on' delay='0'/>
  <ip address='192.168.56.1' netmask='255.255.255.0'/>
</network>
EOF
    sudo virsh net-define /tmp/${NET_NAME}.xml
    sudo virsh net-start "$NET_NAME"
    sudo virsh net-autostart "$NET_NAME"
    rm -f /tmp/${NET_NAME}.xml
fi

# 3. Função para criar e provisionar cada VM
criar_vm() {
    local NOME=$1
    local RAM=$2
    local VCPU=$3
    local IP=$4

    echo "Criando VM: $NOME (IP host-only: $IP)..."

    # user-data: usuário padrão é 'ubuntu', senha 'vpnlab'
    cat <<EOF > "user-data-${NOME}.yaml"
#cloud-config
hostname: ${NOME}
manage_etc_hosts: true
password: "vpnlab"
chpasswd: { expire: False }
ssh_pwauth: True
package_update: true
packages:
  - iperf3
  - wireguard-tools
  - openvpn
  - easy-rsa
  - strongswan
  - strongswan-pki
  - libcharon-extra-plugins
  - sysstat
  - jq
EOF

    # network-config: enp1s0 (NAT para internet/apt) + enp2s0 (host-only para os testes)
    cat <<EOF > "network-${NOME}.yaml"
version: 2
ethernets:
  enp1s0:
    dhcp4: true
  enp2s0:
    dhcp4: false
    addresses:
      - ${IP}/24
EOF

    sudo virt-install \
      --name "$NOME" \
      --memory "$RAM" \
      --vcpus "$VCPU" \
      --cpu host-passthrough \
      --disk size=15,backing_store="$IMAGE_PATH",bus=virtio \
      --os-variant ubuntu24.04 \
      --network network=default,model=virtio \
      --network network="$NET_NAME",model=virtio \
      --cloud-init user-data="user-data-${NOME}.yaml",network-config="network-${NOME}.yaml" \
      --import \
      --noautoconsole
}

# 4. Sobe as 2 VMs do experimento (Nome, RAM em MB, vCPUs, IP host-only)
criar_vm "vpn-server" 2048 2 "192.168.56.10"
criar_vm "vpn-client" 2048 2 "192.168.56.11"

echo "VMs iniciadas! Aguarde ~2 minutos para o cloud-init concluir a instalação dos pacotes."
echo "Acesso SSH: ssh ubuntu@192.168.56.10  e  ssh ubuntu@192.168.56.11 (senha: vpnlab)"
