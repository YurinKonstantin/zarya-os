#!/usr/bin/env python3
"""Summarize flows in a libpcap file without external dependencies.

Used for the Zarya OS stage 0.1 A-01-05 network evidence (VirtualBox NIC trace).
"""
from __future__ import annotations

import argparse
import collections
import datetime as dt
import ipaddress
import struct
import sys

LINKTYPE_ETHERNET = 1
LINKTYPE_RAW = 101
LINKTYPE_LINUX_SLL = 113
LINKTYPE_LINUX_SLL2 = 276
IPPROTO_TCP = 6
IPPROTO_UDP = 17
IPPROTO_ICMP = 1
IPPROTO_ICMPV6 = 58


def read_pcap(path):
    with open(path, "rb") as fh:
        header = fh.read(24)
        if len(header) < 24:
            raise ValueError("pcap: truncated global header")
        magic = struct.unpack("<I", header[:4])[0]
        if magic in (0xA1B2C3D4, 0xA1B23C4D):
            endian = "<"
            nano = magic == 0xA1B23C4D
        else:
            be = struct.unpack(">I", header[:4])[0]
            if be in (0xA1B2C3D4, 0xA1B23C4D):
                endian = ">"
                nano = be == 0xA1B23C4D
            else:
                raise ValueError(f"pcap: unsupported magic 0x{magic:08x}")
        _ver_major, _ver_minor, _tz, _sig, _snap, linktype = struct.unpack(
            endian + "HHiIII", header[4:24]
        )
        while True:
            rec = fh.read(16)
            if len(rec) < 16:
                break
            ts_sec, ts_frac, incl_len, _orig_len = struct.unpack(endian + "IIII", rec)
            data = fh.read(incl_len)
            if len(data) < incl_len:
                break
            ts = ts_sec + (ts_frac / 1e9 if nano else ts_frac / 1e6)
            yield ts, linktype, data


def l3_from_frame(linktype, frame):
    if linktype == LINKTYPE_ETHERNET:
        if len(frame) < 14:
            return None
        ethertype = struct.unpack("!H", frame[12:14])[0]
        pos = 14
        while ethertype in (0x8100, 0x88A8):
            if len(frame) < pos + 4:
                return None
            ethertype = struct.unpack("!H", frame[pos + 2:pos + 4])[0]
            pos += 4
        if ethertype == 0x0800:
            return frame[pos:]
        if ethertype == 0x86DD:
            return frame[pos:]
        return None
    if linktype == LINKTYPE_RAW:
        return frame
    if linktype == LINKTYPE_LINUX_SLL:
        if len(frame) < 16:
            return None
        proto = struct.unpack("!H", frame[14:16])[0]
        return frame[16:] if proto in (0x0800, 0x86DD) else None
    if linktype == LINKTYPE_LINUX_SLL2:
        if len(frame) < 20:
            return None
        proto = struct.unpack("!H", frame[0:2])[0]
        return frame[20:] if proto in (0x0800, 0x86DD) else None
    return None


def decode_l4(ip_proto, payload):
    if ip_proto in (IPPROTO_TCP, IPPROTO_UDP):
        if len(payload) < 4:
            return None, None
        sport, dport = struct.unpack("!HH", payload[:4])
        return sport, dport
    return None, None


def parse_ip(packet):
    if not packet:
        return None
    version = packet[0] >> 4
    if version == 4:
        if len(packet) < 20:
            return None
        ihl = (packet[0] & 0x0F) * 4
        if ihl < 20 or len(packet) < ihl:
            return None
        total_len = struct.unpack("!H", packet[2:4])[0]
        proto = packet[9]
        src = str(ipaddress.IPv4Address(packet[12:16]))
        dst = str(ipaddress.IPv4Address(packet[16:20]))
        return proto, src, dst, packet[ihl:total_len or len(packet)]
    if version == 6:
        if len(packet) < 40:
            return None
        payload_len = struct.unpack("!H", packet[4:6])[0]
        next_header = packet[6]
        src = str(ipaddress.IPv6Address(packet[8:24]))
        dst = str(ipaddress.IPv6Address(packet[24:40]))
        pos = 40
        end = min(len(packet), 40 + payload_len)
        while next_header in (0, 43, 60, 51):
            if len(packet) < pos + 2:
                return None
            hdr_len = (packet[pos + 1] + 1) * 8 if next_header != 51 else (packet[pos + 1] + 2) * 4
            next_header = packet[pos]
            pos += hdr_len
        if next_header == 44:
            if len(packet) < pos + 8:
                return None
            next_header = packet[pos]
            pos += 8
        return next_header, src, dst, packet[pos:end]
    return None


def fmt_ts(ts):
    return dt.datetime.fromtimestamp(ts, dt.timezone.utc).strftime("%Y-%m-%dT%H:%M:%SZ")


def main():
    ap = argparse.ArgumentParser(description=__doc__)
    ap.add_argument("pcap")
    ap.add_argument("--start", type=float, help="start epoch (UTC)")
    ap.add_argument("--end", type=float, help="end epoch (UTC)")
    ap.add_argument("--top", type=int, default=0, help="show only N largest flows")
    args = ap.parse_args()

    flows = collections.Counter()
    flow_pkts = collections.Counter()
    local_ips = collections.Counter()
    names = {IPPROTO_TCP: "tcp", IPPROTO_UDP: "udp", IPPROTO_ICMP: "icmp", IPPROTO_ICMPV6: "icmpv6"}
    first = last = None
    total = 0
    arp = 0
    non_ip = 0
    flow_first = {}
    flow_last = {}
    for ts, linktype, frame in read_pcap(args.pcap):
        if args.start is not None and ts < args.start:
            continue
        if args.end is not None and ts > args.end:
            continue
        total += 1
        first = ts if first is None else min(first, ts)
        last = ts if last is None else max(last, ts)
        if linktype == LINKTYPE_ETHERNET and len(frame) >= 14 and frame[12:14] == b"\x08\x06":
            arp += 1
        parsed = parse_ip(l3_from_frame(linktype, frame))
        if not parsed:
            non_ip += 1
            continue
        proto, src, dst, payload = parsed
        sport, dport = decode_l4(proto, payload)
        if sport is None:
            key = (src, "-", dst, "-", names.get(proto, str(proto)))
        else:
            key = (src, str(sport), dst, str(dport), names.get(proto, str(proto)))
        flows[key] += len(frame)
        flow_pkts[key] += 1
        flow_first.setdefault(key, ts)
        flow_last[key] = ts
        local_ips[src] += 1
        local_ips[dst] += 1

    print(f"file: {args.pcap}")
    print(f"packets: {total}  (arp frames: {arp}, non-IPv4/6 frames: {non_ip})")
    if first is not None:
        print(f"time_range_utc: {fmt_ts(first)} .. {fmt_ts(last)}")
        print(f"time_range_epoch: {first:.6f} .. {last:.6f}")
    print("")
    print("flows (src sport -> dst dport proto): packets, bytes, first..last UTC")
    rows = sorted(flows.items(), key=lambda kv: kv[1], reverse=True)
    if args.top:
        rows = rows[: args.top]
    for key, byte_n in rows:
        src, sport, dst, dport, proto = key
        print(
            f"{src}:{sport} -> {dst}:{dport} {proto}: {flow_pkts[key]} pkts, {byte_n} bytes, "
            f"{fmt_ts(flow_first[key])} .. {fmt_ts(flow_last[key])}"
        )
    print("")
    print("IP address packet counts:")
    for ip, count in local_ips.most_common():
        print(f"  {ip}: {count}")


if __name__ == "__main__":
    try:
        main()
    except Exception as exc:  # pragma: no cover - CLI diagnostics
        print(f"error: {exc}", file=sys.stderr)
        sys.exit(1)
