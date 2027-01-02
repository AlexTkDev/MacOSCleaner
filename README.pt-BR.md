<div align="center">
  <h1 align="center">
    <img src=".github/logo.png?v=3" alt="MacOS Cleaner Logo" width="130"><br>
    <b>MacOS Cleaner</b>
  </h1>
  <p>
    Limpador e desinstalador de aplicativos gratuito, nativo e focado em privacidade para macOS.<br>
    Desenvolvido com Swift 6 e SwiftUI. Revise tudo antes de limpar. Os arquivos excluídos vão para o Lixo por padrão.
  </p>

  <p>
    <strong>Requisitos: macOS 26.0 ou posterior. Somente Apple Silicon (Macs com Intel não são suportados).</strong>
  </p>

  <p>
    <a href="README.md"><img src="https://img.shields.io/badge/English-333333?style=flat" alt="English"></a>
    <a href="README.zh-CN.md"><img src="https://img.shields.io/badge/%E7%AE%80%E4%BD%93%E4%B8%AD%E6%96%87-333333?style=flat" alt="简体中文"></a>
    <a href="README.zh-TW.md"><img src="https://img.shields.io/badge/%E7%B9%81%E9%AB%94%E4%B8%AD%E6%96%87-333333?style=flat" alt="繁體中文"></a>
    <a href="README.ja.md"><img src="https://img.shields.io/badge/%E6%97%A5%E6%9C%AC%E8%AA%9E-333333?style=flat" alt="日本語"></a>
    <a href="README.ko.md"><img src="https://img.shields.io/badge/%ED%95%9C%EA%B5%AD%EC%96%B4-333333?style=flat" alt="한국어"></a>
    <a href="README.es.md"><img src="https://img.shields.io/badge/Espa%C3%B1ol-333333?style=flat" alt="Español"></a>
    <a href="README.pt-BR.md"><img src="https://img.shields.io/badge/Portugu%C3%AAs%20%28BR%29-007AFF?style=flat" alt="Português (BR)"></a>
  </p>

  <p>
    <a href="https://github.com/AlexTkDev/MacOSCleaner/releases/latest/download/MacOSCleaner.dmg"><img src="https://img.shields.io/badge/Direct_Download-.dmg-007AFF?style=for-the-badge&logo=apple&logoColor=white" alt="Baixar DMG"></a>
    &nbsp;
    <a href="https://alextkdev.github.io/MacOSCleaner/"><img src="https://img.shields.io/badge/Official_Website-Visit_Site-238636?style=for-the-badge&logo=safari&logoColor=white" alt="Site oficial"></a> &nbsp; <a href="https://github.com/AlexTkDev/MacOSCleaner"><img src="https://img.shields.io/github/stars/AlexTkDev/MacOSCleaner?style=for-the-badge&logo=github&label=Star%20on%20GitHub&color=f5c518" alt="Dar estrela ao MacOSCleaner no GitHub"></a>
  </p>

  <p>
    <a href="https://github.com/AlexTkDev/MacOSCleaner/releases/latest"><img src="https://img.shields.io/github/v/release/AlexTkDev/MacOSCleaner?style=flat&logo=apple&logoColor=white&color=007AFF" alt="Release"></a>
    <a href="https://github.com/AlexTkDev/MacOSCleaner/actions/workflows/build.yml"><img src="https://img.shields.io/github/actions/workflow/status/AlexTkDev/MacOSCleaner/build.yml?branch=release&style=flat&label=CI" alt="CI"></a>
    <a href="https://github.com/AlexTkDev/MacOSCleaner/releases"><img src="https://img.shields.io/github/downloads/AlexTkDev/MacOSCleaner/total?style=flat" alt="Downloads"></a>
    <a href="https://github.com/AlexTkDev/MacOSCleaner/commits/release"><img src="https://img.shields.io/github/last-commit/AlexTkDev/MacOSCleaner/release?style=flat" alt="Last commit"></a>
    <a href="https://apple.com"><img src="https://img.shields.io/badge/macOS-26%2B-black?style=flat&logo=apple&logoColor=white" alt="macOS 26+"></a>
    <a href="https://swift.org"><img src="https://img.shields.io/badge/Swift-6.0-FA7343?style=flat&logo=swift&logoColor=white" alt="Swift 6"></a>
    <a href="https://developer.apple.com/xcode/swiftui/"><img src="https://img.shields.io/badge/SwiftUI-Native-0071E3?style=flat&logo=swift&logoColor=white" alt="SwiftUI"></a>
    <img src="https://img.shields.io/badge/Languages-14-success?style=flat" alt="Idiomas: 14">
    <a href="LICENSE"><img src="https://img.shields.io/badge/License-GPLv3%2BCommons-blue?style=flat" alt="Licença"></a>
    <a href="SECURITY.md"><img src="https://img.shields.io/badge/Security-Policy-blue?style=flat" alt="Política de segurança"></a>
  </p>

  <p>
    <a href="https://trendshift.io/repositories/105013" target="_blank" rel="noopener">
      <img src="https://trendshift.io/api/badge/trendshift/repositories/105013/daily?language=Swift" alt="#10 Swift Repository Of The Day on Trendshift" width="250" height="55">
    </a>
    <a href="https://theusefulmedia.com/apps/usefuls/2026/macoscleaner/?utm_source=badge"><img src="https://theusefulmedia.com/apps/api/usefuls/badge/macoscleaner--mac.svg?t=dark" alt="The Usefuls 2026: Mac App of the Year" height="55">
</a>
  </p>

  <p>
    <a href="#features">✨ Recursos</a> &nbsp;•&nbsp;
    <a href="#demo">🎬 Demo</a> &nbsp;•&nbsp;
    <a href="#build-from-source">🛠️ Compilar do código-fonte</a> &nbsp;•&nbsp;
    <a href="https://github.com/AlexTkDev/MacOSCleaner/discussions/66">🗺️ Roadmap</a> &nbsp;•&nbsp;
    <a href="https://github.com/AlexTkDev/MacOSCleaner/wiki">📖 Documentação</a>
  </p>
</div>

---

<a id="safety"></a>
## 🛡️ Segurança e arquitetura

| Princípio | Implementação técnica |
| :--- | :--- |
| **Sem telemetria** | Sem daemons em segundo plano, análises ou logs remotos. Apenas as verificações opcionais de atualização via GitHub Releases usam a rede (configurável nos Ajustes). |
| **Exclusão segura** | Limpeza, Desinstalador, Analisador de Espaço em Disco, Localizador de Duplicatas e Serviços de Inicialização movem arquivos para o Lixo (`trashItem(at:)`) por padrão. Ignorar o Lixo é uma opção nos Ajustes e vem desativada por padrão. Gerenciadores de pacotes, Docker, runtimes de simulador, limpeza de DNS e redução de snapshots do Time Machine executam o comando próprio da ferramenta e não passam pelo Lixo. |
| **Caminhos protegidos** | **Sistema e SIP:** Recusa caminhos SIP, `/System`, `/bin`, `/sbin`, `/private`, caches de fontes/ícones (`com.apple.fontd`, `com.apple.iconservices`, `/Library/Fonts`, `~/Library/Fonts`) e diretórios Darwin por usuário (`/var/folders/…/C`, `…/X`). `/Library` e `/usr` são recusados, exceto locais conhecidos de cache e ferramentas.<br>**Pastas do usuário:** Protege Documentos, Mesa, Transferências, Filmes, Música e Imagens. Arquivos internos só podem ser removidos quando você mesmo os seleciona (por exemplo, em Arquivos Grandes ou Duplicatas).<br>**Segredos e IDEs:** Bloqueia `~/.ssh`, `~/.gnupg`, `.env`, `.npmrc`, `.yarnrc`, `.pypirc`, pastas de IDE (`.vscode`, `.idea`, `.zed`) e favoritos do Finder (`FavoriteItems.sfl3` / `.sfl4`). |
| **Verificação não destrutiva** | A verificação nunca fecha apps nem altera arquivos. A limpeza solicita que os apps abertos sejam encerrados e nunca os força a fechar. |
| **Seus dados continuam seus** | Restos que parecem licenças, jogos salvos, chaves, documentos, bancos de dados ou discos de máquinas virtuais são listados com um motivo, mas nunca vêm pré-selecionados. O mesmo vale para arquivos compartilhados com outro app instalado do mesmo desenvolvedor. |
| **Código disponível** | Swift 6 nativo com actors e concorrência estruturada. As regras principais de limpeza e verificação estão em código-fonte legível. |
| **IA no dispositivo** | Hashes de arquivos e explicações do `FoundationModels` são executados localmente no seu Mac, sem chamadas à nuvem. |
| **Interface nativa** | Desenvolvida com SwiftUI e materiais Liquid Glass do macOS 26. Sem Electron ou wrappers web. |

---

<a id="demo"></a>
## 🎬 Demo e capturas de tela

<p align="center">
  <a href="https://youtu.be/WRcOeyLliuE">
    <img src="https://img.shields.io/badge/▶️_Watch_on_YouTube-Demo_Video-FF0000?style=for-the-badge&logo=youtube&logoColor=white" alt="Assistir ao vídeo de demonstração no YouTube">
  </a>
  <a href="https://youtu.be/WRcOeyLliuE">
    <img src="assets/screenshots/Dashboard_v3-2.png" alt="Assistir à demonstração do MacOSCleaner no YouTube" width="90%">
  </a>
</p>

<p align="center">
  <img src="assets/screenshots/Cleanup_Scan_v3-2.png" width="48%" alt="Limpeza Inteligente">
  <img src="assets/screenshots/Uninstaller_2_versions_v3-2.png" width="48%" alt="Desinstalador">
</p>
<p align="center">
  <img src="assets/screenshots/Privacy_v3-2.png" width="48%" alt="Privacidade">
  <img src="assets/screenshots/Disk_analyzer_v3-2.png" width="48%" alt="Analisador de Espaço em Disco">
</p>

<p align="center">
  <a href="assets/screenshots">Ver capturas de tela em alta resolução</a>
</p>

---

## 🚀 Download e instalação rápidos

1. **Download direto:** Baixe [`MacOSCleaner.dmg`](https://github.com/AlexTkDev/MacOSCleaner/releases/latest/download/MacOSCleaner.dmg) (notas de lançamento e SHA-256 em [GitHub Releases](https://github.com/AlexTkDev/MacOSCleaner/releases/latest)).
2. **Montar e arrastar:** Abra o `.dmg` e arraste `MacOSCleaner.app` para `/Applications`.
3. **Se o macOS informar que não pode verificar o MacOSCleaner:** No macOS 26, o Gatekeeper pode bloquear a primeira abertura (“A Apple não pôde verificar se ‘MacOSCleaner’ está livre de malware”) porque o app usa assinatura ad-hoc. Faça isso apenas com o DMG da página oficial do [GitHub Releases](https://github.com/AlexTkDev/MacOSCleaner/releases/latest).
   1. Mova `MacOSCleaner.app` para `/Applications` (passo 2).
   2. Tente abri-lo uma vez. Em seguida, vá em **Ajustes do Sistema → Privacidade e Segurança**, role para baixo, clique em **Abrir Mesmo Assim** e confirme.
   3. Ou, no Terminal:

      ```bash
      xattr -dr com.apple.quarantine /Applications/MacOSCleaner.app
      ```

      > *Isso remove o sinalizador de quarentena que o macOS define nesse download. Não altera o app nem a segurança do sistema.*

---

<a id="features"></a>
## ✨ Recursos

### 🧹 Limpeza Inteligente
- **41 categorias de limpeza:** Cobre caches do sistema, logs de usuário, caches de navegadores, **311** aplicativos e **117** toolchains de desenvolvimento (Xcode, Docker, `uv`, `mise`, Rust, Go `modcache`, Python, Node, CocoaPods).
- **Caches de projetos e IA:** Detecta pastas antigas de build de projetos (verificadas por marcadores de projeto), instaladores esquecidos (`.dmg`, `.pkg`, `.iso`, `.zip` inspecionados sem montar), modelos locais de IA (Ollama, Hugging Face, LM Studio, MLX, Whisper), caches do Claude Code e WhisperKit, e redução segura de snapshots do Time Machine (`thinlocalsnapshots`).
- **Segurança em navegadores:** Foca em padrões exatos de cache por ID de pacote — perfis e extensões permanecem intactos. Itens apenas para revisão ficam desmarcados por padrão.
- **Modos de verificação:** **Economy** (prioridade de utilitário) ou **Power** (núcleos de desempenho, prioridade alta) em Ajustes → Limpeza, aplicados a todas as seções. A primeira execução escolhe o modo pelo hardware (≤ 4 P-cores ou ≤ 8 GB de RAM usam Economy por padrão; Apple Silicon com mais núcleos usa Power), e Power reduz para Economy no Modo de Pouca Energia ou sob pressão térmica.
- **Arquivos grandes, backups e Homebrew:** Arquivos Grandes e Antigos lista itens acima de 50, 100 ou 500 MB com datas de última abertura. Backups do iOS são agrupados por dispositivo. `brew autoremove` é um item separado. **Selecionar tudo** nunca marca dados do usuário.
- **Exclusões e histórico:** Exclua pastas e volumes de todas as verificações em Ajustes → Limpeza. Limpezas permanentes informam a mudança no espaço livre APFS, o histórico abre com `⌘Y` e os logs de depuração aparecem somente quando o modo de depuração está ativado.

### 🗑️ Desinstalador e Restos
- **Descoberta ampla:** Encontra apps em `/Applications`, `~/Applications` e `/Volumes/.../Applications` graváveis (incluindo alvos `.app` por link simbólico), mesmo quando a indexação do Spotlight está desativada.
- **Verificação profunda de restos:** Indexa **30** sinais de evidência e **2,640** caminhos conhecidos de resíduos usando concorrência limitada e pouca memória.
- **Remoção em 3 etapas:** Envia solicitação para encerrar, executa `launchd` bootout e depois move os arquivos para o Lixo. Se um app não fechar (por exemplo, por um documento não salvo), a remoção é interrompida e nada é excluído. Inclui limpeza do Dock, chips TCC inline, selos exclusivos para Intel e correspondência por limites de palavra para evitar falsos positivos.
- **Filtros e Redefinir Dados:** Ordene por tamanho, último uso ou nome e filtre apps não usados (3/6/12 meses) e apps Intel. **Redefinir Dados** limpa os arquivos selecionados de um app mantendo o app instalado.
- **Múltiplas versões e permissões:** Com várias versões instaladas, remover uma exclui apenas seu `.app` e mantém os dados compartilhados. Apps pertencentes ao root pedem senha de administrador, e erros de permissão direcionam aos ajustes de Gerenciamento de Apps e Acesso Total ao Disco.
- **Scanner independente de restos:** Agrupa resíduos por app, encontra entradas órfãs do Homebrew Caskroom, suporta elevação de administrador, organiza `LaunchAgents`/`LaunchDaemons` sob `Launch Agents` e ignora serviços ativos do Homebrew, MacPorts e Nix para que ferramentas CLI não sejam sinalizadas.
- **Aviso de reinicialização:** Exibe um banner de reinicialização ao remover daemons do sistema, pacotes `.kext`/`.systemextension`, auxiliares privilegiados ou plug-ins de hardware.

### 🗂️ Localizador de Duplicatas e Analisador de Espaço em Disco
- **Localizador de Duplicatas:** Visualização dividida Mestre-Detalhe com verificação em 3 etapas (tamanho → SHA-256 dos primeiros 4 KB → SHA-256 completo), Visualização Rápida (`Space`), prévias de fotos em alta resolução, caminhos truncados no meio e `Selecionar Todas as Duplicatas` / `Desmarcar tudo`. Os arquivos passam por novo hash antes da remoção, arquivos modificados são ignorados e uma cópia intacta sempre permanece. Clones APFS e hardlinks são marcados e considerados no tamanho recuperável.
- **Analisador de Espaço em Disco:** Navegação sob demanda por pastas com breadcrumbs, dimensionamento por blocos alocados APFS (`totalFileAllocatedSizeKey`), deduplicação de hardlinks, Visualização Rápida (`Space`) e filtros por categoria (Vídeos, Áudio, Fotos, Apps, Documentos, Arquivos).
- Ambas as ferramentas aceitam pastas arrastadas, ignoram arquivos do iCloud descarregados sem baixá-los e analisam apenas os volumes externos que você escolher.

### ⚙️ Processos, Serviços de Inicialização e Privacidade
- **Processos e Serviços de Inicialização:** Monitor de CPU/RAM em tempo real (protegendo `kernel_task` e `launchd`), além de Serviços de Inicialização agrupando LaunchAgents, LaunchDaemons e Itens de Início de Sessão (`sfltool dumpbtm`) com verificação de assinatura de código (filtro `Requer atenção`), desativação/bootout e remoção. Desativar um item de inicialização não fecha o app se ele estiver aberto.
- **Órfãos de IA e MCP:** Encontra agentes de IA e servidores MCP em execução sem processo pai ou ociosos além do limite definido (2, 4 ou 8 horas). Lê apenas `argc/argv` via `KERN_PROCARGS2` e nunca lê `envp`, portanto variáveis de ambiente e chaves de API nunca são acessadas. Processos gerenciados pelo `launchd` e sua lista de permissões não são tocados.
- **Privacidade:** Auditoria somente leitura de permissões TCC (`tccutil reset` para concessões do usuário), snapshot sob demanda de sockets ativos para processos do UID atual e auditoria somente leitura de extensões de navegador com classificações de risco no Safari, Chrome, Edge, Brave, Arc e Firefox.
- **Painel em tempo real:** Exibe espaço Usado, Livre, Purgeable e Disponível, com Disponível correspondendo ao Finder. Anéis progressivos de uso do disco animam o progresso por categoria e contagens de bytes em tempo real durante a verificação, acompanhados de cartões redesenhados de Operações recentes (datas relativas, barras proporcionais de espaço liberado e chips de modo `Lixo` / `Permanente` / `Misto`).

### 🧠 macOS nativo e Apple Intelligence
- `FoundationModels` no dispositivo classifica itens como seguros, de cautela ou de perigo, com explicações em streaming e uma visão geral de armazenamento do Apple Intelligence nos Ajustes.
- Automação com Siri e Atalhos por meio de **6 App Intents**, com autenticação obrigatória para ações destrutivas.
- Interface nativa Swift 6 / SwiftUI Liquid Glass com barra de navegação lateral de `48pt`, atalhos de teclado (`⌘1`–`⌘9`, `⌘Y`, `⌘,`, `⌘F`) e **14 idiomas** (incluindo árabe RTL).

<details>
<summary>Detalhes técnicos</summary>

- **Desempenho e Shell:** `ScanResourcePolicy` (`Economy` / `Power`, mesmas categorias em ambos os modos; categorias e cálculos de tamanho de diretório que excedem o tempo limite tentam novamente uma vez com `2×` do tempo limite e fallback `Tamanho desconhecido`), executor `BlockingIO` fora do pool com `CancellationFlag`, `CleanupEventBatcher`, cache `PATH` single-flight `UserShellEnvironment` (aspas para `fish` / `nushell`), proteções de segurança `DarwinUserDirectories` e reinicialização do sistema via `loginwindow`.
- **Desinstalador e Tamanhos:** `ResidualScanIndex` de passagem única (snapshot em lote de `URLResourceValues`), verificação de assinatura `SecStaticCode` em processo, cálculo iterativo POSIX de tamanho de diretório (`fstatat` com `SF_DATALESS` e proteção contra ciclos de inode), preservação de nomes plist com versão (por exemplo `python3.8.plist`) e verificação de serviços ativos `homebrew.mxcl.*` / `homebrew.cask.*` / MacPorts / Nix.
- **APIs de sistema e privacidade:** URI SQLite somente leitura (`?mode=ro&immutable=1`) para `TCC.db`, snapshots de sockets com `libproc` (`proc_pidfdinfo`), navegação para abas de extensões no Chromium via Apple Events (com fallback para área de transferência).
- **App Intents:** `GetStorageStatusIntent` (somente leitura), além de `CleanCategoryIntent`, `CleanDeveloperCachesIntent`, `EmptyTrashIntent`, `RunScheduledCleanupIntent` e `CleanOrphanedAIAgentsIntent` protegidos por `.requiresAuthentication`.
- **Contêineres de UI:** `GlassEffectContainer`, `HSplitView`, `LazyVStack`.
- **Localizações (14):** inglês, russo, ucraniano, alemão, francês, espanhol, italiano, japonês, chinês simplificado e tradicional, coreano, polonês, português do Brasil e árabe.

</details>

Descrições completas dos recursos estão na [Wiki do MacOSCleaner](https://github.com/AlexTkDev/MacOSCleaner/wiki). Guias práticos de limpeza estão em [Developer Cleanup Guides](https://alextkdev.github.io/MacOSCleaner/guides/).

---

<a id="build-from-source"></a>
## 🛠️ Compilar do código-fonte

**Pré-requisitos:** macOS 26.0+, Xcode 26+, [XcodeGen](https://github.com/yonaskolb/XcodeGen).

```bash
git clone https://github.com/AlexTkDev/MacOSCleaner.git
cd MacOSCleaner/MacOSCleaner
xcodegen
open MacOSCleaner.xcodeproj
```

Compile e execute com **⌘R**, ou execute os testes com **⌘U**.

### Verificar somas de verificação e assinatura do lançamento

Compare o checksum do `.dmg` baixado com o valor SHA-256 publicado em [GitHub Releases](https://github.com/AlexTkDev/MacOSCleaner/releases):

```bash
shasum -a 256 MacOSCleaner.dmg
codesign -dv --verbose=4 /Applications/MacOSCleaner.app
```

## ⚠️ Limitações conhecidas

- **Não é um antivírus:** As verificações de inicialização inspecionam assinaturas, binários e caminhos de inicialização — não bancos de dados de malware.
- **Acesso TCC:** Ler o `TCC.db` do usuário requer Acesso Total ao Disco; o `TCC.db` do sistema é protegido pelo SIP. `tccutil reset` redefine decisões anteriores em vez de bloquear avisos futuros.
- **Acesso Total ao Disco após atualizações:** Como compilações ad-hoc alteram o `CDHash` a cada atualização, o macOS pode continuar ignorando a entrada antiga. Selecione `MacOSCleaner` em **Ajustes do Sistema → Privacidade e Segurança → Acesso Total ao Disco**, clique em `−` e adicione novamente. No macOS 27.3+, a matriz Partial FDA verifica concessões individuais separadamente.
- **Spotlight desativado:** A listagem de apps continua funcionando quando `mdutil -a -i off` está ativo; consultas `mdfind` são ignoradas e os campos do Spotlight ficam mais reduzidos.
- **Volumes externos:** A limpeza automática nunca mira raízes de `/Volumes`. Backups do Time Machine e pastas do sistema operacional (`.Spotlight-V100`, `.Trashes`) permanecem bloqueados, e erros de volume somente leitura ou ejetado são reportados diretamente.
- **Auditoria de sockets (`EPERM`):** Sem root, `proc_pidfdinfo` lê apenas sockets pertencentes ao usuário atual; daemons root exibem `EPERM`.
- **Extensões de navegador:** A inspeção é somente leitura; clicar abre a página de gerenciamento do navegador (ou copia o URL se Automação for negada).
- **Somente sob demanda:** Nada é executado em segundo plano entre inicializações.

---

<a id="community"></a>
## ⭐️ Suporte e comunidade

Se o MacOSCleaner for útil para você, considere dar uma ⭐️ no GitHub. Isso ajuda mais usuários a descobrirem o projeto e apoia diretamente o desenvolvimento contínuo.

- <a href="https://github.com/AlexTkDev/MacOSCleaner/stargazers"><img src="https://img.shields.io/badge/GitHub-⭐️_Star_Repository-gold?style=flat&logo=github&logoColor=black" alt="Dar estrela ao repositório" align="absmiddle"></a> — [Dê estrela ao repositório](https://github.com/AlexTkDev/MacOSCleaner/stargazers) e acompanhe os lançamentos para receber notificações de atualização.
- <a href="https://github.com/AlexTkDev/MacOSCleaner/discussions"><img src="https://img.shields.io/badge/Discussions-Forum-181717?style=flat&logo=discourse&logoColor=white" alt="Discussões" align="absmiddle"></a> — [Tire dúvidas, proponha recursos e compartilhe feedback.](https://github.com/AlexTkDev/MacOSCleaner/discussions)
- <a href="https://github.com/AlexTkDev/MacOSCleaner/issues"><img src="https://img.shields.io/badge/Issues-Tracker-E5534B?style=flat&logo=instabug&logoColor=white" alt="Rastreador de issues" align="absmiddle"></a> — [Relate bugs ou sugira melhorias nas regras.](https://github.com/AlexTkDev/MacOSCleaner/issues)
- <a href="https://github.com/AlexTkDev/MacOSCleaner/wiki"><img src="https://img.shields.io/badge/Wiki-Documentation-238636?style=flat&logo=gitbook&logoColor=white" alt="Documentação" align="absmiddle"></a> — [Visão geral da arquitetura e guias para desenvolvedores.](https://github.com/AlexTkDev/MacOSCleaner/wiki)
- <a href="https://github.com/AlexTkDev/MacOSCleaner/discussions/66"><img src="https://img.shields.io/badge/Roadmap-3.3.0_in_development-8957E5?style=flat&logo=github&logoColor=white" alt="MacOSCleaner 3.3.0 em desenvolvimento" align="absmiddle"></a> — [MacOSCleaner 3.3.0 em desenvolvimento](https://github.com/AlexTkDev/MacOSCleaner/discussions/66)

<details>
<summary><b>🏅 Em destaque e listado em</b> - mais de 40 diretórios de apps para Mac</summary>
<br>

<p align="center">
  <a href="https://startupbase.io/products/macos-cleaner?utm_source=startupbase&utm_medium=badge&utm_campaign=launch-badge-dark" target="_blank" rel="noopener noreferrer"><img src="https://statics.startupbase.io/site/badges/launched-on-sb-dark.svg" alt="Launched on StartupBase" height="38"></a>&nbsp;
  <a href="https://www.saashub.com/macoscleaner?utm_source=badge&utm_campaign=badge&utm_content=macoscleaner&badge_variant=color&badge_kind=approved"><img src="https://cdn-b.saashub.com/img/badges/approved-dark.png?v=1" alt="SaaSHub" height="38"></a>&nbsp;
  <a href="https://macnative.io/apps/macoscleaner?utm_source=macnative-badge&utm_medium=referral"><img src="https://macnative.io/badge?kind=listed&theme=dark&slug=macoscleaner&small=1&rounded=1" alt="MacNative" height="38"></a>&nbsp;
  <a href="https://devhunt.org/tool/macos-cleaner" target="_blank" title="MacOS Cleaner on DevHunt"><img src="https://devhunt.org/badge/macos-cleaner.svg" alt="MacOS Cleaner - Featured on DevHunt" height="38"></a>
</p>
<p align="center">
  <a href="https://macappindex.com/apps/macos-cleaner?ref=badge" target="_blank" title="MacOS Cleaner on Mac App Index"><img src="https://macappindex.com/apps/macos-cleaner/badge.svg?theme=dark&height=40" alt="MacOS Cleaner on Mac App Index" height="38"></a>&nbsp;
  <a href="https://macbrowse.com"><img src="https://macbrowse.com/badge/listed-dark.svg" alt="Listed on Mac Browse" height="38"></a>&nbsp;
  <a href="https://alextkdev.github.io/MacOSCleaner/#footer-partners-heading" title="All MacOS Cleaner partners"><img src="assets/badges/all-partners-dark.svg" alt="Ver todos os parceiros" height="38"></a>
</p>

</details>
<br>

> *Observação: Consulte [`CONTRIBUTING.md`](CONTRIBUTING.md) antes de abrir um pull request. As contribuições estão sujeitas ao [Contrato de Licença de Colaborador (CLA)](CLA.md) do projeto.*

---

## 👨‍💻 Autor

<table>
  <tr>
    <td width="72" align="center" valign="middle">
      <a href="https://github.com/AlexTkDev">
        <img src="https://github.com/AlexTkDev.png" width="64" height="64" alt="AlexTkDev">
      </a>
    </td>
    <td>
      <strong>Aleksandr (AlexTkDev)</strong><br>
      <a href="https://github.com/AlexTkDev"><img src="https://img.shields.io/badge/GitHub-Follow_%40AlexTkDev-181717?style=flat&logo=github" alt="Seguir no GitHub"></a>
      <a href="https://orcid.org/0009-0002-8907-5406"><img src="https://img.shields.io/badge/ORCID-0009--0002--8907--5406-A6CE39?style=flat&logo=orcid&logoColor=white" alt="ORCID"></a>
      <a href="https://ko-fi.com/alextkdev"><img src="https://img.shields.io/badge/Ko--fi-Support-F16061?style=flat&logo=ko-fi&logoColor=white" alt="Ko-fi"></a>
      <a href="DONATE.md"><img src="https://img.shields.io/badge/Donate-Crypto-F7931A?style=flat&logo=bitcoin&logoColor=white" alt="Doar"></a>
    </td>
  </tr>
</table>

> Referência de citação: [`CITATION.cff`](CITATION.cff)

---

## 📄 Licença

Licença dupla:
- **[GNU GPLv3 + Commons Clause v1.0 (Não comercial)](LICENSE)** — gratuito exclusivamente para uso pessoal não comercial, projetos acadêmicos/educacionais, testes e contribuições upstream. Revenda comercial, serviços pagos e relicenciamento comercial são proibidos.
- **Licença comercial / Permissão** — necessária antes de qualquer uso comercial por pessoa jurídica ou física (incluindo uso empresarial interno, implantação corporativa, trabalho para clientes, serviços pagos ou distribuição proprietária). Entre em contato com o autor via [GitHub (@AlexTkDev)](https://github.com/AlexTkDev) ou [LinkedIn](https://www.linkedin.com/in/aleksandrtk/) para consultas de licenciamento.
- **Restrições de IA, TDM e agentes automatizados** — treinamento de IA/ML, mineração de texto e dados (TDM), indexação de base de código em RAG/nuvem e clonagem de código por agentes autônomos são estritamente proibidos (exclusão conforme `Directive (EU) 2019/790 Art. 4(3)` e `EU AI Act Art. 53(1)(c)`; consulte [`LICENSE`](LICENSE), [`.well-known/tdmrep.json`](.well-known/tdmrep.json) e [`ai.txt`](ai.txt)).

> **Aviso de marca registrada**: A licença não concede permissão para usar os nomes do projeto ("MacOSCleaner", "MacOS Cleaner"), logotipos, ícones ou identidade visual em versões modificadas ou redistribuições de terceiros.
