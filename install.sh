#!/usr/bin/env bash
# ==============================================================================
#  Flux DNSTT — Script de Instalação Automática 1-Liner
# ==============================================================================
#
# Uso:
#   curl -sSL https://raw.githubusercontent.com/fluxvpnx/flux-dnstt/refs/heads/main/install.sh | sudo bash
#   ou:
#   wget -qO- https://raw.githubusercontent.com/fluxvpnx/flux-dnstt/refs/heads/main/install.sh | sudo bash
#
# ==============================================================================

set -euo pipefail

# ── Configurações ──────────────────────────────────────────────────────────────
GITHUB_REPO="${GITHUB_REPO:-"fluxvpnx/flux-dnstt"}"
BRANCH="${BRANCH:-"main"}"

INSTALL_DIR="/opt/flux-dnstt"
BIN_LINK="/usr/local/bin/flux-dnstt-menu"
ALT_LINK="/usr/local/bin/flux-dnstt"

# ── Idioma (pt / en / es) ─────────────────────────────────────────────────────
LANGUAGE_FILE="${FLUX_DNSTT_LANGUAGE_FILE:-/etc/flux-dnstt/menu-language}"
MENU_LANGUAGE=pt
valid_language() { [[ "$1" == pt || "$1" == en || "$1" == es ]]; }
msg() {
    case "$MENU_LANGUAGE" in
        en) printf '%s' "$2" ;;
        es) printf '%s' "$3" ;;
        *)  printf '%s' "$1" ;;
    esac
}
choose_language() {
    local saved="" selected=""
    if [[ -r "$LANGUAGE_FILE" ]]; then
        IFS= read -r saved < "$LANGUAGE_FILE" || true
        if valid_language "$saved"; then MENU_LANGUAGE="$saved"; fi
    fi
    if [[ -n "${FLUX_DNSTT_LANGUAGE:-}" ]]; then
        if ! valid_language "$FLUX_DNSTT_LANGUAGE"; then
            printf '%s\n' 'Idioma / Language: pt, en, es' >&2
            return 1
        fi
        MENU_LANGUAGE="$FLUX_DNSTT_LANGUAGE"
    elif [[ -t 1 ]] && { exec 3<> /dev/tty; } 2>/dev/null; then
        while true; do
            printf '\nIdioma / Language\n  [1] Português\n  [2] English\n  [3] Español\n' >&3
            printf '%s [%s] › ' "$(msg 'Escolha (Enter: manter)' 'Choose (Enter: keep)' 'Elija (Enter: mantener)')" "$MENU_LANGUAGE" >&3
            IFS= read -r -u 3 selected || break
            case "$selected" in
                '')   break ;;
                1|pt) MENU_LANGUAGE=pt; break ;;
                2|en) MENU_LANGUAGE=en; break ;;
                3|es) MENU_LANGUAGE=es; break ;;
                *)    printf '%s\n' "$(msg 'Opção inválida.' 'Invalid option.' 'Opción no válida.')" >&3 ;;
            esac
        done
        exec 3>&-
    fi
}
save_language() {
    local parent temporary
    parent="$(dirname -- "$LANGUAGE_FILE")"
    mkdir -p -- "$parent"
    temporary="$(mktemp "${LANGUAGE_FILE}.tmp.XXXXXX")"
    if ! printf '%s\n' "$MENU_LANGUAGE" > "$temporary" || ! chmod 644 "$temporary" || ! mv -f -- "$temporary" "$LANGUAGE_FILE"; then
        rm -f -- "$temporary"
        return 1
    fi
}
choose_language

# ── Cores ──────────────────────────────────────────────────────────────────────
RED='\033[0;31m'
GRN='\033[0;32m'
YLW='\033[1;33m'
BLU='\033[0;34m'
NC='\033[0m'

info()  { echo -e "${BLU}[INFO]${NC}  $*"; }
ok()    { echo -e "${GRN}[ OK ]${NC}  $*"; }
warn()  { echo -e "${YLW}[WARN]${NC}  $*"; }
error() { echo -e "${RED}[ERRO]${NC}  $*" >&2; }
die()   { error "$*"; exit 1; }

# ── Verificação de Root ───────────────────────────────────────────────────────
if [[ $EUID -ne 0 ]]; then
    die "$(msg "Este script precisa ser executado como root (use: sudo bash ou execute como root)." "This script must run as root (use sudo bash or run as root)." "Este script debe ejecutarse como root (use sudo bash o ejecute como root).")"
fi

# ── Detecção de Sistema e Arquitetura ─────────────────────────────────────────
info "$(msg "Detectando sistema operacional e arquitetura..." "Detecting operating system and architecture..." "Detectando el sistema operativo y la arquitectura...")"

OS="$(uname -s)"
if [[ "$OS" != "Linux" ]]; then
    die "$(msg "O Flux DNSTT suporta apenas Linux (detectado: $OS)." "Flux DNSTT only supports Linux (detected: $OS)." "Flux DNSTT solo admite Linux (detectado: $OS).")"
fi

ARCH_RAW="$(uname -m)"
case "$ARCH_RAW" in
    x86_64|amd64)
        ARCH="x86_64"
        ;;
    aarch64|arm64|armv8*)
        ARCH="arm64"
        ;;
    *)
        die "$(msg "Arquitetura não suportada: $ARCH_RAW (suportadas: x86_64 e arm64)." "Unsupported architecture: $ARCH_RAW (supported: x86_64 and arm64)." "Arquitectura no soportada: $ARCH_RAW (soportadas: x86_64 y arm64).")"
        ;;
esac
ok "$(msg "Sistema: Linux ($ARCH)" "System: Linux ($ARCH)" "Sistema: Linux ($ARCH)")"

# ── Detecção de Instalação Existente ──────────────────────────────────────────
IS_UPDATE=false
WAS_RUNNING=false

if [[ -x "${INSTALL_DIR}/flux-dnstt" ]]; then
    IS_UPDATE=true
    info "$(msg "Instalação existente detectada em ${INSTALL_DIR} — atualizando binários..." "Existing installation detected at ${INSTALL_DIR} — updating binaries..." "Instalación existente detectada en ${INSTALL_DIR} — actualizando binarios...")"
fi

if systemctl is-active --quiet flux-dnstt 2>/dev/null; then
    WAS_RUNNING=true
    info "$(msg "O serviço 'flux-dnstt' está em execução no momento." "The 'flux-dnstt' service is currently running." "El servicio 'flux-dnstt' está en ejecución.")"
fi

# ── Verificação de Dependências (curl ou wget) ────────────────────────────────
DL_CMD=""
if command -v curl >/dev/null 2>&1; then
    DL_CMD="curl -fsSL -o"
elif command -v wget >/dev/null 2>&1; then
    DL_CMD="wget -q -O"
else
    die "$(msg "Nem 'curl' nem 'wget' foram encontrados. Instale um deles antes de prosseguir." "Neither 'curl' nor 'wget' was found. Install one before continuing." "No se encontró 'curl' ni 'wget'. Instale uno antes de continuar.")"
fi

# ── Download dos Binários via Raw GitHub ──────────────────────────────────────
RAW_BASE_URL="https://raw.githubusercontent.com/${GITHUB_REPO}/refs/heads/${BRANCH}"
info "$(msg "Baixando binários compilados do repositório ($GITHUB_REPO)..." "Downloading compiled binaries from the repository ($GITHUB_REPO)..." "Descargando binarios compilados del repositorio ($GITHUB_REPO)...")"

mkdir -p "$INSTALL_DIR"

SERVER_URL="${RAW_BASE_URL}/flux-dnstt-${ARCH}"
MENU_URL="${RAW_BASE_URL}/menu-${ARCH}"

info "$(msg "Baixando flux-dnstt-$ARCH de $SERVER_URL..." "Downloading flux-dnstt-$ARCH from $SERVER_URL..." "Descargando flux-dnstt-$ARCH de $SERVER_URL...")"
if ! $DL_CMD "${INSTALL_DIR}/flux-dnstt.tmp" "$SERVER_URL"; then
    rm -f "${INSTALL_DIR}/flux-dnstt.tmp"
    die "$(msg "Falha ao baixar flux-dnstt-$ARCH de: $SERVER_URL" "Failed to download flux-dnstt-$ARCH from: $SERVER_URL" "Error al descargar flux-dnstt-$ARCH de: $SERVER_URL")"
fi
mv -f "${INSTALL_DIR}/flux-dnstt.tmp" "${INSTALL_DIR}/flux-dnstt"

info "$(msg "Baixando menu-$ARCH de $MENU_URL..." "Downloading menu-$ARCH from $MENU_URL..." "Descargando menu-$ARCH de $MENU_URL...")"
if ! $DL_CMD "${INSTALL_DIR}/menu.tmp" "$MENU_URL"; then
    rm -f "${INSTALL_DIR}/menu.tmp"
    die "$(msg "Falha ao baixar menu-$ARCH de: $MENU_URL" "Failed to download menu-$ARCH from: $MENU_URL" "Error al descargar menu-$ARCH de: $MENU_URL")"
fi
mv -f "${INSTALL_DIR}/menu.tmp" "${INSTALL_DIR}/menu"

# ── Permissões e Links Simbólicos ─────────────────────────────────────────────
chmod +x "${INSTALL_DIR}/flux-dnstt" "${INSTALL_DIR}/menu"
ok "$(msg "Permissões de execução aplicadas." "Executable permissions applied." "Permisos de ejecución aplicados.")"

ln -sf "${INSTALL_DIR}/menu" "$BIN_LINK"
ln -sf "${INSTALL_DIR}/menu" "$ALT_LINK"
ok "$(msg "Atalhos criados em $BIN_LINK e $ALT_LINK" "Shortcuts created at $BIN_LINK and $ALT_LINK" "Accesos directos creados en $BIN_LINK y $ALT_LINK")"
save_language

# ── Validação de Glue AAAA (IPv6) ─────────────────────────────────────────────
check_aaaa_glue_warning() {
    local env_file="" domain=""
    for f in /etc/flux-protocol/dnstt.env /etc/flux-dnstt/config.env; do
        if [[ -r "$f" ]]; then
            env_file="$f"
            break
        fi
    done
    [[ -z "$env_file" ]] && return 0
    domain="$(grep -E '^FLUX_DNSTT_DOMAIN=' "$env_file" 2>/dev/null | head -n1 | cut -d= -f2- | tr -d "\"' \r" || true)"
    [[ -z "$domain" ]] && return 0
    command -v getent >/dev/null 2>&1 || return 0
    local published_v6 local_v6 addr
    published_v6="$(getent ahostsv6 "$domain" 2>/dev/null | awk '{print $1}' | grep -E ':' | grep -vE '^(::1$|fe80:|fc|fd|ff)' | sort -u || true)"
    [[ -z "$published_v6" ]] && return 0
    local_v6="$(ip -6 addr show scope global 2>/dev/null | awk '/inet6/ {split($2,a,"/"); print a[1]}' | sort -u || true)"
    while IFS= read -r addr; do
        [[ -z "$addr" ]] && continue
        if ! grep -Fxq "$addr" <<< "$local_v6"; then
            warn "$(msg \
                "Aviso DNS: ${domain} publica AAAA (${addr}) não encontrado nesta VPS — resolvers podem tentar IPv6 sem resposta e degradar o SlowDNS em >90%. Remova o AAAA ou habilite IPv6 na VPS." \
                "DNS warning: ${domain} publishes AAAA (${addr}) not found on this VPS — resolvers may try unreachable IPv6 and degrade SlowDNS by >90%. Remove the AAAA record or enable IPv6 on this VPS." \
                "Aviso DNS: ${domain} publica AAAA (${addr}) no encontrado en esta VPS — los resolvers pueden intentar IPv6 sin respuesta y degradar SlowDNS en >90%. Elimine el registro AAAA o habilite IPv6 en la VPS.")"
            break
        fi
    done <<< "$published_v6"
}

# ── Reinício Automático em Atualizações/Reinstalação ──────────────────────────
if $IS_UPDATE || $WAS_RUNNING; then
    if [[ -f "/etc/systemd/system/flux-dnstt.service" ]]; then
        info "$(msg "Atualização detectada. Reiniciando serviço 'flux-dnstt'..." "Update detected. Restarting 'flux-dnstt'..." "Actualización detectada. Reiniciando 'flux-dnstt'...")"
        systemctl daemon-reload 2>/dev/null || true
        if systemctl restart flux-dnstt 2>/dev/null; then
            ok "$(msg "Serviço 'flux-dnstt' reiniciado com sucesso!" "Service 'flux-dnstt' restarted successfully!" "¡Servicio 'flux-dnstt' reiniciado correctamente!")"
            check_aaaa_glue_warning || true
        else
            warn "$(msg "Não foi possível reiniciar 'flux-dnstt' automaticamente. Verifique: systemctl status flux-dnstt" "Could not restart 'flux-dnstt' automatically. Check: systemctl status flux-dnstt" "No se pudo reiniciar 'flux-dnstt' automáticamente. Revise: systemctl status flux-dnstt")"
        fi
    fi
fi

# ── Finalização ───────────────────────────────────────────────────────────────
echo ""
echo -e "${GRN}==============================================================${NC}"
echo -e "${GRN}$(msg "    Flux DNSTT instalado com sucesso em ${INSTALL_DIR}!    " "    Flux DNSTT installed successfully at ${INSTALL_DIR}!    " "    ¡Flux DNSTT instalado correctamente en ${INSTALL_DIR}!    ")${NC}"
echo -e "${GRN}==============================================================${NC}"
echo ""
echo "$(msg "Para iniciar e gerenciar o Flux DNSTT, digite:" "To start and manage Flux DNSTT, run:" "Para iniciar y administrar Flux DNSTT, ejecute:")"
echo -e "  ${BLU}flux-dnstt-menu${NC}  $(msg "(ou simplesmente: flux-dnstt)" "(or simply: flux-dnstt)" "(o simplemente: flux-dnstt)")"
echo ""
