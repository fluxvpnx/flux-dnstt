# Flux Dnstt · Protocolo Flux

Execute `flux` para abrir o [menu unificado](../ztun/README.md) que gerencia o serviço `flux-dnstt.service` em `/opt/flux-protocol`. A distribuição completa é gerada por `../ztun/scripts/build.sh feat-flux-protocol`. As instruções abaixo também atendem ao servidor independente.

Implementação em **Odin puro** do servidor `slowdns` (binário Linux estático `musl` para `amd64` e `arm64`, sem dependências de Go ou glibc). Drop-in replacement 100% compatível com o cliente **Flux (Odin)**, clientes **DNSTT padrão**, **HTTP Custom** (quando `SLOWDNS_HCAUTH_*` estiver configurado) e o instalador `install.sh` / `slowdns.service`.

> O código Go anterior foi arquivado em [`dnstt-legacy-go/`](dnstt-legacy-go/) apenas como referência histórica.

## Arquitetura de Pacotes (Odin)

| Pacote Odin | Responsabilidade |
|---|---|
| `cmd/slowdns` | CLI flags, `-gen-key`, socket UDP dual-stack (`[::]:53`, `IPV6_V6ONLY=0`), loops zero-alloc `recv_loop`/`send_loop`, resposta direta para `NXDOMAIN`/`QTYPE=A`, `fragment_handler` (admissão ST/FT/Compact-DNSKEY), orquestração KCP → Noise NK → `warmup` / `bond` / `libs:smux` → upstream TCP |
| `dns` | Parser/encoder RFC 1035 com compressão e fast-path zero-alloc (`encode_response_fast_into`), 15+ modos RR (`TXT`, `NULL`, `Base64-NULL`, `ST/FT`, `DNSKEY` Standard/Compact, `HTTPS/RX`, `SVCB/VX`, `OPENPGPKEY/HC`, `Private 65280/TU`, `NIMLOC/LC`, `SINK/BX`, `CNAME`, `MX`, `SRV`, `NS`) e hints `1-<maxQ>-<mtu>` |
| `fragment` | Codec base32 estrito para ST (`1...`), Compact-DNSKEY (`0...`) e FT (`8...`), remontador em anel de 512 slots e poll MTU hints |
| `diagnostics` | Probes `_p.<domain>` (`p0`/`p1`/`p2`) autenticados via HMAC-SHA256, padding EDNS0 e rate limiters (`1 MiB/s` e `128 req/s`) |
| `turbotunnel` | `Client_ID` (8B), `Peer_Key` POD comparável, `Client_Map` com expiração por min-heap, deduplicação de PUSH KCP `(conv, sn)`, descarte de segmentos confirmados por `peer_una`, clamping `ObserveAndClampIncoming` (`wireInFlight + 36` preservando `wnd=0`) e slab pool de pacotes sem alocação no hot path |
| `kcp` | Motor ARQ KCP compatível 1:1 com `kcp-go/v5` (RFC 6298 RTT assimétrico, SACK/UNA, fast/early retransmit, `SetNoDelay(0, 75, 8, 1)`, `SetWindowSize(1024, 1024)`, `maxKCPClientMTU=1150`), listener multi-sessão com timer compartilhado e sleep em repouso para modos ociosos |
| `noise` | `Noise_NK_25519_ChaChaPoly_BLAKE2s` (prologue `"dnstt 2020-04-13"`), streaming `Socket`, `CloseWrite` / `PeerEOF`, payloads estendidos (`dnstt-limits/1`, `dnstt-bond/1`, `dnstt-calibration/1`, `dnstt-txt-short/1`) |
| `hcauth` | Verificação de certificados `HCA1` (106B) e atestação mútua Ed25519 `hc-slowdns-proof/v2` vinculada ao handshake hash Noise (`AuthNone` / `AuthOptional` / `AuthHCRelease`), sem embutir chaves proprietárias |
| `bond` | Bonding multi-lane (2–8 lanes) round-robin striped com header de 34 bytes, `ReadyAckByte = 0x01`, chunks de até `8192B` e `LANE_POOL_DEPTH = 32` |
| `warmup` | Protocolo de calibração echo (2 blocos de `4096B` + confirmação `0x01`) |
| `sockbuf` | Ajuste de `SO_RCVBUF` / `SO_SNDBUF` no Linux (`>= 1 MiB`) |

## Build & Test

Requer `odin` (`~/.local/bin/odin`) e `zig` (`~/.local/opt/zig/zig`) para linkagem estática musl.

```bash
# Gerar binários estáticos musl (amd64 + arm64 + install.sh + tarball) em dist/slowdns-server/<versão>/
./build.sh feat-slowdns-odin

# Executar todas as suítes unitárias e de interoperabilidade com memory tracking (0 leaks)
for pkg in dns fragment diagnostics turbotunnel hcauth noise warmup kcp bond; do
  odin test "protocols/server/slowdns/$pkg" \
    -collection:slowdns=protocols/server/slowdns \
    -collection:libs=libs/odin \
    -define:ODIN_TEST_TRACK_MEMORY=true
done

odin test protocols/server/slowdns/cmd/slowdns \
  -collection:slowdns=protocols/server/slowdns \
  -collection:libs=libs/odin \
  -collection:protocols=protocols \
  -define:ODIN_TEST_TRACK_MEMORY=true \
  -define:ODIN_TEST_THREADS=1
```

## Instalador Linux (systemd)

O script [install.sh](install.sh) instala o binário em `/opt/slowdns`, gera as chaves Curve25519 (`server.key` / `server.pub`), configura `slowdns.service` (com `CT --notrack` na porta UDP 53 quando suportado pelo kernel) e cria o atalho `slowdns-ctl`:

```bash
# Menu interativo (domínio padrão: ns.projectflux.com.br)
sudo bash install.sh

# Instalação direta não interativa na porta 53
sudo bash install.sh install --domain ns.projectflux.com.br --port 53 --upstream 127.0.0.1:22 -y
```

## Usage

```bash
# Generate Curve25519 Noise server keypair
./slowdns -gen-key -privkey-file server.key -pubkey-file server.pub

# Run server (auto mode enables all 15 SlowDNS/RFC modes: TXT, NULL, Base64-NULL, ST/FT, DNSKEY Standard/Compact, HTTPS/RX, SVCB/VX, HC/OPENPGPKEY, TU/65280, LC/NIMLOC, BX/SINK, CNAME, MX, SRV)
./slowdns -udp :53 -privkey-file server.key t.example.com 127.0.0.1:8000
```

### CLI Flags

- `-udp ADDR`: UDP address to listen on (required when serving)
- `-privkey HEX`: server private key (64 hex digits)
- `-privkey-file PATH`: read server private key from file (or write with `-gen-key`)
- `-pubkey-file PATH`: with `-gen-key`, write server public key to file
- `-mtu N`: maximum DNS response size (default `1232`; IPv4 auto-upgrades to `1380` without limits label when recursive resolver announces EDNS `>= 1472`)
- `-record-type MODE`: `auto` (all 15 modes), `1-6` (`1`=TXT, `2`=NULL/Base64-NULL, `3`=ST/FT, `4`=DNSKEY Standard/Compact, `5`=HTTPS/RX, `6`=SVCB/VX), `hc`/`13` (OPENPGPKEY), `tu`/`12` (Private 65280), `bx`/`14` (SINK), `lc`/`15` (NIMLOC), `cname`, `mx`, `srv`, or `ns`
- `-upstream HOST:PORT`: send every stream to a fixed address; used only by the offline-update server (`off.projectflux.com.br`), VPN servers stay native-only
- `-diagnostics`: enable bounded `_p.<domain>` dummy DNS path probes
- `-gen-key`: generate a Curve25519 keypair and exit

### Optional `hcauth` Mutual Attestation Configuration

Proprietary third-party keys are intentionally not embedded in source code. By default, when no `SLOWDNS_HCAUTH_*` environment variables are set, standard Noise NK handshakes (`AuthNone`) are accepted. To enable `hc-release/2` mutual Ed25519 attestation with your own CA/keypair:

- `SLOWDNS_HCAUTH_ROOT_PUB`: 64-hex-char Ed25519 root public key (32 bytes)
- `SLOWDNS_HCAUTH_CERT`: 212-hex-char `HCA1` server certificate (106 bytes)
- `SLOWDNS_HCAUTH_PRIVKEY`: 64- or 128-hex-char Ed25519 server seed/private key
- `SLOWDNS_HCAUTH_REQUIRED=1`: strictly require `hc-release/2` mutual attestation (and fail startup if variables are missing); when unset (`0`) while `SLOWDNS_HCAUTH_*` are provided, dual-mode `AuthOptional` accepts both `hc-release/2` and standard Noise NK clients
