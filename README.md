# Fedora Bootc GNOME Minimal

[![Use this template](https://img.shields.io/badge/Use%20this-template-2ea44f?logo=github)](https://github.com/Ferlinuxdebian/gnome-minimal/generate)
![feito com bootc](https://img.shields.io/badge/feito_com-bootc-51A2DA)
![base Fedora configurável](https://img.shields.io/badge/base-Fedora_configur%C3%A1vel-51A2DA?logo=fedora&logoColor=white)
![sistema atômico](https://img.shields.io/badge/sistema-At%C3%B4mico-3fb950)
![imagem OCI](https://img.shields.io/badge/imagem-OCI-2496ED?logo=opencontainersinitiative&logoColor=white)
![feito com Podman](https://img.shields.io/badge/feito_com-Podman-892CA0?logo=podman&logoColor=white)
![compatível com Docker](https://img.shields.io/badge/compat%C3%ADvel_com-Docker-2496ED?logo=docker&logoColor=white)

Uma imagem de sistema **atômico** baseada no **Fedora** (versão escolhida em
`config/imagem.conf`), com um **GNOME minimalista**, pensada como ponto de
partida para quem está começando com `bootc`.

A proposta deste repositório é simples e didática: mostrar, do início ao fim,
como transformar um `Containerfile` em um sistema operacional instalável,
publicá-lo em um registro de imagens e atualizá-lo substituindo a imagem
inteira — com possibilidade de rollback caso algo dê errado.

> **Este repositório é um template.** Use o botão **Use this template**
> (**Usar este modelo**) **→ Create a new repository** para criar a sua própria
> cópia, com histórico e configurações independentes deste projeto. Depois,
> siga o passo a passo da [seção 7](#7-passo-a-passo-crie-a-sua-versão).

> **Personalização em um único arquivo.** Versão do Fedora, nome da imagem,
> Flatpaks, pacotes, ambiente gráfico, comandos personalizados e repositórios
> extras ficam em **`config/imagem.conf`**.
> Edite esse arquivo e faça commit e push: o build é disparado automaticamente.
> Se preferir, também é possível executar o workflow manualmente em **Actions**.
> O passo a passo está na [seção 7](#7-passo-a-passo-crie-a-sua-versão).

> **Antes do primeiro build:** troque `IMAGE_NAME` pelo **mesmo nome do
> repositório que você criou a partir do template** (por exemplo,
> `joao/minha-imagem`). Isso evita falhas de permissão no GHCR e mantém o
> endereço da imagem igual ao do repositório.

> **Novo em sistemas atômicos?** Se você nunca ouviu falar em sistema atômico,
> imagem OCI ou `bootc`, leia a [seção 1](#1-o-que-é-um-sistema-atômico). Ela
> explica os conceitos usados no restante do guia.

---

## Sumário

1. [O que é um sistema atômico?](#1-o-que-é-um-sistema-atômico)
2. [O que é o `bootc`?](#2-o-que-é-o-bootc)
3. [O que vem na imagem](#3-o-que-vem-na-imagem)
4. [Conceitos que você vai encontrar](#4-conceitos-que-você-vai-encontrar)
5. [Estrutura do projeto](#5-estrutura-do-projeto)
6. [Como o `Containerfile` funciona](#6-como-o-containerfile-funciona)
7. [Passo a passo: crie a sua versão](#7-passo-a-passo-crie-a-sua-versão)
8. [Atualização, inspeção e rollback](#8-atualização-inspeção-e-rollback)
9. [Cuidados importantes](#9-cuidados-importantes)
10. [Problemas comuns](#10-problemas-comuns)
11. [Gerando uma ISO de instalação](#11-gerando-uma-iso-de-instalação)
12. [Próximos passos](#12-próximos-passos)
13. [Glossário rápido](#13-glossário-rápido)

---

## 1. O que é um sistema atômico?

No Fedora tradicional, o sistema é uma grande árvore de diretórios em que cada
instalação, atualização ou remoção de pacote altera arquivos espalhados por
`/usr`, `/etc` e `/var`. Com o tempo, duas máquinas que deveriam ser idênticas
acabam diferentes.

Em um **sistema atômico**, a base do sistema (`/usr`) vem de uma **imagem
pronta e versionada**. Atualizar não significa aplicar centenas de mudanças
soltas: significa **substituir a imagem inteira** por outra mais nova.

A tabela abaixo resume as principais diferenças:

| Sistema tradicional | Sistema atômico |
| --- | --- |
| Atualização pacote a pacote | Troca da imagem inteira |
| O sistema muda aos poucos | O sistema é substituído em bloco |
| Se a atualização quebrar, reverter é trabalhoso | `bootc rollback` retorna à imagem anterior |
| Cada máquina fica um pouco diferente | Todas as máquinas com a mesma imagem são iguais |

### Imagem x sistema em execução

Essa distinção é a mais importante do guia:

- **Imagem:** conjunto de camadas no formato OCI (o mesmo usado por
  contêineres) que contém o sistema de arquivos base. É **somente leitura** e
  fica guardada no registro (por exemplo, o GHCR do GitHub).
- **Sistema em execução:** o que você vê ligado na máquina. Ele é montado a
  partir de uma imagem, mas possui camadas graváveis por cima.

Quando você executa `bootc switch` ou `bootc upgrade`, o `bootc` baixa uma nova
imagem e prepara a próxima inicialização. No reboot, o sistema sobe a partir
dela. A imagem anterior continua guardada para rollback.

### O que é preservado?

- `/usr` — vem da imagem e é **substituído** a cada atualização.
- `/etc` — suas configurações. O `bootc` mescla as mudanças a cada atualização.
- `/var` — dados, logs, bancos, contêineres e Flatpaks. **Persiste**.
- `/home` — seus arquivos. **Persiste**.

O `/usr` é montado como **somente leitura**. Não existe "editar `/usr`" na
máquina em execução: qualquer mudança permanente precisa entrar na imagem.
Já `/etc` e `/var` são graváveis e persistem entre atualizações.

### Por que isso importa para você?

Você deixa de configurar a máquina "na mão" e passa a **descrever** a máquina
em um arquivo. O resultado é reproduzível: a mesma receita gera o mesmo
sistema, hoje ou daqui a seis meses.

---

## 2. O que é o `bootc`?

`bootc` é a ferramenta que instala, atualiza e faz rollback de sistemas a
partir de imagens OCI. Ela roda dentro da própria imagem e conversa com o
gerenciador de boot do sistema.

Os comandos que você mais vai usar:

| Comando | O que faz |
| --- | --- |
| `bootc status` | Mostra a imagem atual, o digest e o histórico |
| `bootc switch <imagem>` | Troca a imagem de referência (por exemplo, para usar a sua) |
| `bootc upgrade` | Baixa a versão mais nova da imagem já configurada |
| `bootc upgrade --check` | Apenas verifica se existe atualização |
| `bootc rollback` | Volta para a imagem anterior |

`switch` e `upgrade` apenas **preparam** a próxima inicialização. Para que a
mudança valha, é preciso reiniciar.

### O `bootc container lint`

Toda imagem feita para `bootc` precisa seguir algumas regras: não deixar lixo
em `/run`, não usar links simbólicos que apontem para fora da raiz da imagem,
incluir os binários de runtime necessários, entre outras.

O comando abaixo valida tudo isso:

```bash
bootc container lint
```

Neste projeto, o lint roda na última etapa do `Containerfile`. Se ele falhar,
o build falha — e é melhor descobrir o problema no build do que depois de
instalar.

---

## 3. O que vem na imagem

- Base: `quay.io/fedora/fedora-bootc:<versão>`, em que `<versão>` é o valor de
  `FEDORA_VERSION` em `config/imagem.conf` (padrão: 45).
- Kernel atualizado no build (`kernel*` e `kernel-modules-extra` na mesma
  versão); o restante do sistema vem da imagem base, reconstruída diariamente.
- GNOME Shell minimalista.
- Nautilus, Ptyxis e utilitários básicos do desktop.
- Flatpak, Toolbox e Distrobox.
- Compressão btrfs (`zstd:1`) e splash do Plymouth (`rhgb quiet`) habilitados
  pelos mesmos kargs.
- Bazaar, Firefox e Extension Manager instalados no **primeiro boot** via
  `flatpak preinstall`.

Os aplicativos não fazem parte da imagem: eles estão listados na seção
`[flatpaks]` de `config/imagem.conf` e são baixados do Flathub no primeiro boot
pelo `post-install.service`, disparado pelo `post-install.timer` 10 segundos
após o `graphical.target`. Assim, a imagem base continua pequena, os apps são
atualizados pelo próprio Flatpak e não é preciso reconstruir a imagem para
mudar a lista.

---

## 4. Conceitos que você vai encontrar

| Termo | Significado |
| --- | --- |
| **Imagem** | Sistema de arquivos empacotado no formato OCI. É o "produto final" do build. |
| **Containerfile** | Receita de build da imagem (equivalente a um Dockerfile). |
| **Camada (layer)** | Cada `RUN`, `COPY` ou `ADD` gera uma camada. O `bootc` usa camadas para baixar apenas o que mudou. |
| **Tag** | Apelido de uma imagem, como `latest` ou `45-20261105-0345`. |
| **Digest** | Identificador único e imutável de uma imagem (`sha256:...`). |
| **Registro** | Servidor que guarda imagens. Aqui usamos o **GHCR** (`ghcr.io`). |
| **Rechunk** | Reorganização das camadas da imagem para que as atualizações baixem menos dados. |
| **Deployment** | Uma "entrada" de sistema instalado. O `bootc` mantém a atual e a anterior para rollback. |
| **Flatpak** | Formato de aplicativo isolado, instalado fora da imagem base. |

---

## 5. Estrutura do projeto

```text
.
├── Containerfile                     # receita do build
├── config/                           # tudo que entra na imagem
│   ├── imagem.conf                   # ★ personalização: nome, Flatpaks, pacotes e repositórios
│   ├── build/
│   │   ├── prepare-config.sh         # lê o imagem.conf e gera as listas
│   │   └── enable-repos.sh           # habilita repositórios (sem instalar pacotes)
│   ├── kernel/
│   │   └── 10-btrfs-compress.toml    # kargs de compressão btrfs e splash do Plymouth
│   ├── system/
│   │   ├── locale.conf               # idioma e formato regional
│   │   ├── vconsole.conf             # teclado e console
│   │   └── zram-generator.conf       # swap comprimido na RAM
│   ├── systemd/
│   │   ├── post-install.service      # roda o flatpak preinstall no boot
│   │   └── post-install.timer        # dispara o serviço 10s após o graphical.target
│   └── tmpfiles/
│       └── tuned-log.conf            # tmpfiles.d do log do tuned-ppd
├── .github/workflows/build-image.yml # build e publicação automáticos
├── LICENSE.md                        # licença do projeto
└── README.md                         # esta documentação
```

| Caminho | Para que serve |
| --- | --- |
| `Containerfile` | Define a imagem base, o que instalar e as configurações. |
| `config/imagem.conf` | **Arquivo principal de personalização:** versão do Fedora, nome da imagem, Flatpaks, pacotes, ambiente gráfico, comandos personalizados, RPM Fusion, Terra e Negativo17. |
| `config/build/prepare-config.sh` | Valida o `imagem.conf` e gera as listas de pacotes, o `flatpaks.preinstall` e o script de comandos personalizados. |
| `config/build/enable-repos.sh` | Habilita os repositórios escolhidos (arquivos `.repo` e chaves GPG), **sem instalar pacotes**. |
| `config/systemd/post-install.service` | Serviço que espera a rede e executa `flatpak preinstall`. |
| `config/systemd/post-install.timer` | Timer que dispara o serviço 10 segundos após o `graphical.target`. |
| `config/kernel/10-btrfs-compress.toml` | Kargs da imagem: compressão `zstd:1` no btrfs e splash do Plymouth (`rhgb quiet`). |
| `config/system/locale.conf` | Idioma padrão (`pt_BR.UTF-8`). |
| `config/system/vconsole.conf` | Layout de teclado do console. |
| `config/system/zram-generator.conf` | Cria swap comprimido em RAM. |
| `config/tmpfiles/tuned-log.conf` | Cria e rotula `/var/log/tuned` a cada boot. |
| `.github/workflows/build-image.yml` | GitHub Actions: lê o nome de `config/imagem.conf`, constrói, otimiza e publica no GHCR. |
| `LICENSE.md` | Licença do projeto (CC BY 4.0). |
| `README.md` | Documentação do projeto. |

---

## 6. Como o `Containerfile` funciona

O arquivo tem poucas etapas. Entender cada uma é o suficiente para
personalizar quase tudo.

### `FROM`

```dockerfile
ARG FEDORA_VERSION=45
FROM quay.io/fedora/fedora-bootc:${FEDORA_VERSION}
```

Toda imagem parte de outra imagem. Aqui usamos a imagem oficial do Fedora
preparada para `bootc`, na versão definida em `config/imagem.conf`. O workflow
passa o valor automaticamente com `--build-arg FEDORA_VERSION=...`; em builds
locais, informe o mesmo argumento.

### `COPY`

```dockerfile
COPY config/ /run/build-inputs/config/
```

Copia a pasta `config/` do repositório para dentro do build, em
`/run/build-inputs/config/`. Cada etapa seguinte usa `install -Dm644` para
colocar cada arquivo no destino definitivo, com as permissões corretas. No fim
do build, a pasta `/run/build-inputs` é removida para não deixar sobras em
`/run`.

Logo depois, `config/build/prepare-config.sh` lê `config/imagem.conf` e gera as
listas de pacotes, o `flatpaks.preinstall` e o script de comandos em
`/run/build-inputs/generated/`. Assim, o mesmo arquivo de configuração serve
para o build local e para o GitHub Actions — inclusive para descobrir o nome e
a versão da imagem a ser publicada.

### `RUN`

Cada `RUN` executa comandos durante o build. Neste projeto, eles fazem, em
ordem:

1. Leem `config/imagem.conf` e geram as listas de Flatpaks, de pacotes e o
   script de comandos personalizados.
2. Atualizam **somente os pacotes de kernel** e instalam o
   `kernel-modules-extra` na mesma versão (o restante do sistema vem da imagem
   base, reconstruída diariamente).
3. Instalam os arquivos de configuração em `/etc` e `/usr`, o karg de
   compressão btrfs, o `tuned-log.conf` e o `flatpaks.preinstall` gerado.
4. Criam `/opt` e `/usr/local` como links **relativos** para `/var`
   (para que esses diretórios persistam entre atualizações).
5. Habilitam os repositórios extras marcados com `true` no `imagem.conf`
   (RPM Fusion, Terra e/ou Negativo17). Essa etapa **apenas cria os arquivos
   `.repo` e importa as chaves GPG**: nenhum pacote do repositório é instalado.
6. Instalam o GNOME Shell em um bloco próprio, sem dependências fracas.
7. Instalam **somente** os pacotes listados em `[pacotes]` e
   `[pacotes-desktop]`. Conforme a opção `MULTIMEDIA`, o grupo `@multimedia`
   pode ser incluído automaticamente (veja a [seção 7.5](#75-escolha-a-versão-pacotes-comandos-ambiente-gráfico-e-repositórios)).
8. Executam os comandos da seção `[comandos]` do `config/imagem.conf`, se
   houver algum.
9. Regeneram o initramfs de forma determinística (`dracut --reproducible`).
10. Isolam arquivos voláteis da imagem base em uma camada própria.
11. Limpam caches, histórico do dnf5 e diretórios temporários.
12. Executam o `bootc container lint`.

> **Detalhe importante:** os links usam `ln -vrs`, com `r` de *relative*.
> Links absolutos (`/usr/local -> /var/usrlocal`) apontam para fora da raiz da
> imagem e fazem o lint falhar com `a path led outside of the filesystem`.

### Sobre as camadas

Cada `RUN` gera uma camada. Em um build local, o Podman reaproveita as camadas
que não mudaram; no GitHub Actions, cada execução começa do zero. Como o
`COPY config/` fica no topo, alterações em `config/` invalidam as etapas
seguintes e fazem a imagem ser reconstruída a partir dali. Já mudanças apenas
no `README.md` ou em outros arquivos que não entram na imagem não afetam o
resultado do build.

### Reduzindo o download das atualizações

Uma camada é atômica: se um único arquivo muda, o `bootc` baixa a camada
inteira. Por isso o build aplica algumas medidas que evitam mudanças "falsas"
entre duas compilações:

- **`SOURCE_DATE_EPOCH` fixo:** estabiliza o `installtime`/`tid` do rpmdb e o
  initramfs gerado pelo `dracut`.
- **Initramfs determinístico:** `dracut --force --reproducible --no-hostonly`
  é executado depois de todos os pacotes e comandos, para o initramfs não mudar
  a cada rebuild.
- **Histórico do dnf5 removido:** `transaction_history.sqlite*` e os arquivos
  WAL/SHM mudam a cada build e invalidariam uma camada inteira.
- **Voláteis isolados:** arquivos da base que mudam sem troca de pacote
  recebem o xattr `user.component=base-volatil`, e o rechunk os coloca em uma
  camada separada.
- **Rechunk com `--max-layers 128`:** o workflow reorganiza as camadas para
  que uma mudança pequena não obrigue a baixar um bloco enorme.

O primeiro build após essa mudança ainda paga um custo único, porque as camadas
mudam de digest. O ganho aparece nas compilações seguintes.

### Por que atualizar só o kernel?

A tag `quay.io/fedora/fedora-bootc:<versão>` é reconstruída diariamente e já
entrega o restante do sistema atualizado. Rodar um `dnf upgrade` completo na
imagem criaria uma camada grande e volátil, que o `bootc upgrade` teria de
baixar de novo a cada atualização. Por isso o build atualiza apenas `'kernel*'`
e instala o `kernel-modules-extra` na **mesma versão** do kernel
recém-atualizado, evitando descompasso entre o kernel e os módulos extras.

### Por que limpar `/run` e `/tmp`?

O lint avisa quando encontra conteúdo em `/run` ou `/tmp`
(`nonempty-run-tmp`), porque essas pastas são recriadas a cada boot. Sobras de
`dnf`, de políticas SELinux e a própria pasta `/run/build-inputs` (usada para
levar os arquivos de `config/` até o destino definitivo) aparecem ali durante o
build, então são removidas antes do lint.

### Flatpaks do primeiro boot

A imagem **não** instala aplicativos durante o build. Ela apenas deixa uma
lista em `/usr/share/flatpak/preinstall.d/flatpaks.preinstall`. O
`post-install.timer` é habilitado em `graphical.target` e dispara o
`post-install.service` 10 segundos depois que o desktop termina de subir.
Assim, o boot não fica esperando download e a instalação começa com o sistema
já utilizável. O serviço então:

1. Espera a rede ficar online pelo `NetworkManager-wait-online.service`.
2. Substitui o remote `fedora` pelo `flathub`.
3. Executa `flatpak preinstall --system -y --noninteractive`.

Se a rede ou o Flathub falharem, o serviço tenta de novo a cada 60 segundos
(`Restart=on-failure`) e, se ainda assim não terminar, roda outra vez no
próximo boot junto com o timer.

Esse comando é **idempotente e sincronizador**: instala o que falta, não mexe
no que já existe e respeita apps que o usuário removeu. Se você adicionar um
app à lista e publicar uma nova imagem, o próximo boot instala apenas a
diferença.

Por isso ele é mais eficiente do que um script com vários `flatpak install`:
uma única chamada resolve a lista inteira, sem repetir trabalho a cada boot.

### Kargs: compressão btrfs e splash do Plymouth

O arquivo `10-btrfs-compress.toml` é instalado em `/usr/lib/bootc/kargs.d/` e
reúne, em um único lugar, todos os argumentos de kernel da imagem:

```toml
kargs = ["rootflags=compress=zstd:1", "rhgb", "quiet"]
```

- `rootflags=compress=zstd:1` ativa a compressão zstd nível 1 no btrfs da raiz.
  Arquivos que já existiam continuam sem compressão até serem reescritos.
- `rhgb` faz o Plymouth mostrar o splash gráfico em vez do console. A seção
  `[pacotes-desktop]` instala o Plymouth, mas, sem este argumento, ele fica
  inativo.
- `quiet` esconde as mensagens do kernel e dos serviços durante o boot.

Manter tudo no mesmo arquivo de `kargs.d` simplifica a manutenção: em vez de
criar um arquivo para cada argumento, basta editar esta lista. O `bootc` aplica
os kargs ao instalar e a cada `bootc upgrade`/`switch`. Em uma máquina já
instalada, a mudança só aparece depois de atualizar para uma imagem que
contenha o arquivo e reiniciar — não basta editá-lo no sistema em execução,
porque `/usr` é somente leitura.

### tuned e tuned-ppd

A imagem inclui `tuned` e `tuned-ppd` e habilita os dois serviços.

O `tuned-ppd` grava o log em `/var/log/tuned/tuned-ppd.log`. Esse diretório
precisa ter o contexto SELinux `tuned_log_t`. O RPM do `tuned` entrega o
diretório, mas `/var` é criado na instalação e persiste entre atualizações —
se o diretório for recriado em tempo de execução, nasce como `var_log_t` e o
serviço falha ao escrever o log (sai com status 1).

Para resolver isso de forma permanente, o arquivo `tuned-log.conf` é instalado
em `/usr/lib/tmpfiles.d/`:

```text
d /var/log/tuned 0755 root root -
Z /var/log/tuned - - - -
```

O `systemd-tmpfiles` roda a cada boot antes dos serviços: o `d` garante que o
diretório exista e o `Z` reaplica o contexto correto (`tuned_log_t`). Como o
arquivo vem da imagem, a correção também vale para máquinas que apenas fazem
`bootc upgrade`.

---

## 7. Passo a passo: crie a sua versão

> **Resumo para quem só quer personalizar:** crie o repositório a partir do
> template ([7.2](#72-crie-seu-repositório-a-partir-do-template)), libere as
> permissões do Actions ([7.3](#73-habilite-as-permissões-de-escrita)) e edite
> **`config/imagem.conf`**. Depois, faça commit e push: o workflow constrói e
> publica a imagem automaticamente. As subseções abaixo explicam cada opção.

### 7.1 Pré-requisitos

- Conta no GitHub (para criar o repositório a partir do template e para o
  GHCR).
- Git instalado.
- Opcional: uma máquina Fedora com `podman` para testar o build localmente.
  Se não tiver, deixe o build apenas no GitHub Actions.

### 7.2 Crie seu repositório a partir do template

Este projeto foi publicado como **template**. No GitHub, clique em **Use this
template** (**Usar este modelo**) **→ Create a new repository**, escolha o
dono, o nome e a visibilidade e confirme. O GitHub cria um repositório novo,
apenas com os arquivos deste projeto (sem o histórico de commits daqui).

Depois, clone o **seu** repositório:

```bash
git clone https://github.com/SEU-USUARIO/SEU-REPOSITORIO.git
cd SEU-REPOSITORIO
```

> Se preferir, um **fork** também funciona. A diferença é que o fork mantém o
> vínculo com este repositório e o histórico; o template gera uma cópia limpa,
> que é o recomendado para começar um projeto próprio.

### 7.3 Habilite as permissões de escrita

Antes de rodar o workflow, libere a escrita para o GitHub Actions no **seu**
repositório:

1. Abra **Settings → Actions → General**.
2. Em **Workflow permissions**, selecione **Read and write permissions**.
3. Clique em **Save**.

Sem essa opção, o token do workflow não consegue publicar a imagem no GHCR e o
build falha no push (erro de permissão/`denied`). O workflow já declara
`packages: write`, mas a configuração do repositório precisa permitir esse
acesso.

### 7.4 Ajuste o nome da imagem (o passo mais importante)

Abra `config/imagem.conf` e troque a linha:

```text
IMAGE_NAME=ferlinuxdebian/gnome-minimal
```

pelo **mesmo nome do repositório que você criou a partir do template**:

```text
IMAGE_NAME=SEU-USUARIO/NOME-DO-SEU-REPOSITORIO
```

Exemplo: se o repositório clonado é
`https://github.com/joao/minha-imagem`, use:

```text
IMAGE_NAME=joao/minha-imagem
```

Regras:

- Use exatamente `usuario/repositorio`, com **letras minúsculas**.
- O `usuario` precisa ser o dono do repositório no GitHub.
- O valor precisa ter pelo menos uma barra (`usuario/repositorio`).
- **Não deixe** o valor padrão `ferlinuxdebian/gnome-minimal` no seu fork,
  a menos que você realmente vá publicar no namespace `ferlinuxdebian`.
- O nome não precisa ser igual ao nome do arquivo `Containerfile` nem ao nome
  da pasta local — ele precisa corresponder ao **repositório do GitHub**.

Por que isso importa:

- O workflow publica a imagem em `ghcr.io/` + o valor de `IMAGE_NAME`.
- O dono (`usuario`) precisa ser o mesmo do repositório; caso contrário, o
  push no GHCR falha com `denied`/permissão negada.
- Mesmo quando o push funciona com outro nome, o endereço da imagem fica
  diferente do repositório e confunde na hora do `bootc switch`.
- Usando o mesmo nome do repositório, o endereço fica óbvio:
  `ghcr.io/SEU-USUARIO/NOME-DO-SEU-REPOSITORIO`.

O workflow lê esse mesmo valor automaticamente; não é preciso editar
`.github/workflows/build-image.yml`. Se você deixar o valor padrão do template
em um repositório com outro nome, o workflow **para com erro** e mostra o
`IMAGE_NAME` que deveria ser usado. Se o nome for diferente do repositório mas
não for o padrão, ele apenas emite um aviso.

Depois de mudar o nome, publique uma nova imagem ([seção 7.9](#79-publique-no-ghcr))
e use o mesmo nome em `bootc switch` na instalação.

### 7.5 Escolha a versão, pacotes, comandos, ambiente gráfico e repositórios

#### Versão do Fedora (`FEDORA_VERSION`)

No topo do `config/imagem.conf`:

```text
FEDORA_VERSION=45
```

Informe apenas o número da versão. O Containerfile monta a base a partir de
`quay.io/fedora/fedora-bootc:${FEDORA_VERSION}`, e o workflow passa esse valor
automaticamente. Em builds locais, use
`--build-arg FEDORA_VERSION=<versão>`.

O workflow usa a mesma versão nas tags da imagem (`45-latest`, por exemplo) e
na imagem do `bootc-base-imagectl` usada no rechunk. Por isso, não é preciso
editar o workflow para trocar a versão.

Pacotes cujo nome carrega o número da versão devem usar o marcador
`@FEDORA_VERSION@`. O padrão do projeto é:

```text
f@FEDORA_VERSION@-backgrounds-gnome
```

O build troca o marcador pelo valor escolhido. Com `FEDORA_VERSION=46`, a linha
vira `f46-backgrounds-gnome`. Sem esse cuidado, um pacote `f45-*` pode não
existir na versão nova e o build falha com `No match for argument`.

#### Comandos personalizados (`[comandos]`)

A seção `[comandos]` permite executar comandos de shell dentro da imagem. Cada
linha é um comando; linhas iniciadas por `#` são comentários. Exemplo:

```text
[comandos]
dnf5 -y install htop
mkdir -p /etc/skel/.config/minha-ferramenta
systemctl enable meu-servico.service
```

Os comandos rodam como root, depois da instalação dos pacotes e antes do
initramfs final. O script gerado usa `set -euo pipefail`: se qualquer comando
falhar, o build falha. A variável `FEDORA_VERSION` fica disponível dentro dos
comandos.

> Use comandos idempotentes, sem interação e com cuidado: tudo o que for feito
> entra permanentemente na imagem. Se instalar muitos pacotes, termine com
> `dnf5 clean all` para não deixar cache na imagem.

#### Pacotes e ambiente gráfico

As listas continuam em **`config/imagem.conf`**, em duas seções:

- **`[pacotes]`** — base do sistema, ferramentas e serviços.
- **`[pacotes-desktop]`** — tudo que é do ambiente gráfico.

Cada linha é um pacote. Linhas com `#` são comentários. Exemplo:

```text
[pacotes]
htop
fastfetch
neovim

[pacotes-desktop]
gnome-shell
nautilus
```

O `gnome-shell` fica em `[pacotes-desktop]`, mas é instalado em uma etapa
própria do `Containerfile`, com `--setopt=install_weak_deps=False` (apenas
dependências obrigatórias). O restante da lista é instalado normalmente, com
as dependências fracas habilitadas.

> **Estas duas listas são a única fonte de pacotes da imagem.** Habilitar um
> repositório (RPM Fusion, Terra ou Negativo17) **não instala nada**: apenas
> deixa o repositório disponível. Se você quer um codec, driver ou aplicativo
> que está lá, adicione o nome do pacote em `[pacotes]` ou
> `[pacotes-desktop]`.
>
> A única exceção é o grupo `@multimedia`, controlado pela opção `MULTIMEDIA`
> (veja abaixo).

O `Containerfile` procura `gnome-shell` na lista antes de rodar essa etapa.
Se a linha existir, instala o GNOME sem dependências fracas; se não existir,
a etapa é ignorada automaticamente.

> **Para trocar de ambiente gráfico:** substitua os pacotes do GNOME pelos do
> novo ambiente (KDE, XFCE etc.) em `[pacotes-desktop]`. Ao remover a linha
> `gnome-shell`, a etapa do GNOME no `Containerfile` deixa de rodar — não é
> preciso editar o `Containerfile`.

#### Multimídia do GNOME (`MULTIMEDIA`)

A opção `MULTIMEDIA`, no topo do `imagem.conf`, controla o grupo
`@multimedia`:

```text
MULTIMEDIA=auto
```

| Valor | Comportamento |
| --- | --- |
| `auto` | Com `RPMFUSION=false`, instala `@multimedia` do Fedora. Com `RPMFUSION=true`, **não instala** automaticamente. |
| `true` | Instala `@multimedia` sempre. Com RPM Fusion habilitado, pode vir dos pacotes `freeworld`. |
| `false` | Nunca instala `@multimedia` automaticamente. |

O padrão é `auto`. O motivo de não instalar com `RPMFUSION=true` é que os
pacotes `freeworld` do RPM Fusion **costumam quebrar com frequência** —
principalmente quando a versão do Fedora e a do RPM Fusion ficam
descompassadas. Assim:

- **RPM Fusion desligado:** você ganha o grupo multimídia do Fedora, que é a
  opção mais estável.
- **RPM Fusion ligado:** o repositório fica disponível, mas o grupo não é
  instalado sozinho. Adicione apenas os pacotes que você realmente quer em
  `[pacotes]`, ou use `MULTIMEDIA=true` se aceitar o risco.

Para descobrir o nome exato de um pacote no Fedora:

```bash
dnf5 search nome-do-pacote
```

> **Atenção:** um nome errado derruba o build com
> `No match for argument`. Confira antes de enviar.

#### Repositórios extras

No topo do `imagem.conf`, há três opções `true`/`false`:

```text
RPMFUSION=false
TERRA=false
NEGATIVO17=false
```

Neste repositório, **todas vêm desligadas por padrão**. Para habilitar uma
delas, troque o valor para `true`.

| Opção | O que habilita |
| --- | --- |
| `RPMFUSION` | RPM Fusion **free** e **nonfree** |
| `TERRA` | Repositório **Terra** |
| `NEGATIVO17` | Repositório **Negativo17 multimedia** |

> **Habilitar não é instalar.** Esses toggles apenas criam os arquivos
> `.repo` e importam as chaves GPG. Nenhum codec, GStreamer, driver ou
> aplicativo é instalado por causa deles. Quem instala pacotes são as listas
> `[pacotes]` e `[pacotes-desktop]`.

Depois de habilitar, instale o que você quiser listando o pacote normalmente:

```text
[pacotes]
ffmpeg
gstreamer1-plugins-bad-freeworld
```

O script responsável por habilitar os repositórios é o
`config/build/enable-repos.sh`. Ele **não** executa
`dnf install`: baixa os arquivos de configuração oficiais e importa as chaves
GPG. Assim, o repositório fica disponível, mas a escolha dos pacotes continua
100% nas suas listas.

> **RPM Fusion e Negativo17 não podem ser usados juntos.** Os dois fornecem
> pacotes de GStreamer/codecs com os mesmos arquivos, e o build falha com
> conflito entre `gstreamer1-plugins-bad-freeworld` (RPM Fusion) e
> `gstreamer1-plugins-bad` (Negativo17). O `prepare-config.sh` detecta isso
> antes do build e mostra uma mensagem clara. Escolha um dos dois.

Para conferir depois, dentro da imagem ou do sistema instalado:

```bash
dnf5 repolist
```

### 7.6 Adicione Flatpaks

Os aplicativos Flatpak ficam na seção `[flatpaks]` de `config/imagem.conf`.
Você só precisa informar o **ID do app no Flathub**, um por linha:

```text
[flatpaks]
# Calculadora do GNOME
org.gnome.Calculator

# Navegador
org.mozilla.firefox
```

O script de build transforma essa lista no formato que o `flatpak preinstall`
entende, com `Branch=stable`. Ou seja: não é preciso escrever
`[Flatpak Preinstall ...]` nem `Branch=` — basta o ID.

Regras:

- Use o **ID exato** do aplicativo no Flathub (por exemplo,
  `org.mozilla.firefox`).
- Um ID por linha, sem espaços.
- Linhas com `#` são comentários.
- A branch usada é sempre `stable` (o padrão da maioria dos apps).

Para descobrir o ID, use a busca do Flatpak ou o site do Flathub:

```bash
flatpak search calculadora
```

No Flathub, o ID aparece na página do app (em **Install** / **Comando de
instalação**).

Depois de editar a lista:

```bash
git add config/imagem.conf
git commit -m "Adiciona Flatpaks"
git push origin main
```

O push publica uma nova imagem. Na máquina instalada, `sudo bootc upgrade` e
reboot aplicam a lista nova; o `post-install.service` roda
`flatpak preinstall` de novo e instala apenas o que falta. Se quiser forçar na
hora, sem esperar o próximo boot:

```bash
sudo flatpak preinstall --system -y --noninteractive
```

> A instalação é **idempotente**: apps que já existem são ignorados e apps que
> o usuário removeu não voltam sozinhos. Só a diferença entre a lista e o que
> está instalado é aplicada.

### 7.7 Personalize o sistema

- **Versão do Fedora, nome da imagem, Flatpaks, pacotes, ambiente gráfico,
  comandos personalizados e repositórios:** `config/imagem.conf`.
- **Grupo multimídia (`@multimedia`):** opção `MULTIMEDIA` em
  `config/imagem.conf`.
- **Idioma:** `config/system/locale.conf`.
- **Teclado do console:** `config/system/vconsole.conf`.
- **Swap em RAM:** `config/system/zram-generator.conf`.
- **Flatpaks do primeiro boot:** `config/imagem.conf` (lista),
  `config/systemd/post-install.service` (quem executa) e
  `config/systemd/post-install.timer` (quando executa) — passo a passo na
  [seção 7.6](#76-adicione-flatpaks).
- **Argumentos de kernel:** `config/kernel/10-btrfs-compress.toml`
  (compressão btrfs).
- **Log do `tuned-ppd`:** `config/tmpfiles/tuned-log.conf` (diretório e
  contexto SELinux).
- **Arquivos novos:** adicione o arquivo na pasta `config/` mais adequada e um
  `install -Dm644` no `Containerfile` para o destino final dentro de um `RUN`.

### 7.8 Teste o build localmente (opcional, mas recomendado)

```bash
# Lê a versão configurada em config/imagem.conf.
FEDORA_VERSION=$(awk -F= '/^FEDORA_VERSION=/{print $2; exit}' config/imagem.conf)

sudo podman build \
  --security-opt label=disable \
  --build-arg FEDORA_VERSION="$FEDORA_VERSION" \
  -t localhost/gnome-minimal:test \
  -f Containerfile .
```

O parâmetro `--security-opt label=disable` evita problemas de SELinux durante
o build. O `--build-arg FEDORA_VERSION` mantém o build local alinhado ao
`config/imagem.conf`; o workflow faz isso automaticamente. Se o lint passar, a
imagem está consistente.

Para abrir um shell dentro da imagem e conferir pacotes:

```bash
sudo podman run --rm -it localhost/gnome-minimal:test bash
```

Dentro dele, você pode rodar, por exemplo:

```bash
rpm -q gnome-shell
bootc container lint
```

### 7.9 Publique no GHCR

```bash
git add -A
git commit -m "Minha personalização"
git push origin main
```

O GitHub Actions vai:

1. Ler e validar o `config/imagem.conf`.
2. Construir a imagem.
3. Otimizar as camadas com `bootc-base-imagectl rechunk`.
4. Publicar em `ghcr.io/` + o valor de `IMAGE_NAME`.
5. Criar as tags `latest`, `main`, `<versão>-latest` (por exemplo, `45-latest`)
   e `sha-<commit>`.

Acompanhe em **Actions** no GitHub. No fim, a imagem aparece em **Packages**.

O workflow também roda automaticamente todos os dias (às 5h UTC) e pode ser
disparado manualmente em **Actions → Build e Push da Imagem Bootc → Run
workflow**. Isso é útil para reconstruir a imagem sem alterar nenhum arquivo.
Mudanças apenas no `README.md` não disparam o build.

### 7.10 Deixe o pacote público (ou faça login)

Por padrão, pacotes do GHCR podem ficar privados. Para instalar sem login:

1. Abra **Packages** no seu perfil ou na página do repositório.
2. Entre no pacote com o nome definido em `IMAGE_NAME` no
   `config/imagem.conf` (por exemplo, `gnome-minimal`).
3. Acesse **Package settings → Change visibility → Public**.

Se preferir manter o pacote privado, faça login na máquina que vai instalar:

```bash
podman login ghcr.io
```

### 7.11 Instale a sua imagem

Em uma máquina que já usa `bootc` (Fedora Silverblue, Kinoite, outra imagem
`bootc` etc.):

```bash
sudo bootc switch ghcr.io/SEU-USUARIO/NOME-DO-SEU-REPOSITORIO:latest
sudo systemctl reboot
```

Após o reboot, confira:

```bash
bootc status
```

Você verá a imagem e o digest em uso.

> **Dica de segurança:** teste primeiro em uma máquina virtual. O repositório
> [anaconda-webui-bootc-installer](https://github.com/Ferlinuxdebian/anaconda-webui-bootc-installer)
> gera uma ISO que instala a imagem do zero em VM ou hardware real.

### 7.12 Atualize depois de mudar algo

Sempre que você alterar arquivos que entram na imagem e fizer push, uma nova
imagem é publicada. Na máquina:

```bash
sudo bootc upgrade --check   # existe versão nova?
sudo bootc upgrade           # baixa e prepara
sudo systemctl reboot        # aplica
```

---

## 8. Atualização, inspeção e rollback

```bash
# Ver a imagem atual, o digest e o deployment anterior
bootc status

# Verificar se há atualização disponível
sudo bootc upgrade --check

# Aplicar a atualização
sudo bootc upgrade
sudo systemctl reboot

# Voltar para a imagem anterior
sudo bootc rollback
sudo systemctl reboot
```

O rollback é a maior vantagem do sistema atômico: a imagem anterior continua
no disco. Se uma atualização quebrar o boot ou um driver, você volta com um
comando, sem reinstalar nada.

---

## 9. Cuidados importantes

- **`/usr` é somente leitura.** O sistema monta `/usr` como read-only; não há
  como alterá-lo na máquina em execução. Toda mudança permanente entra na
  imagem, neste repositório.
- **Não instale pacotes com `dnf install` no sistema em execução.** O lugar
  certo é a imagem ou um Flatpak.
- **`/etc` e `/var` persistem.** Configurações e dados ficam, mas evite
  depender de ajustes manuais que não estejam documentados na imagem.
- **Teste em VM antes de trocar a máquina principal.**
- **Cada push na `main` que altere arquivos da imagem gera uma publicação.**
  Se quiser testar sem publicar, use um branch e ajuste o workflow, ou faça o
  build local.
- **O build precisa de espaço em disco.** A etapa de limpeza no topo do
  workflow existe para isso.

---

## 10. Problemas comuns

**`No match for argument: <pacote>`**
O pacote não existe na versão do Fedora configurada ou o nome está errado.
Confira com `dnf5 search`. Se o nome tiver o número da versão (por exemplo,
`f45-backgrounds-gnome`), use `f@FEDORA_VERSION@-backgrounds-gnome` para que
ele acompanhe o valor de `FEDORA_VERSION`.

**`FEDORA_VERSION deve ser um número inteiro`**
O valor em `config/imagem.conf` precisa ser apenas o número da versão, como
`45` ou `46` — sem `f`, sem `Fedora` e sem espaços.

**Um comando de `[comandos]` falhou**
O build interrompe no primeiro comando com erro (`set -euo pipefail`). Leia a
mensagem no log do Actions, corrija a linha em `config/imagem.conf` e publique
de novo. Evite comandos interativos.

**O workflow para com `IMAGE_NAME não configurado`**
O valor de `IMAGE_NAME` em `config/imagem.conf` ainda é o do template
(`ferlinuxdebian/gnome-minimal`), mas o repositório tem outro nome. Troque pelo
formato `usuario/repositorio`, usando o mesmo nome do repositório no GitHub.

**`Linting: Unexpected runtime error running lint runtime-deps: ... a path led outside of the filesystem`**
Algum link simbólico dentro da imagem aponta para fora da raiz. Use links
relativos (`ln -vrs`), como no `Containerfile` deste projeto.

**`Lint warning: nonempty-run-tmp`**
Sobrou conteúdo em `/run` ou `/tmp`. Remova esses arquivos antes do
`bootc container lint` (o projeto já faz isso com `/run/dnf` e
`/run/selinux-policy`).

**O build falha com conflito entre `gstreamer1-plugins-bad-freeworld` e `gstreamer1-plugins-bad`**
`RPMFUSION` e `NEGATIVO17` estão `true` ao mesmo tempo. Escolha apenas um
deles.

**`bootc switch` pede login**
A imagem está privada. Torne o pacote público no GitHub ou execute
`podman login ghcr.io`.

**O workflow falha no login/push do GHCR**
Confirme duas coisas: `permissions: packages: write` no job (o workflow já
inclui) e **Settings → Actions → General → Workflow permissions** definido como
**Read and write permissions** no repositório. Sem a segunda opção, o token não
tem permissão de escrita e o push da imagem é negado. Verifique também se o
pacote ainda não existe com outro dono.

**A máquina não sobe depois do `switch`**
No menu do bootloader, selecione a entrada anterior ou execute
`sudo bootc rollback` a partir de um sistema de recuperação.

**`tuned-ppd.service` aparece como failed**
O sintoma clássico é o contexto SELinux de `/var/log/tuned`:

```bash
ls -Zd /var/log/tuned
```

Se aparecer `var_log_t` em vez de `tuned_log_t`, o `tuned-ppd` não consegue
escrever o log e sai com status 1. A imagem nova corrige isso automaticamente
no boot seguinte após o upgrade, porque o `tuned-log.conf` reaplica o contexto
via `systemd-tmpfiles`. Para corrigir na hora, sem esperar o upgrade:

```bash
sudo restorecon -Rv /var/log/tuned
sudo systemctl reset-failed tuned-ppd.service
sudo systemctl restart tuned-ppd.service
```

Para ver o erro real, não use `-p err` — o traceback do Python é registrado
com prioridade `info`:

```bash
journalctl -u tuned-ppd.service -b --no-pager
```

Se aparecer `TuneD not found on the DBus`, o problema é o `tuned.service`:

```bash
systemctl status tuned.service
journalctl -u tuned.service -b --no-pager
```

**Os Flatpaks não instalaram no primeiro boot**
O `post-install.timer` dispara o `post-install.service` 10 segundos depois do
`graphical.target`. O serviço espera a rede e executa `flatpak preinstall`; a
primeira execução baixa os aplicativos da lista e pode demorar alguns minutos.
Verifique:

```bash
systemctl status post-install.timer
systemctl status post-install.service
journalctl -u post-install.service -b
flatpak list --system
```

Se a rede ainda não estiver disponível, o serviço tenta de novo a cada 60
segundos; ele também roda outra vez no próximo boot junto com o timer. Para
forçar manualmente:

```bash
sudo flatpak preinstall --system -y --noninteractive
```

Se o timer estiver inativo, confira se ele está habilitado para o
`graphical.target`:

```bash
systemctl is-enabled post-install.timer
systemctl list-timers post-install.timer
```

Se um app não existir mais no Flathub, o `preinstall` falha naquele item.
Confira a seção `[flatpaks]` de `config/imagem.conf` e remova ou corrija a
linha.

---

## 11. Gerando uma ISO de instalação

A geração de ISO **não fica neste repositório**. Use o projeto dedicado, que
usa o Anaconda WebUI para instalar uma imagem `bootc` em disco:

**https://github.com/Ferlinuxdebian/anaconda-webui-bootc-installer**

```bash
git clone https://github.com/Ferlinuxdebian/anaconda-webui-bootc-installer.git
cd anaconda-webui-bootc-installer

sudo just build ghcr.io/SEU-USUARIO/NOME-DO-SEU-REPOSITORIO:latest
sudo just create-iso
```

É a forma mais simples de testar a sua imagem em uma máquina virtual.

---

## 12. Próximos passos

- **Assinatura e verificação de imagens bootc:**
  https://github.com/Ferlinuxdebian/bootc-gnome-minimal-f45
- **ISO com Anaconda WebUI:**
  https://github.com/Ferlinuxdebian/anaconda-webui-bootc-installer
- **Documentação oficial do bootc:**
  https://bootc.dev

---

## 13. Glossário rápido

- **Atômico:** sistema cuja base é trocada em bloco, não pacote a pacote.
- **bootc:** ferramenta que instala e atualiza sistemas a partir de imagens
  OCI.
- **Containerfile:** receita de build da imagem.
- **Digest:** identificador imutável de uma imagem (`sha256:...`).
- **GHCR:** GitHub Container Registry, onde as imagens são publicadas.
- **Imagem OCI:** pacote padronizado com o sistema de arquivos base.
- **Lint:** validação automática das regras de uma imagem `bootc`.
- **Rechunk:** reorganização de camadas para reduzir o download de updates.
- **Rollback:** voltar para o deployment anterior.
- **Tag:** apelido móvel de uma imagem, como `latest`.

---

## Licença

CC BY 4.0 — veja `LICENSE.md`.
