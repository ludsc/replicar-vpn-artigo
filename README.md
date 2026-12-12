# Benchmark Comparativo de VPNs — WireGuard, OpenVPN e IKEv2/IPsec

Replicação experimental para avaliação comparativa de desempenho entre **WireGuard**, **OpenVPN (UDP e TCP)** e **IKEv2/IPsec (PSK e Certificado X.509)**, utilizando uma medição *baseline* (sem túnel) como referência.

---

## Arquitetura do Laboratório

![Infraestrutura do Laboratório](imagens/diagrama-arquitetura.jpeg)


## Operação Manual dos Serviços e Geração de Tráfego (`iperf3`)

Antes de gerar tráfego a partir do `vpn-client`, certifique-se de que o servidor `iperf3` esteja ativo no **`vpn-server`** (`iperf3 -s -D` para rodar em segundo plano ou `iperf3 -s` no terminal). Para salvar a saída em JSON (como no benchmark), basta adicionar `-J` ao final dos comandos do cliente.

| Cenário (`CFG`) | Ligar Serviço | Desligar Serviço | Tráfego `iperf3` (no `vpn-client`) |
|---|---|---|---|
| **`wireguard`** | **Srv/Cli:** `sudo systemctl start wg-quick@wg0` | **Srv/Cli:** `sudo systemctl stop wg-quick@wg0` | **TCP:** `iperf3 -c 10.0.0.1 -t 30`<br>**UDP:** `iperf3 -c 10.0.0.1 -u -b 1M -t 30` |
| **`ovpn-udp`** | **Srv:** `sudo systemctl start openvpn-server@server-udp`<br>**Cli:** `sudo systemctl start openvpn-client@client-udp` | **Srv:** `sudo systemctl stop openvpn-server@server-udp`<br>**Cli:** `sudo systemctl stop openvpn-client@client-udp` | **TCP:** `iperf3 -c 10.8.0.1 -t 30`<br>**UDP:** `iperf3 -c 10.8.0.1 -u -b 1M -t 30` |
| **`ovpn-tcp`** | **Srv:** `sudo systemctl start openvpn-server@server-tcp`<br>**Cli:** `sudo systemctl start openvpn-client@client-tcp` | **Srv:** `sudo systemctl stop openvpn-server@server-tcp`<br>**Cli:** `sudo systemctl stop openvpn-client@client-tcp` | **TCP:** `iperf3 -c 10.8.0.1 -t 30`<br>**UDP:** `iperf3 -c 10.8.0.1 -u -b 1M -t 30` |
| **`ipsec-psk`** | **Srv/Cli:** `sudo cp /etc/ipsec.conf.psk /etc/ipsec.conf && sudo cp /etc/ipsec.secrets.psk /etc/ipsec.secrets && sudo ipsec restart`<br>**Cli:** `sudo ipsec up vpn` | **Srv/Cli:** `sudo ipsec stop` | **TCP:** `iperf3 -c 10.9.0.1 -t 30`<br>**UDP:** `iperf3 -c 10.9.0.1 -u -b 1M -t 30` |
| **`ipsec-cert`** | **Srv/Cli:** `sudo cp /etc/ipsec.conf.cert /etc/ipsec.conf && sudo cp /etc/ipsec.secrets.cert /etc/ipsec.secrets && sudo ipsec restart`<br>**Cli:** `sudo ipsec up vpn` | **Srv/Cli:** `sudo ipsec stop` | **TCP:** `iperf3 -c 10.9.0.1 -t 30`<br>**UDP:** `iperf3 -c 10.9.0.1 -u -b 1M -t 30` |
| **`baseline`** | *(Nenhuma VPN ativa)* | Parar todas as VPNs acima no servidor e no cliente | **TCP:** `iperf3 -c 192.168.56.10 -t 30`<br>**UDP:** `iperf3 -c 192.168.56.10 -u -b 1M -t 30` |



### Especificações do Ambiente

| Componente | Configuração |
|---|---|
| **Host** | Fedora Linux com KVM / `libvirt` (`virt-install`) |
| **VMs** | 2× Ubuntu 24.04 LTS (`2 vCPU`, `2 GB RAM` cada) |
| **Rede NAT (`enp1s0`)** | Rede `default` (DHCP) — acesso à internet e instalação de pacotes |
| **Rede de Testes (`enp2s0`)** | Rede *Host-Only* `vpn-hostonly` (`virbr56`) — sub-rede `192.168.56.0/24` |
| **`vpn-server`** | `192.168.56.10` (`iperf3 -s`, coleta de CPU, PKI EasyRSA e strongSwan) |
| **`vpn-client`** | `192.168.56.11` (`iperf3 -c`, `ping`, `orquestrador.sh`, `analisar.py`) |

---

## Cenários Avaliados

Todos os cenários foram executados de forma **sequencial e isolada** (apenas uma VPN ativa por vez), evitando disputa de CPU ou interferência de estado no kernel.

| ID (`CFG`) | Protocolo / Modo | Porta | IPs do Túnel | Criptografia / Autenticação |
|---|---|---|---|---|
| `baseline` | Sem VPN (tráfego direto) | — | `192.168.56.10` ↔ `192.168.56.11` | Nenhuma |
| `wireguard` | WireGuard (UDP) | `51820/udp` | `10.0.0.1` ↔ `10.0.0.2` | ChaCha20-Poly1305 / Chaves públicas Curve25519 |
| `ovpn-udp` | OpenVPN (UDP) | `1194/udp` | `10.8.0.1` ↔ `10.8.0.2` | AES-256-GCM, SHA256, TLS 1.3 (PKI EasyRSA) |
| `ovpn-tcp` | OpenVPN (TCP) | `443/tcp` | `10.8.0.1` ↔ `10.8.0.2` | AES-256-GCM, SHA256, TLS 1.3 (PKI EasyRSA) |
| `ipsec-psk` | IKEv2/IPsec (strongSwan) | `500,4500/udp` | `10.9.0.1` ↔ `10.9.0.2` | IKE: `aes256-sha256-modp2048!`, ESP: `aes256-sha256!`, PSK |
| `ipsec-cert` | IKEv2/IPsec (strongSwan) | `500,4500/udp` | `10.9.0.1` ↔ `10.9.0.2` | IKE: `aes256-sha256-modp2048!`, ESP: `aes256-sha256!`, X.509 (RSA 4096) |

---

## Metodologia de Medição

Para cada um dos 6 cenários, o protocolo automatizado executou:

1. **Isolamento e *Cooldown*:** encerramento de todas as VPNs em ambas as VMs, intervalo ocioso de **60 segundos** antes de iniciar a próxima série e validação de conectividade via ICMP.
2. **Vazão TCP (*Throughput*):** 10 iterações de 30 segundos com `iperf3 -c <IP> -t 30 -J` (pausa de 5 segundos entre iterações).
3. **Latência (RTT):** 10 iterações de 100 pacotes com `ping -c 100 <IP>`.
4. **Jitter e Perda de Pacotes (UDP):** 10 iterações de 30 segundos a 1 Mbps com `iperf3 -c <IP> -u -b 1M -t 30 -J`.
5. **Consumo de CPU:** monitoramento simultâneo no cliente e no servidor via `vmstat 1` e `top -b -d 1 -n 60`.

---

## Scripts de Automação e Análise

* `cpu-server.sh` (`vpn-server`): coleta `vmstat` e `top` durante execuções manuais.
* `medir.sh` (`vpn-client`): executa as 10 iterações de TCP, ICMP e UDP de um cenário, salvando os artefatos brutos (`.json` e `.txt`) em `~/resultados/`.
* `orquestrador.sh` (`vpn-client`): automatiza a troca de cenários via SSH sem senha no `vpn-server`, aplicando o *cooldown* de 60 s, coletando CPU nos dois lados e executando a consolidação final.
* `analisar.py` (`vpn-client`): processa todos os arquivos gerados em `~/resultados/` e calcula **média ± desvio padrão** para cada métrica.

---

## Notas Técnicas e Troubleshooting

* **Roteamento do túnel IKEv2/IPsec:** como o strongSwan em modo túnel não cria interface virtual dedicada, os endereços `10.9.0.1/32` (servidor) e `10.9.0.2/32` (cliente) foram atribuídos à interface `lo`, acompanhados de rotas explícitas (`ip route replace ... src 10.9.0.x`) para assegurar que o tráfego de teste entrasse nas políticas IPsec.
* **Bridge `virbr56` e NAT no Host Fedora:** durante a configuração do IKEv2, o servidor inicialmente rejeitou o handshake (`NO_PROPOSAL_CHOSEN`) por receber pacotes com IP de origem mascarado (`192.168.56.1`). O problema foi resolvido no host desabilitando `net.bridge.bridge-nf-call-iptables=0` (e liberando a sub-rede `192.168.56.0/24` do `POSTROUTING` NAT) durante o experimento.

---

## Resultados

> Preencher com a saída de `~/resultados/tabela_final.txt` após a conclusão do `orquestrador.sh`.

| Configuração | Vazão TCP (Mbps) | Latência (ms) | Jitter UDP (ms) | Perda UDP (%) | CPU Cliente / Servidor (%) |
|---|---:|---:|---:|---:|---:|
| `wireguard` | _a preencher_ | _a preencher_ | _a preencher_ | _a preencher_ | _a preencher_ |
| `ipsec-psk` | _a preencher_ | _a preencher_ | _a preencher_ | _a preencher_ | _a preencher_ |
| `ipsec-cert` | _a preencher_ | _a preencher_ | _a preencher_ | _a preencher_ | _a preencher_ |
| `ovpn-udp` | _a preencher_ | _a preencher_ | _a preencher_ | _a preencher_ | _a preencher_ |
| `ovpn-tcp` | _a preencher_ | _a preencher_ | _a preencher_ | _a preencher_ | _a preencher_ |
| `baseline` | _a preencher_ | _a preencher_ | _a preencher_ | _a preencher_ | _a preencher_ |

### Análise e Discussão

* **Ordenação de desempenho:** _verificar se a hierarquia esperada se manteve (WireGuard > IPsec > OpenVPN UDP > OpenVPN TCP)._
* **Divergências em relação ao estudo original:** _destacar o impacto da virtualização com KVM/`libvirt` (em vez de VirtualBox), além das diferenças de CPU/AES-NI e versão do kernel Linux (`6.8`)._

---

## Evidências e Prints

> Substitua os caminhos abaixo pelos prints salvos em `docs/prints/`.

* **WireGuard (`wg show` e ping):** `docs/prints/wireguard.png`
* **OpenVPN UDP / TCP (`tun0` e ping):** `docs/prints/openvpn.png`
* **IKEv2/IPsec PSK (`ipsec statusall`):** `docs/prints/ipsec-psk.png`
* **IKEv2/IPsec Certificado X.509 (`ipsec statusall`):** `docs/prints/ipsec-cert.png`
* **Execução das medições / Tabela final:** `docs/prints/resultados.png`
