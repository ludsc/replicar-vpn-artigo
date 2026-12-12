#!/bin/bash
set -e

SRV="ubuntu@192.168.56.10"

parar_tudo() {
    echo ">>> Parando todas as VPNs (servidor e cliente)..."
    ssh "$SRV" "sudo ipsec stop 2>/dev/null || true; sudo systemctl stop openvpn-server@server-tcp openvpn-server@server-udp wg-quick@wg0 2>/dev/null || true"
    sudo ipsec stop 2>/dev/null || true
    sudo systemctl stop openvpn-client@client-tcp openvpn-client@client-udp wg-quick@wg0 2>/dev/null || true
}

rodar_serie() {
    local CFG=$1
    local IP=$2

    echo ">>> Iniciando coleta de CPU no servidor ($CFG)..."
    ssh "$SRV" "mkdir -p ~/resultados; nohup vmstat 1 > ~/resultados/vmstat_server_${CFG}.txt 2>/dev/null </dev/null & echo \$! > /tmp/vm.pid; nohup top -b -d 1 -n 60 > ~/resultados/top_server_${CFG}.txt 2>/dev/null </dev/null & echo \$! > /tmp/top.pid"

    ~/medir.sh "$CFG" "$IP"

    echo ">>> Encerrando coleta de CPU no servidor ($CFG)..."
    ssh "$SRV" "kill \$(cat /tmp/vm.pid /tmp/top.pid 2>/dev/null) 2>/dev/null || true"
}

# Garante que o iperf3 está rodando no servidor
ssh "$SRV" "pgrep iperf3 >/dev/null || iperf3 -s -D"

# 1. IPsec PSK
parar_tudo
echo ">>> Aguardando 60s (cooldown pós ipsec-cert)..."
sleep 60
echo ">>> Subindo ipsec-psk..."
ssh "$SRV" "sudo cp /etc/ipsec.conf.psk /etc/ipsec.conf && sudo cp /etc/ipsec.secrets.psk /etc/ipsec.secrets && sudo ipsec restart"
sudo cp /etc/ipsec.conf.psk /etc/ipsec.conf && sudo cp /etc/ipsec.secrets.psk /etc/ipsec.secrets && sudo ipsec restart
sleep 3
sudo ipsec up vpn
rodar_serie "ipsec-psk" "10.9.0.1"

# 2. OpenVPN TCP
parar_tudo
echo ">>> Aguardando 60s..."
sleep 60
echo ">>> Subindo ovpn-tcp..."
ssh "$SRV" "sudo systemctl start openvpn-server@server-tcp"
sudo systemctl start openvpn-client@client-tcp
sleep 5
rodar_serie "ovpn-tcp" "10.8.0.1"

# 3. OpenVPN UDP
parar_tudo
echo ">>> Aguardando 60s..."
sleep 60
echo ">>> Subindo ovpn-udp..."
ssh "$SRV" "sudo systemctl start openvpn-server@server-udp"
sudo systemctl start openvpn-client@client-udp
sleep 5
rodar_serie "ovpn-udp" "10.8.0.1"

# 4. WireGuard
parar_tudo
echo ">>> Aguardando 60s..."
sleep 60
echo ">>> Subindo wireguard..."
ssh "$SRV" "sudo systemctl start wg-quick@wg0"
sudo systemctl start wg-quick@wg0
sleep 5
rodar_serie "wireguard" "10.0.0.1"

# 5. Baseline (sem VPN)
parar_tudo
echo ">>> Aguardando 60s..."
sleep 60
echo ">>> Rodando baseline..."
rodar_serie "baseline" "192.168.56.10"

# 6. Consolidação final (Fase 8)
echo ">>> Copiando logs de CPU do servidor e gerando tabela final..."
scp "$SRV":~/resultados/vmstat_server_*.txt ~/resultados/
python3 ~/analisar.py | tee ~/resultados/tabela_final.txt

echo "=== TUDO CONCLUÍDO! Tabela salva em ~/resultados/tabela_final.txt ==="
