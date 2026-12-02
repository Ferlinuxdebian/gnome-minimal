#!/usr/bin/env bash
# ----------------------------------------------------------------------------
# Lê config/imagem.conf e gera os arquivos consumidos pelo Containerfile.
#
# Uso no build (padrão):
#   bash /run/build-inputs/config/build/prepare-config.sh
#
# Uso local (para testar sem Podman):
#   CONFIG_DIR=config OUT_DIR=/tmp/gnome-minimal-build \
#     bash config/build/prepare-config.sh
#
# Saída em $OUT_DIR:
#   settings.env          -- IMAGE_NAME, FEDORA_VERSION e as opções true/false
#   flatpaks              -- IDs dos Flatpaks, um por linha
#   flatpaks.preinstall   -- arquivo no formato do `flatpak preinstall`
#   pacotes               -- pacotes base, um por linha
#   pacotes-desktop       -- pacotes do ambiente gráfico, um por linha
#   comandos.sh           -- comandos personalizados (só existe se houver algum)
# ----------------------------------------------------------------------------
set -euo pipefail

CONFIG_DIR="${CONFIG_DIR:-/run/build-inputs/config}"
OUT_DIR="${OUT_DIR:-/run/build-inputs/generated}"
CONF_FILE="${CONFIG_DIR}/imagem.conf"

if [[ ! -f "$CONF_FILE" ]]; then
    echo "ERRO: arquivo de configuração não encontrado: $CONF_FILE" >&2
    exit 1
fi

mkdir -p "$OUT_DIR"

IMAGE_NAME=""
FEDORA_VERSION="45"
RPMFUSION="false"
TERRA="false"
NEGATIVO17="false"
MULTIMEDIA="auto"
SECTION=""
LINE_NO=0

: > "$OUT_DIR/flatpaks"
: > "$OUT_DIR/pacotes"
: > "$OUT_DIR/pacotes-desktop"
: > "$OUT_DIR/comandos.sh"

trim() {
    local value="$1"
    value="${value#"${value%%[![:space:]]*}"}"
    value="${value%"${value##*[![:space:]]}"}"
    printf '%s' "$value"
}

fail() {
    if (( LINE_NO > 0 )); then
        echo "ERRO (config/imagem.conf, linha ${LINE_NO}): $*" >&2
    else
        echo "ERRO (config/imagem.conf): $*" >&2
    fi
    exit 1
}

normalize_bool() {
    local key="$1"
    local value="${2,,}"

    case "$value" in
        true|1|yes|sim|on)   printf 'true' ;;
        false|0|no|nao|não|off|'') printf 'false' ;;
        *)
            fail "${key} deve ser true ou false (valor encontrado: '$2')."
            ;;
    esac
}

normalize_multimedia() {
    local value="${1,,}"

    case "$value" in
        auto|automatico|automático) printf 'auto' ;;
        true|1|yes|sim|on)         printf 'true' ;;
        false|0|no|nao|não|off)    printf 'false' ;;
        *)
            fail "MULTIMEDIA deve ser auto, true ou false (valor encontrado: '$1')."
            ;;
    esac
}

add_item() {
    local kind="$1"
    local item="$2"

    case "$kind" in
        flatpaks)
            if [[ "$item" == *[[:space:]]* ]]; then
                fail "use um item por linha em [$kind] (encontrado: '$item')."
            fi
            if [[ ! "$item" =~ ^[A-Za-z0-9_][A-Za-z0-9_.-]*$ ]]; then
                fail "ID de Flatpak inválido: '$item'."
            fi
            printf '%s\n' "$item" >> "$OUT_DIR/flatpaks"
            ;;
        pacotes|pacotes-desktop)
            if [[ "$item" == *[[:space:]]* ]]; then
                fail "use um item por linha em [$kind] (encontrado: '$item')."
            fi
            if [[ "$item" == *=* ]]; then
                fail "as opções (CHAVE=valor) devem ficar antes da primeira seção; '$item' está em [$kind]."
            fi
            # Permite acompanhar a versão do Fedora em nomes de pacote, como
            # f@FEDORA_VERSION@-backgrounds-gnome.
            item="${item//@FEDORA_VERSION@/$FEDORA_VERSION}"
            printf '%s\n' "$item" >> "$OUT_DIR/$kind"
            ;;
        comandos)
            # Cada linha é um comando literal de shell. Comentários de linha
            # inteira já foram removidos antes de chegar aqui.
            printf '%s\n' "$item" >> "$OUT_DIR/comandos.sh"
            ;;
    esac
}

while IFS= read -r raw_line || [[ -n "$raw_line" ]]; do
    LINE_NO=$((LINE_NO + 1))

    # Remove CR (arquivos editados no Windows) e espaços nas pontas.
    # Fora de [comandos], remove também comentários de linha e inline. Em
    # [comandos], preserva o conteúdo literal: só linhas iniciadas por #
    # são tratadas como comentário, e um # inline tem o significado normal
    # do shell dentro do script gerado.
    line="${raw_line%$'\r'}"
    if [[ "$SECTION" == "comandos" ]]; then
        line="$(trim "$line")"
        [[ -z "$line" || "$line" == \#* ]] && continue
    else
        line="${line%%#*}"
        line="$(trim "$line")"
        [[ -z "$line" ]] && continue
    fi

    # Cabeçalho de seção: [flatpaks], [pacotes], [pacotes-desktop] e [comandos].
    # Exigir um nome simples evita confundir comandos de shell que começam com
    # "[" (por exemplo: [ -f /arquivo ]) com um cabeçalho de seção.
    if [[ "$line" =~ ^\[[A-Za-z0-9_-]+\]$ ]]; then
        SECTION="$(trim "${line:1:${#line}-2}")"
        SECTION="${SECTION,,}"
        case "$SECTION" in
            flatpak|flatpaks)                   SECTION="flatpaks" ;;
            pacote|pacotes|pacotes_necessarios) SECTION="pacotes" ;;
            pacotes-desktop|pacotes_desktop|desktop)
                                                SECTION="pacotes-desktop" ;;
            comando|comandos|custom|custom-commands)
                                                SECTION="comandos" ;;
            *)
                fail "seção desconhecida '[$SECTION]'. Use [flatpaks], [pacotes], [pacotes-desktop] ou [comandos]."
                ;;
        esac
        continue
    fi

    # Antes da primeira seção ficam as opções gerais (CHAVE=valor).
    if [[ -z "$SECTION" ]]; then
        if [[ "$line" != *=* ]]; then
            fail "opção inválida '$line'. Use CHAVE=valor (ex.: RPMFUSION=true)."
        fi

        key="$(trim "${line%%=*}")"
        value="$(trim "${line#*=}")"
        key="${key^^}"

        # Aceita valores entre aspas, por conveniência.
        if [[ "$value" == \"*\" && "$value" == *\" ]]; then
            value="${value:1:${#value}-2}"
        elif [[ "$value" == \'*\' && "$value" == *\' ]]; then
            value="${value:1:${#value}-2}"
        fi

        case "$key" in
            IMAGE_NAME|NOME_DA_IMAGEM)
                IMAGE_NAME="$value"
                ;;
            FEDORA_VERSION|VERSAO_FEDORA|VERSÃO_FEDORA|FEDORA)
                FEDORA_VERSION="${value:-45}"
                ;;
            RPMFUSION|RPM_FUSION)
                RPMFUSION="$(normalize_bool "$key" "$value")"
                ;;
            TERRA)
                TERRA="$(normalize_bool "$key" "$value")"
                ;;
            NEGATIVO17|NEGATIVO_17)
                NEGATIVO17="$(normalize_bool "$key" "$value")"
                ;;
            MULTIMEDIA|MULTIMÍDIA)
                MULTIMEDIA="$(normalize_multimedia "$value")"
                ;;
            *)
                fail "opção desconhecida '$key'. Opções válidas: IMAGE_NAME, FEDORA_VERSION, RPMFUSION, TERRA, NEGATIVO17, MULTIMEDIA."
                ;;
        esac
        continue
    fi

    add_item "$SECTION" "$line"
done < "$CONF_FILE"

# ---------------------------------------------------------------------------
# Validações finais
# ---------------------------------------------------------------------------
if [[ -z "$FEDORA_VERSION" ]]; then
    FEDORA_VERSION="45"
fi

if [[ ! "$FEDORA_VERSION" =~ ^[0-9]+$ ]]; then
    LINE_NO=0
    fail "FEDORA_VERSION deve ser um número inteiro (ex.: 44, 45, 46). Valor encontrado: '$FEDORA_VERSION'."
fi

if [[ -z "$IMAGE_NAME" ]]; then
    LINE_NO=0
    fail "IMAGE_NAME não foi definido."
fi

if [[ "$IMAGE_NAME" =~ [[:space:]] ]]; then
    LINE_NO=0
    fail "IMAGE_NAME não pode conter espaços."
fi

if [[ "$IMAGE_NAME" =~ [A-Z] ]]; then
    LINE_NO=0
    fail "IMAGE_NAME deve usar apenas letras minúsculas (valor: '$IMAGE_NAME')."
fi

if [[ ! "$IMAGE_NAME" =~ ^[a-z0-9][a-z0-9._-]*(\/[a-z0-9][a-z0-9._-]*)+$ ]]; then
    LINE_NO=0
    fail "IMAGE_NAME inválido: '$IMAGE_NAME'. Use o formato usuario/nome-da-imagem."
fi

# RPM Fusion e Negativo17 disputam os mesmos arquivos de GStreamer/codecs.
# Falhar aqui evita um erro de transação do dnf5 muito mais difícil de entender.
if [[ "$RPMFUSION" == "true" && "$NEGATIVO17" == "true" ]]; then
    LINE_NO=0
    fail "RPMFUSION e NEGATIVO17 não podem ser true ao mesmo tempo: os dois fornecem pacotes GStreamer/codecs conflitantes. Escolha um deles (recomendado: RPMFUSION=true e NEGATIVO17=false)."
fi

# Grupo multimídia:
#   auto  -> instala @multimedia somente com RPM Fusion desligado (Fedora);
#   true  -> instala sempre (pode vir do RPM Fusion, se habilitado);
#   false -> nunca instala automaticamente.
# Quando RPMFUSION=true e MULTIMEDIA=auto, não injetamos o grupo porque os
# pacotes freeworld do RPM Fusion costumam quebrar com frequência. O usuário
# ainda pode adicionar @multimedia ou pacotes individuais em [pacotes].
if [[ "$MULTIMEDIA" == "true" ]] || \
   { [[ "$MULTIMEDIA" == "auto" ]] && [[ "$RPMFUSION" != "true" ]]; }; then
    if ! grep -qx '@multimedia' "$OUT_DIR/pacotes"; then
        printf '@multimedia\n' >> "$OUT_DIR/pacotes"
    fi
fi

# ---------------------------------------------------------------------------
# Gera o arquivo do flatpak preinstall
# ---------------------------------------------------------------------------
{
    echo "# Gerado automaticamente a partir de config/imagem.conf."
    echo "# Edite a seção [flatpaks] daquele arquivo, não este."
    echo
    while IFS= read -r app_id; do
        echo "[Flatpak Preinstall ${app_id}]"
        echo "Branch=stable"
        echo
    done < "$OUT_DIR/flatpaks"
} > "$OUT_DIR/flatpaks.preinstall"

# ---------------------------------------------------------------------------
# Gera o script de comandos personalizados
# ---------------------------------------------------------------------------
# O arquivo só existe quando a seção [comandos] tem pelo menos uma linha.
# O Containerfile testa a presença dele antes de executar.
COMANDOS_COUNT=0
if [[ -s "$OUT_DIR/comandos.sh" ]]; then
    COMANDOS_COUNT="$(wc -l < "$OUT_DIR/comandos.sh" | tr -d '[:space:]')"
    {
        echo '#!/usr/bin/env bash'
        echo '# Gerado automaticamente a partir da seção [comandos] de config/imagem.conf.'
        echo '# Edite aquela seção, não este arquivo.'
        echo 'set -euo pipefail'
        printf 'export FEDORA_VERSION=%q\n' "$FEDORA_VERSION"
        echo 'cd /'
        echo
        cat "$OUT_DIR/comandos.sh"
    } > "$OUT_DIR/comandos.sh.tmp"
    mv "$OUT_DIR/comandos.sh.tmp" "$OUT_DIR/comandos.sh"
    chmod 0755 "$OUT_DIR/comandos.sh"
else
    rm -f "$OUT_DIR/comandos.sh"
fi

# ---------------------------------------------------------------------------
# Gera as opções para o Containerfile
# ---------------------------------------------------------------------------
{
    printf 'IMAGE_NAME=%s\n' "$IMAGE_NAME"
    printf 'FEDORA_VERSION=%s\n' "$FEDORA_VERSION"
    printf 'RPMFUSION=%s\n' "$RPMFUSION"
    printf 'TERRA=%s\n' "$TERRA"
    printf 'NEGATIVO17=%s\n' "$NEGATIVO17"
    printf 'MULTIMEDIA=%s\n' "$MULTIMEDIA"
} > "$OUT_DIR/settings.env"

# ---------------------------------------------------------------------------
# Resumo
# ---------------------------------------------------------------------------
count_lines() {
    wc -l < "$1" | tr -d '[:space:]'
}

echo "Configuração lida de config/imagem.conf:"
echo "  imagem:            $IMAGE_NAME"
echo "  Fedora base:       $FEDORA_VERSION"
echo "  RPM Fusion:        $RPMFUSION"
echo "  Terra:             $TERRA"
echo "  Negativo17:        $NEGATIVO17"
if [[ "$MULTIMEDIA" == "auto" ]]; then
    if [[ "$RPMFUSION" == "true" ]]; then
        echo "  Multimídia:        auto (NÃO instala @multimedia com RPM Fusion)"
    else
        echo "  Multimídia:        auto (instala @multimedia do Fedora)"
    fi
else
    echo "  Multimídia:        $MULTIMEDIA"
fi
echo "  Flatpaks:          $(count_lines "$OUT_DIR/flatpaks")"
echo "  Pacotes base:      $(count_lines "$OUT_DIR/pacotes")"
echo "  Pacotes do desk.:  $(count_lines "$OUT_DIR/pacotes-desktop")"
if [[ "$COMANDOS_COUNT" -gt 0 ]]; then
    echo "  Comandos:          $COMANDOS_COUNT"
else
    echo "  Comandos:          0"
fi
