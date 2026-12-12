#!/bin/bash
set -e

CFG=$1
IP=$2
OUT="$HOME/resultados"

if [ -z "$CFG" ] || [ -z "$IP" ]; then
    echo "Uso: ./medir.sh <CFG> <IP_TUNEL>"
    exit 1
fi

run_iperf() {
    local outfile=$1
    shift
    for tentativa in 1 2 3; do
        if iperf3 "$@" > "$outfile"; then
            return 0
        fi
        echo "    Aviso: iperf3 falhou (tentativa $tentativa/3). Aguardando 5s..."
        sleep 5
    done
    echo "ERRO: iperf3 falhou 3 vezes seguidas."
    return 1
}

echo "=== Verificando conectividade com $IP ($CFG) ==="
ping -c 2 -W 2 "$IP" > /dev/null || { echo "ERRO: $IP não responde! Verifique o túnel."; exit 1; }

echo "=== Iniciando coleta de CPU no cliente ($CFG) ==="
vmstat 1 > "${OUT}/vmstat_client_${CFG}.txt" &
VM_PID=$!
top -b -d 1 -n 60 > "${OUT}/top_client_${CFG}.txt" &
TOP_PID=$!
trap "kill $VM_PID $TOP_PID 2>/dev/null" EXIT

echo "=== [1/3] Vazão TCP: 30s x 10 iterações ==="
for i in $(seq 1 10); do
    echo "  TCP $i/10..."
    run_iperf "${OUT}/tcp_${CFG}_${i}.json" -c "$IP" -t 30 -J
    sleep 5
done

echo "=== [2/3] Latência: 100 pacotes x 10 iterações ==="
for i in $(seq 1 10); do
    echo "  Ping $i/10..."
    ping -c 100 "$IP" > "${OUT}/ping_${CFG}_${i}.txt"
done

echo "=== [3/3] Jitter UDP (1 Mbps): 30s x 10 iterações ==="
for i in $(seq 1 10); do
    echo "  UDP $i/10..."
    run_iperf "${OUT}/udp_${CFG}_${i}.json" -c "$IP" -u -b 1M -t 30 -J
    sleep 3
done

kill $VM_PID $TOP_PID 2>/dev/null || true
echo "=== Série [$CFG] concluída! ==="
