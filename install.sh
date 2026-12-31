#!/usr/bin/env bash
# ==============================================================================
#  Flux DNSTT — Instalador Oficial (Linux x86_64 / arm64)
# ==============================================================================
#  Uso:
#    curl -fsSL https://raw.githubusercontent.com/fluxvpnx/flux-dnstt/refs/heads/main/install.sh | bash
# ==============================================================================
set -Eeuo pipefail

GITHUB_REPO="${GITHUB_REPO:-"fluxvpnx/flux-dnstt"}"
BRANCH="${BRANCH:-"main"}"
VERSION='2.3.0'
if [[ "$VERSION" == *FLUX_VERSION* || -z "$VERSION" ]]; then VERSION='2.3.0'; fi

INSTALL_DIR="/opt/flux-dnstt"
BIN_LINK="/usr/local/bin/flux-dnstt-menu"
ALT_LINK="/usr/local/bin/flux-dnstt"
LANGUAGE_FILE="${FLUX_DNSTT_LANGUAGE_FILE:-/etc/flux-dnstt/menu-language}"

# ── Terminal UI (matches the Flux visual language) ───────────────────────────
UI_TTY=0
if [[ -t 1 ]]; then UI_TTY=1; fi
UI_COLOR=0
if (( UI_TTY )) && [[ -z "${NO_COLOR:-}" && "${TERM:-}" != "dumb" ]]; then UI_COLOR=1; fi
UI_UNI=0
if [[ "${TERM:-}" != "dumb" ]]; then
    _loc="${LC_ALL:-${LC_CTYPE:-${LANG:-}}}"
    if [[ "$_loc" == *[Uu][Tt][Ff]-8* || "$_loc" == *[Uu][Tt][Ff]8* ]] || { (( UI_TTY )) && [[ -z "$_loc" ]]; }; then
        UI_UNI=1
    fi
fi
UI_W=60
_cols=''
if [[ -t 1 ]]; then
    _cols="$(stty size </dev/tty 2>/dev/null | awk '{print $2}' || true)"
fi
if [[ "$_cols" =~ ^[0-9]+$ ]] && (( _cols > 0 )); then
    UI_W=$_cols
elif [[ "${COLUMNS:-}" =~ ^[0-9]+$ ]] && (( COLUMNS > 0 )); then
    UI_W=$COLUMNS
fi
if (( UI_W > 60 )); then UI_W=60; fi
if (( UI_W < 36 )); then UI_W=36; fi
UI_MARGIN='  '
if (( UI_W < 48 )); then UI_MARGIN=' '; fi
UI_INNER=$(( UI_W - 2 - 2 * ${#UI_MARGIN} ))

if (( UI_COLOR )); then
    C_RST=$'\033[0m'; C_BRD=$'\033[90m'; C_TTL=$'\033[1;36m'; C_VAL=$'\033[1m'
    C_MUT=$'\033[90m'; C_OK=$'\033[32m'; C_WRN=$'\033[33m'; C_BAD=$'\033[31m'
else
    C_RST=''; C_BRD=''; C_TTL=''; C_VAL=''; C_MUT=''; C_OK=''; C_WRN=''; C_BAD=''
fi
if (( UI_UNI )); then
    B_TL='╭'; B_TR='╮'; B_BL='╰'; B_BR='╯'; B_ML='├'; B_MR='┤'; B_H='─'; B_V='│'
    I_OK='✓'; I_RUN='◌'; I_DOT='●'; I_BUL='·'; I_ARR='›'; I_WRN='!'; I_BAD='✗'
else
    B_TL='+'; B_TR='+'; B_BL='+'; B_BR='+'; B_ML='+'; B_MR='+'; B_H='-'; B_V='|'
    I_OK='+'; I_RUN='*'; I_DOT='*'; I_BUL='-'; I_ARR='>'; I_WRN='!'; I_BAD='x'
fi

ui_len() {
    LC_ALL=C awk -v s="$1" 'BEGIN{ gsub(/\033\[[0-9;]*m/, "", s); gsub(/[\200-\277]/, "", s); print length(s) }'
}
ui_rep() {
    local ch="$1" n="$2"
    if (( n <= 0 )); then printf '%s' ''; return 0; fi
    LC_ALL=C awk -v ch="$ch" -v n="$n" 'BEGIN{ for (i=0; i<n; i++) printf "%s", ch }'
}
ui_rule() {
    local l="$1" r="$2" title="${3:-}" fd="${4:-1}"
    local span=$(( UI_W - 2 )) mlen=${#UI_MARGIN}
    if [[ -z "$title" ]]; then
        printf '%s%s%s%s%s\n' "$C_BRD" "$l" "$(ui_rep "$B_H" "$span")" "$r" "$C_RST" >&"$fd"
        return 0
    fi
    local tlen end_n
    tlen=$(ui_len "$title")
    end_n=$(( span - mlen - tlen - 2 ))
    if (( end_n < 1 )); then
        printf '%s%s%s%s%s\n' "$C_BRD" "$l" "$(ui_rep "$B_H" "$span")" "$r" "$C_RST" >&"$fd"
        return 0
    fi
    printf '%s%s%s%s %s%s%s %s%s%s%s\n' \
        "$C_BRD" "$l" "$(ui_rep "$B_H" "$mlen")" "$C_RST" \
        "$C_TTL" "$title" "$C_RST" \
        "$C_BRD" "$(ui_rep "$B_H" "$end_n")" "$r" "$C_RST" >&"$fd"
}
ui_row_split() {
    local left="$1" lc="$2" right="$3" rc="$4" fd="${5:-1}"
    local ll rl gap
    ll=$(ui_len "$left")
    rl=$(ui_len "$right")
    gap=$(( UI_INNER - ll - rl ))
    if (( gap < 1 )); then
        ui_row "$left" "$lc" "$fd"
        if [[ -n "$right" ]]; then ui_row "$right" "$rc" "$fd"; fi
        return 0
    fi
    printf '%s%s%s%s%s%s%s%s%s%s%s%s%s%s\n' \
        "$C_BRD" "$B_V" "$C_RST" "$UI_MARGIN" \
        "$lc" "$left" "$C_RST" "$(ui_rep ' ' "$gap")" \
        "$rc" "$right" "$C_RST" "$UI_MARGIN" "$C_BRD" "$B_V$C_RST" >&"$fd"
}
ui_row() {
    local text="$1" tc="${2:-}" fd="${3:-1}"
    local line ll pad
    if [[ -z "$text" ]]; then
        printf '%s%s%s%s%s%s%s%s\n' \
            "$C_BRD" "$B_V" "$C_RST" "$UI_MARGIN" "$(ui_rep ' ' "$UI_INNER")" "$UI_MARGIN" "$C_BRD" "$B_V$C_RST" >&"$fd"
        return 0
    fi
    while IFS= read -r line; do
        ll=$(ui_len "$line")
        pad=$(( UI_INNER - ll ))
        if (( pad < 0 )); then pad=0; fi
        printf '%s%s%s%s%s%s%s%s%s%s%s\n' \
            "$C_BRD" "$B_V" "$C_RST" "$UI_MARGIN" \
            "$tc" "$line" "$C_RST" "$(ui_rep ' ' "$pad")" \
            "$UI_MARGIN" "$C_BRD" "$B_V$C_RST" >&"$fd"
    done < <(LC_ALL=C awk -v s="$text" -v w="$UI_INNER" '
        function ulen(t,   c) { c=t; gsub(/[\200-\277]/, "", c); return length(c) }
        function flush_long(tok,   i, ch, acc, n) {
            acc=""; n=length(tok)
            for (i=1; i<=n; i++) {
                ch=substr(tok, i, 1)
                if (ch !~ /[\200-\277]/ && ulen(acc) >= w) { print acc; acc=ch }
                else { acc=acc ch }
            }
            return acc
        }
        BEGIN {
            n=split(s, words, /[[:space:]]+/)
            line=""
            for (i=1; i<=n; i++) {
                if (words[i] == "") continue
                if (ulen(words[i]) > w) {
                    if (line != "") { print line; line="" }
                    line=flush_long(words[i])
                } else if (line == "") {
                    line=words[i]
                } else if (ulen(line) + 1 + ulen(words[i]) <= w) {
                    line=line " " words[i]
                } else {
                    print line
                    line=words[i]
                }
            }
            if (line != "") print line
        }')
}
ui_field() {
    local label="$1" val="$2" vc="${3:-$C_VAL}" fd="${4:-1}"
    local lw=15
    if (( UI_INNER < 34 )); then lw=0; fi
    local ll
    ll=$(ui_len "$label")
    if (( lw == 0 || ll + 2 > lw )); then
        ui_row "$label" "$C_MUT" "$fd"
        ui_row "  $val" "$vc" "$fd"
        return 0
    fi
    local vw=$(( UI_INNER - lw )) first=1 part pl pad lpad
    lpad=$(( lw - ll ))
    while IFS= read -r part; do
        pl=$(ui_len "$part")
        pad=$(( vw - pl ))
        if (( pad < 0 )); then pad=0; fi
        if (( first )); then
            printf '%s%s%s%s%s%s%s%s%s%s%s%s%s%s\n' \
                "$C_BRD" "$B_V" "$C_RST" "$UI_MARGIN" \
                "$C_MUT" "$label" "$C_RST" "$(ui_rep ' ' "$lpad")" \
                "$vc" "$part" "$C_RST" "$(ui_rep ' ' "$pad")" \
                "$UI_MARGIN" "$C_BRD$B_V$C_RST" >&"$fd"
            first=0
        else
            printf '%s%s%s%s%s%s%s%s%s%s%s\n' \
                "$C_BRD" "$B_V" "$C_RST" "$UI_MARGIN" \
                "$(ui_rep ' ' "$lw")" \
                "$vc" "$part" "$C_RST" "$(ui_rep ' ' "$pad")" \
                "$UI_MARGIN" "$C_BRD$B_V$C_RST" >&"$fd"
        fi
    done < <(LC_ALL=C awk -v s="$val" -v w="$vw" '
        function ulen(t,   c) { c=t; gsub(/[\200-\277]/, "", c); return length(c) }
        BEGIN {
            if (ulen(s) <= w) { print s; exit }
            acc=""; n=length(s)
            for (i=1; i<=n; i++) {
                ch=substr(s, i, 1)
                if (ch !~ /[\200-\277]/ && ulen(acc) >= w) { print acc; acc=ch }
                else { acc=acc ch }
            }
            if (acc != "") print acc
        }')
}
ui_opt() {
    local num="$1" label="$2" tag="${3:-}" fd="${4:-1}"
    local left="[$num] $label"
    local ll tl gap
    ll=$(ui_len "$left")
    tl=$(ui_len "$tag")
    gap=$(( UI_INNER - ll - tl ))
    if [[ -n "$tag" ]] && (( gap >= 2 )); then
        printf '%s%s%s%s%s[%s]%s %s%s%s%s%s%s%s%s%s%s\n' \
            "$C_BRD" "$B_V" "$C_RST" "$UI_MARGIN" \
            "$C_TTL" "$num" "$C_RST" "$C_VAL" "$label" "$C_RST" \
            "$(ui_rep ' ' "$gap")" "$C_OK" "$tag" "$C_RST" \
            "$UI_MARGIN" "$C_BRD" "$B_V$C_RST" >&"$fd"
    else
        local pad=$(( UI_INNER - ll ))
        if (( pad < 0 )); then pad=0; fi
        printf '%s%s%s%s%s[%s]%s %s%s%s%s%s%s%s\n' \
            "$C_BRD" "$B_V" "$C_RST" "$UI_MARGIN" \
            "$C_TTL" "$num" "$C_RST" "$C_VAL" "$label" "$C_RST" \
            "$(ui_rep ' ' "$pad")" "$UI_MARGIN" "$C_BRD" "$B_V$C_RST" >&"$fd"
    fi
}
ui_step_begin() {
    if (( UI_TTY )); then
        printf '\r\033[2K  %s%s%s  %s...' "$C_TTL" "$I_RUN" "$C_RST" "$1"
    fi
}
ui_step_ok() {
    local text="$1" detail="${2:-}"
    if (( UI_TTY )); then printf '\r\033[2K'; fi
    if [[ -n "$detail" ]]; then
        printf '  %s%s%s  %s %s%s%s\n' "$C_OK" "$I_OK" "$C_RST" "$text" "$C_MUT" "$detail" "$C_RST"
    else
        printf '  %s%s%s  %s\n' "$C_OK" "$I_OK" "$C_RST" "$text"
    fi
}
ui_step_sub() {
    local name="$1" size="$2" tag="$3"
    printf '       %s%s%s %-22s %s%-8s%s %s%s %s%s\n' \
        "$C_MUT" "$I_BUL" "$C_RST" "$name" "$C_MUT" "$size" "$C_RST" "$C_OK" "$I_OK" "$tag" "$C_RST"
}
ui_step_info() {
    if (( UI_TTY )); then printf '\r\033[2K'; fi
    printf '  %s%s%s  %s%s%s\n' "$C_MUT" "$I_BUL" "$C_RST" "$C_MUT" "$1" "$C_RST"
}
ui_step_warn() {
    if (( UI_TTY )); then printf '\r\033[2K'; fi
    printf '  %s%s%s  %s%s%s\n' "$C_WRN" "$I_WRN" "$C_RST" "$C_WRN" "$1" "$C_RST" >&2
}
ui_fmt_size() {
    local b="$1"
    LC_ALL=C awk -v b="$b" 'BEGIN{
        if (b >= 1048576) printf "%.1f MB", b/1048576
        else if (b >= 1024) printf "%.0f KB", b/1024
        else printf "%d B", b
    }'
}

# ── Idioma (pt / en / es) ────────────────────────────────────────────────────
MENU_LANGUAGE=pt
valid_language() { [[ "$1" == pt || "$1" == en || "$1" == es ]]; }
msg() {
    case "$MENU_LANGUAGE" in
        en) printf '%s' "$2" ;;
        es) printf '%s' "$3" ;;
        *)  printf '%s' "$1" ;;
    esac
}
die() {
    if (( UI_TTY )); then printf '\r\033[2K' >&2; fi
    printf '  %s%s%s  %s\n' "$C_BAD" "$I_BAD" "$C_RST" "$*" >&2
    exit 1
}

choose_language() {
    local saved="" selected=""
    if [[ -r "$LANGUAGE_FILE" ]]; then
        IFS= read -r saved < "$LANGUAGE_FILE" || true
        if valid_language "$saved"; then MENU_LANGUAGE="$saved"; fi
    fi
    if [[ -n "${FLUX_DNSTT_LANGUAGE:-}" ]]; then
        if ! valid_language "$FLUX_DNSTT_LANGUAGE"; then
            printf 'FLUX_DNSTT_LANGUAGE=pt | en | es\n' >&2
            return 1
        fi
        MENU_LANGUAGE="$FLUX_DNSTT_LANGUAGE"
    elif { exec 3<> /dev/tty; } 2>/dev/null; then
        printf '\n' >&3
        ui_rule "$B_TL" "$B_TR" "" 3
        ui_row_split "FLUX DNSTT" "$C_TTL" "v$VERSION" "$C_MUT" 3
        ui_row "UDP $I_BUL TCP $I_BUL HTTP $I_BUL DoH $I_BUL DoH3 $I_BUL DoT $I_BUL DoQ" "$C_MUT" 3
        ui_rule "$B_ML" "$B_MR" "Idioma / Language" 3
        local _t_pt='' _t_en='' _t_es=''
        case "$MENU_LANGUAGE" in pt) _t_pt="$I_DOT atual" ;; en) _t_en="$I_DOT current" ;; es) _t_es="$I_DOT actual" ;; esac
        ui_opt 1 "Português" "$_t_pt" 3
        ui_opt 2 "English"   "$_t_en" 3
        ui_opt 3 "Español"   "$_t_es" 3
        ui_rule "$B_BL" "$B_BR" "" 3
        printf '\n' >&3
        while true; do
            printf '  %s [%s] %s%s%s ' \
                "$(msg 'Escolha (Enter: manter)' 'Choose (Enter: keep)' 'Elija (Enter: mantener)')" \
                "$MENU_LANGUAGE" "$C_TTL" "$I_ARR" "$C_RST" >&3
            IFS= read -r -u 3 selected || break
            case "$selected" in
                '')   break ;;
                1|pt) MENU_LANGUAGE=pt; break ;;
                2|en) MENU_LANGUAGE=en; break ;;
                3|es) MENU_LANGUAGE=es; break ;;
                *)    ;;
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

# ── Verificação de ambiente ──────────────────────────────────────────────────
if [[ $EUID -ne 0 ]]; then
    die "$(msg "Execute como root (use: sudo bash)." "Run as root (use: sudo bash)." "Ejecute como root (use: sudo bash).")"
fi
OS="$(uname -s)"
if [[ "$OS" != "Linux" ]]; then
    die "$(msg "O Flux DNSTT suporta apenas Linux (detectado: $OS)." "Flux DNSTT only supports Linux (detected: $OS)." "Flux DNSTT solo admite Linux (detectado: $OS).")"
fi
ARCH_RAW="$(uname -m)"
case "$ARCH_RAW" in
    x86_64|amd64)          ARCH="x86_64" ;;
    aarch64|arm64|armv8*)  ARCH="arm64" ;;
    *) die "$(msg "Arquitetura não suportada: $ARCH_RAW (x86_64 / arm64)." "Unsupported architecture: $ARCH_RAW (x86_64 / arm64)." "Arquitectura no soportada: $ARCH_RAW (x86_64 / arm64).")" ;;
esac

fetch_file() {
    local url="$1" dest="$2"
    if command -v curl >/dev/null 2>&1; then
        curl --proto '=https' --proto-redir '=https' -fsSL --retry 3 --connect-timeout 15 --max-time 180 "$url" -o "$dest"
    elif command -v wget >/dev/null 2>&1; then
        wget -q -O "$dest" "$url"
    else
        die "$(msg "Instale curl ou wget antes de continuar." "Install curl or wget before continuing." "Instale curl o wget antes de continuar.")"
    fi
}

WAS_RUNNING=false
if systemctl is-active --quiet flux-dnstt 2>/dev/null; then
    WAS_RUNNING=true
fi

# ── Cabeçalho da instalação ──────────────────────────────────────────────────
printf '\n'
ui_rule "$B_TL" "$B_TR" "$(msg 'Instalação' 'Installation' 'Instalación')"
ui_field "$(msg 'Pacote' 'Package' 'Paquete')" "Flux DNSTT v$VERSION" "$C_TTL"
ui_field "$(msg 'Sistema' 'System' 'Sistema')" "Linux $I_BUL $ARCH" "$C_VAL"
ui_field "$(msg 'Destino' 'Target' 'Destino')" "$INSTALL_DIR" "$C_MUT"
ui_rule "$B_BL" "$B_BR"
printf '\n'

WORK="$(mktemp -d)"
trap 'rm -rf -- "$WORK"' EXIT

RAW_BASE_URL="https://raw.githubusercontent.com/${GITHUB_REPO}/refs/heads/${BRANCH}"
HAS_SHA=false
if command -v sha256sum >/dev/null 2>&1; then
    ui_step_begin "$(msg 'Baixando manifesto SHA-256' 'Downloading SHA-256 manifest' 'Descargando manifiesto SHA-256')"
    if fetch_file "${RAW_BASE_URL}/SHA256SUMS.txt" "$WORK/SHA256SUMS.txt" 2>/dev/null; then
        HAS_SHA=true
    fi
fi

ui_step_ok "$(msg 'Baixando e validando binários' 'Downloading and verifying binaries' 'Descargando y validando binarios')" "($ARCH)"

for item in "flux-dnstt-${ARCH}:flux-dnstt" "menu-${ARCH}:menu"; do
    remote="${item%%:*}"
    local_name="${item##*:}"
    ui_step_begin "$(msg "Baixando $remote" "Downloading $remote" "Descargando $remote")"
    if ! fetch_file "${RAW_BASE_URL}/${remote}" "$WORK/${local_name}"; then
        die "$(msg "Falha ao baixar ${remote}." "Failed to download ${remote}." "Error al descargar ${remote}.")"
    fi
    tag="OK"
    if $HAS_SHA; then
        expected="$(awk -v f="$remote" '$2 == f {print $1}' "$WORK/SHA256SUMS.txt")"
        if [[ -n "$expected" ]]; then
            actual="$(sha256sum "$WORK/${local_name}" | cut -d' ' -f1)"
            if [[ "$actual" != "$expected" ]]; then
                die "$(msg "SHA-256 incorreto para ${remote}." "SHA-256 mismatch for ${remote}." "SHA-256 incorrecto para ${remote}.")"
            fi
            tag="SHA-256"
        fi
    fi
    fbytes=$(wc -c < "$WORK/${local_name}")
    if (( UI_TTY )); then printf '\r\033[2K'; fi
    ui_step_sub "$remote" "$(ui_fmt_size "$fbytes")" "$tag"
done

ui_step_begin "$(msg 'Instalando binários e atalhos' 'Installing binaries and shortcuts' 'Instalando binarios y accesos directos')"
mkdir -p "$INSTALL_DIR"
install -m 0755 "$WORK/flux-dnstt" "${INSTALL_DIR}/.flux-dnstt.new"
mv -f "${INSTALL_DIR}/.flux-dnstt.new" "${INSTALL_DIR}/flux-dnstt"
install -m 0755 "$WORK/menu" "${INSTALL_DIR}/.menu.new"
mv -f "${INSTALL_DIR}/.menu.new" "${INSTALL_DIR}/menu"
ln -sf "${INSTALL_DIR}/menu" "$BIN_LINK"
ln -sf "${INSTALL_DIR}/menu" "$ALT_LINK"
save_language
ui_step_ok "$(msg 'Binários e atalhos instalados' 'Binaries and shortcuts installed' 'Binarios y accesos directos instalados')"

# ── Validação de Glue AAAA (IPv6) ────────────────────────────────────────────
check_aaaa_glue_warning() {
    local env_file="" domain=""
    for f in /etc/flux-protocol/dnstt.env /etc/flux-dnstt/config.env; do
        if [[ -r "$f" ]]; then env_file="$f"; break; fi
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
            ui_step_warn "$(msg \
                "Aviso DNS: ${domain} publica AAAA (${addr}) não encontrado nesta VPS — remova o AAAA ou habilite IPv6 na VPS." \
                "DNS warning: ${domain} publishes AAAA (${addr}) not found on this VPS — remove the AAAA record or enable IPv6 on this VPS." \
                "Aviso DNS: ${domain} publica AAAA (${addr}) no encontrado en esta VPS — elimine el registro AAAA o habilite IPv6 en la VPS.")"
            break
        fi
    done <<< "$published_v6"
}

if $WAS_RUNNING && [[ -f "/etc/systemd/system/flux-dnstt.service" ]]; then
    ui_step_begin "$(msg "Reiniciando serviço ativo 'flux-dnstt'" "Restarting active 'flux-dnstt' service" "Reiniciando servicio activo 'flux-dnstt'")"
    systemctl daemon-reload 2>/dev/null || true
    if systemctl restart flux-dnstt 2>/dev/null; then
        ui_step_ok "$(msg 'Serviço ativo atualizado' 'Active service restarted' 'Servicio activo reiniciado')" "(flux-dnstt)"
        check_aaaa_glue_warning || true
    else
        ui_step_warn "$(msg "Não foi possível reiniciar 'flux-dnstt'. Verifique: systemctl status flux-dnstt" "Could not restart 'flux-dnstt'. Check: systemctl status flux-dnstt" "No se pudo reiniciar 'flux-dnstt'. Revise: systemctl status flux-dnstt")"
    fi
else
    ui_step_info "$(msg 'Nenhum serviço iniciado automaticamente' 'No service started automatically' 'Ningún servicio iniciado automáticamente')"
fi

# ── Card final de resumo ─────────────────────────────────────────────────────
printf '\n'
ui_rule "$B_TL" "$B_TR"
ui_row_split "FLUX DNSTT" "$C_TTL" "$I_DOT $(msg 'Instalado' 'Installed' 'Instalado')" "$C_OK"
ui_rule "$B_ML" "$B_MR"
ui_field "$(msg 'Versão' 'Version' 'Versión')" "v$VERSION ($ARCH)" "$C_VAL"
ui_field "$(msg 'Comando' 'Command' 'Comando')" "flux-dnstt-menu  (flux-dnstt)" "$C_TTL"
ui_field "$(msg 'Binários' 'Binaries' 'Binarios')" "$INSTALL_DIR" "$C_MUT"
ui_rule "$B_ML" "$B_MR" "$(msg 'Próximo passo' 'Next step' 'Siguiente paso')"
ui_row "$(msg 'Execute flux-dnstt para abrir o menu e gerenciar suas portas.' 'Run flux-dnstt to open the menu and manage your ports.' 'Ejecute flux-dnstt para abrir el menú y administrar sus puertos.')" "$C_VAL"
ui_rule "$B_BL" "$B_BR"
printf '\n'
