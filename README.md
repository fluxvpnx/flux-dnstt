# Flux DNSTT (`flux-dnstt`)

Servidor SlowDNS/DNSTT de alta performance escrito em Odin puro (binários estáticos Linux `x86_64` e `arm64`, zero dependências externas), com menu interativo e autorização de VPS via `ztun-auth.projectflux.com.br`.

## Instalação rápida (1-liner)

```bash
curl -sSL https://raw.githubusercontent.com/fluxvpnx/flux-dnstt/refs/heads/main/install.sh | sudo bash
```

Ou com `wget`:

```bash
wget -qO- https://raw.githubusercontent.com/fluxvpnx/flux-dnstt/refs/heads/main/install.sh | sudo bash
```

## Uso

Após instalar, abra o menu interativo:

```bash
flux-dnstt-menu
```

Na opção **[1] Iniciar serviço**, informe:
- **Porta UDP do DNSTT** (`53` por padrão — pressione Enter para usar `53`)
- **Porta do SSH local** (`22` por padrão — pressione Enter para usar `22`)
- **Domínio NS** (ex.: `ns.seudominio.com`)

O menu gera automaticamente o par de chaves (`/opt/flux-dnstt/server.key` / `server.pub`), configura o serviço `systemd` (`flux-dnstt.service`), inicia o servidor e exibe a **Chave Pública** pronta para uso no app/painel Flux.

### Comandos diretos

```bash
flux-dnstt-menu start --udp-port 53 --ssh-port 22 --domain ns.seudominio.com
flux-dnstt-menu stop
flux-dnstt-menu restart
flux-dnstt-menu status
flux-dnstt-menu logs
flux-dnstt-menu pubkey
```

## Requisitos

- Linux `x86_64` ou `arm64` com `systemd`
- IP público autorizado em `ztun-auth.projectflux.com.br`
