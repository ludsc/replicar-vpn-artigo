#!/bin/bash
CFG=$1
[ -z "$CFG" ] && echo "Uso: ./cpu-server.sh <CFG>" && exit 1
echo "Coletando CPU do servidor para [$CFG]... Pressione Ctrl+C ao terminar a série no cliente."
vmstat 1 > ~/resultados/vmstat_server_${CFG}.txt &
VM_PID=$!
top -b -d 1 -n 60 > ~/resultados/top_server_${CFG}.txt &
TOP_PID=$!
trap "kill $VM_PID $TOP_PID 2>/dev/null; echo 'Coleta de CPU encerrada.'; exit 0" INT TERM
wait $VM_PID
