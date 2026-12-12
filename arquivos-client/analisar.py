#!/usr/bin/env python3
import glob, json, os, re, statistics

OUT = os.path.expanduser("~/resultados")
CFGS = ["wireguard", "ipsec-psk", "ipsec-cert", "ovpn-udp", "ovpn-tcp", "baseline"]

def fmt_mean_sd(vals, dec=2):
    if not vals:
        return "N/A"
    m = statistics.mean(vals)
    s = statistics.stdev(vals) if len(vals) > 1 else 0.0
    return f"{m:.{dec}f} ± {s:.{dec}f}"

def parse_vmstat_cpu(path):
    if not os.path.exists(path):
        return None
    id_idx = None
    cpus = []
    with open(path) as f:
        for line in f:
            parts = line.split()
            if not parts:
                continue
            if "id" in parts and "us" in parts:
                id_idx = parts.index("id")
                continue
            if id_idx is not None and parts[0].isdigit() and len(parts) > id_idx:
                cpus.append(100.0 - float(parts[id_idx]))
    # descarta a primeira linha numérica (média desde o boot)
    return statistics.mean(cpus[1:]) if len(cpus) > 1 else None

print(f"{'Config':<12} | {'Vazão (Mbps)':<16} | {'Latência (ms)':<16} | {'Jitter (ms)':<14} | {'Perda (%)':<10} | {'CPU Cli/Srv (%)'}")
print("-" * 98)

for cfg in CFGS:
    # 1. Vazão TCP (Mbps)
    tcp_vals = []
    for p in sorted(glob.glob(f"{OUT}/tcp_{cfg}_*.json")):
        with open(p) as f:
            d = json.load(f)
        bps = d.get("end", {}).get("sum_received", {}).get("bits_per_second")
        if bps is not None:
            tcp_vals.append(bps / 1e6)

    # 2. Latência Ping (avg ms)
    ping_vals = []
    for p in sorted(glob.glob(f"{OUT}/ping_{cfg}_*.txt")):
        with open(p) as f:
            m = re.search(r"rtt min/avg/max/mdev = [\d.]+/([\d.]+)/", f.read())
            if m:
                ping_vals.append(float(m.group(1)))

    # 3. Jitter e Perda UDP
    jit_vals, loss_vals = [], []
    for p in sorted(glob.glob(f"{OUT}/udp_{cfg}_*.json")):
        with open(p) as f:
            d = json.load(f)
        s = d.get("end", {}).get("sum", {})
        if "jitter_ms" in s:
            jit_vals.append(s["jitter_ms"])
        if "lost_percent" in s:
            loss_vals.append(s["lost_percent"])

    # 4. CPU média durante a série
    c_cli = parse_vmstat_cpu(f"{OUT}/vmstat_client_{cfg}.txt")
    c_srv = parse_vmstat_cpu(f"{OUT}/vmstat_server_{cfg}.txt")
    cpu_str = f"{c_cli:.1f}% / {c_srv:.1f}%" if (c_cli is not None and c_srv is not None) else (
              f"{c_cli:.1f}% / N/A" if c_cli is not None else "N/A")

    loss_str = f"{statistics.mean(loss_vals):.2f}%" if loss_vals else "N/A"

    print(f"{cfg:<12} | {fmt_mean_sd(tcp_vals, 2):<16} | {fmt_mean_sd(ping_vals, 2):<16} | {fmt_mean_sd(jit_vals, 2):<14} | {loss_str:<10} | {cpu_str}")
