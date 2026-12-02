# Versão do Fedora usada como base. O valor padrão é 45, mas o workflow do
# GitHub Actions passa automaticamente o FEDORA_VERSION configurado em
# config/imagem.conf. Em builds locais, passe manualmente:
#   podman build --build-arg FEDORA_VERSION=45 ...
ARG FEDORA_VERSION=45

# Timestamp fixo para builds reproduzíveis: estabiliza o installtime/tid do
# rpmdb e o initramfs gerado pelo dracut. Pode ser sobrescrito com:
#   podman build --build-arg SOURCE_DATE_EPOCH=...
ARG SOURCE_DATE_EPOCH=1764038400

# Imagem única para montar uma instalação mínima do Fedora com GNOME.
FROM quay.io/fedora/fedora-bootc:${FEDORA_VERSION}

ARG FEDORA_VERSION
ARG SOURCE_DATE_EPOCH

# Arquivos de configuração do repositório (pasta config/).
# Ficam disponíveis durante o build em /run/build-inputs e são removidos
# antes do lint final, para não deixar sobras em /run.
COPY config/ /run/build-inputs/config/

# Lê config/imagem.conf e gera as listas de pacotes, de Flatpaks e de comandos.
# Este é o ÚNICO arquivo que precisa ser editado para personalizar a imagem.
RUN bash /run/build-inputs/config/build/prepare-config.sh

RUN export SOURCE_DATE_EPOCH="${SOURCE_DATE_EPOCH}" && \
    mkdir -vp /var/roothome /data /var/home && \
    # Só o kernel é atualizado: o restante vem da imagem base fedora-bootc,
    # que é reconstruída diariamente. Um upgrade completo criaria uma camada
    # grande e volátil, que o bootc teria de baixar a cada atualização.
    dnf5 -y upgrade --refresh 'kernel*' --setopt=tsflags=nodocs && \
    # Instala o modules-extra na MESMA versão do kernel, para não haver
    # descompasso entre kernel-core e os módulos extras.
    kver="$(rpm -q kernel-core --queryformat '%{VERSION}-%{RELEASE}.%{ARCH}')" && \
    dnf5 -y install --refresh --setopt=tsflags=nodocs "kernel-modules-extra-${kver}" && \
    # Configurações de sistema
    (install -Dm644 /run/build-inputs/config/system/zram-generator.conf \
        /usr/lib/systemd/zram-generator.conf.d/10-zram.conf || \
     install -Dm644 /run/build-inputs/config/system/zram-generator.conf \
        /etc/systemd/zram-generator.conf) && \
    install -Dm644 /run/build-inputs/config/system/vconsole.conf /etc/vconsole.conf && \
    install -Dm644 /run/build-inputs/config/system/locale.conf /etc/locale.conf && \
    # Organização de diretórios e links simbólicos para persistência.
    # Os links precisam ser RELATIVOS (ln -r). Links absolutos apontam para
    # fora da raiz da imagem e o `bootc container lint` falha.
    rm -rvf /opt && mkdir -vp /var/opt && ln -vrs /var/opt /opt && \
    mkdir -vp /var/usrlocal && \
    find /usr/local -mindepth 1 -maxdepth 1 -exec mv -v -t /var/usrlocal {} + && \
    rm -rvf /usr/local && ln -vrs /var/usrlocal /usr/local && \
    # Flatpaks do primeiro boot e timer que os instala após o graphical.target
    install -Dm644 /run/build-inputs/generated/flatpaks.preinstall \
        /usr/share/flatpak/preinstall.d/flatpaks.preinstall && \
    install -Dm644 /run/build-inputs/config/systemd/post-install.service \
        /usr/lib/systemd/system/post-install.service && \
    install -Dm644 /run/build-inputs/config/systemd/post-install.timer \
        /usr/lib/systemd/system/post-install.timer && \
    # Compressão btrfs na raiz e splash do Plymouth (rhgb quiet)
    install -Dm644 /run/build-inputs/config/kernel/10-btrfs-compress.toml \
        /usr/lib/bootc/kargs.d/10-btrfs-compress.toml && \
    # Diretório de log do tuned-ppd com o contexto SELinux correto em todo boot
    install -Dm644 /run/build-inputs/config/tmpfiles/tuned-log.conf \
        /usr/lib/tmpfiles.d/tuned-log.conf && \
    systemctl enable post-install.timer && \
    dnf5 clean all && \
    rm -rfv /var/cache/* /var/lib/* /var/log/* /var/tmp/*

# Repositórios de terceiros opcionais, controlados em config/imagem.conf.
# O script abaixo APENAS configura os repositórios (arquivos .repo e chaves
# GPG). Nenhum pacote do repositório é instalado aqui: quem escolhe os pacotes
# é a seção [pacotes] de config/imagem.conf.
RUN export SOURCE_DATE_EPOCH="${SOURCE_DATE_EPOCH}" && \
    bash /run/build-inputs/config/build/enable-repos.sh

# gnome-shell é instalado à parte, sem dependências fracas, para manter a
# instalação mínima. O bloco só roda se "gnome-shell" estiver em
# [pacotes-desktop] de config/imagem.conf. Se o usuário trocar de ambiente
# gráfico (KDE, XFCE etc.) e remover o gnome-shell da lista, o passo é ignorado.
RUN export SOURCE_DATE_EPOCH="${SOURCE_DATE_EPOCH}" && \
    if grep -qx 'gnome-shell' /run/build-inputs/generated/pacotes-desktop; then \
        dnf5 install gnome-shell \
            --setopt=tsflags=nodocs --setopt=install_weak_deps=False -y && \
        dnf5 clean all && \
        rm -rfv /var/cache/* /var/lib/dnf/* /var/log/* /tmp/* /var/tmp/*; \
    else \
        echo "gnome-shell ausente de [pacotes-desktop]; pulando instalação mínima do GNOME."; \
    fi

# Instalação dos pacotes definidos em config/imagem.conf.
RUN export SOURCE_DATE_EPOCH="${SOURCE_DATE_EPOCH}" && \
    if [ -s /run/build-inputs/generated/pacotes ]; then \
        xargs -r dnf5 install --setopt=tsflags=nodocs -y \
            < /run/build-inputs/generated/pacotes; \
    fi && \
    if [ -s /run/build-inputs/generated/pacotes-desktop ]; then \
        xargs -r dnf5 install --setopt=tsflags=nodocs -y \
            < /run/build-inputs/generated/pacotes-desktop; \
    fi && \
    systemctl mask systemd-remount-fs.service && \
    for svc in spice-vdagentd.service tuned.service tuned-ppd.service; do \
        if systemctl cat "$svc" >/dev/null 2>&1; then \
            systemctl enable "$svc"; \
        fi; \
    done && \
    dnf5 clean all && \
    rm -rfv /var/cache/* /var/lib/* /var/log/* /var/tmp/* \
    /var/usrlocal/share/applications/mimeinfo.cache \
    /var/roothome/.*

# Comandos personalizados definidos na seção [comandos] de config/imagem.conf.
# O prepare-config.sh gera /run/build-inputs/generated/comandos.sh apenas quando
# a seção tem pelo menos uma linha. Os comandos rodam depois dos pacotes e antes
# do initramfs final, então podem instalar ou ajustar o que precisarem.
RUN export SOURCE_DATE_EPOCH="${SOURCE_DATE_EPOCH}" && \
    export FEDORA_VERSION="${FEDORA_VERSION}" && \
    if [ -s /run/build-inputs/generated/comandos.sh ]; then \
        echo "→ Executando comandos personalizados de [comandos]"; \
        bash /run/build-inputs/generated/comandos.sh; \
    else \
        echo "Nenhum comando personalizado definido em [comandos]; pulando."; \
    fi

# Initramfs determinístico (depois de todos os pacotes e comandos do usuário).
# Sem --reproducible, o initramfs herdado da base muda a cada rebuild mesmo
# quando o kernel não muda, gerando um download grande em todo bootc upgrade.
RUN export SOURCE_DATE_EPOCH="${SOURCE_DATE_EPOCH}" && \
    kver="$(rpm -q kernel-core --queryformat '%{VERSION}-%{RELEASE}.%{ARCH}')" && \
    dracut --force --reproducible --no-hostonly \
      --kver "$kver" "/usr/lib/modules/${kver}/initramfs.img" && \
    rm -rfv /var/log/* /tmp/* /var/tmp/*

# Isola arquivos voláteis da base em uma camada própria no rechunk.
# Eles mudam a cada rebuild da fedora-bootc (mesmo sem mudança de pacote) e,
# sem isso, invalidam a camada do initramfs. O rechunk
# (rpm-ostree build-chunked-oci) respeita o xattr user.component.
RUN for p in \
      /usr/lib/sysimage/rpm-ostree-base-db \
      /etc/pki/ca-trust/extracted/java/cacerts \
      /usr/share/rpm-ostree/treefile.json \
      /usr/lib/bootupd/updates/EFI.json; do \
      if [ -e "$p" ]; then \
        setfattr -n user.component -v "base-volatil" "$p" || exit 1; \
      else \
        echo "AVISO: caminho volátil não encontrado: $p"; \
      fi; \
    done

# Limpeza de diretórios de runtime.
# O `bootc container lint` avisa (nonempty-run-tmp) quando sobra conteúdo
# em /run ou /tmp, porque essas pastas são recriadas a cada boot.
# Também remove o histórico do dnf5: os arquivos WAL/SHM mudam a cada build e
# invalidam uma camada inteira. O bootc não usa esse histórico.
RUN rm -rfv /run/build-inputs /run/dnf /run/selinux-policy \
        /var/cache/* /var/lib/dnf/* /var/log/* /tmp/* /var/tmp/* && \
    rm -f /usr/lib/sysimage/libdnf5/transaction_history.sqlite*

# Verificação da imagem
RUN bootc container lint
