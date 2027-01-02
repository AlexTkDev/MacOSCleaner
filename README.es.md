<div align="center">
  <h1 align="center">
    <img src=".github/logo.png?v=3" alt="MacOS Cleaner Logo" width="130"><br>
    <b>MacOS Cleaner</b>
  </h1>
  <p>
    Limpiador y desinstalador de aplicaciones gratuito, nativo y centrado en la privacidad para macOS.<br>
    Creado con Swift 6 y SwiftUI. Revisa todo antes de limpiar. Los archivos eliminados van a la Papelera de forma predeterminada.
  </p>

  <p>
    <strong>Requisitos: macOS 26.0 o posterior. Solo Apple Silicon (los Mac con Intel no son compatibles).</strong>
  </p>

  <p>
    <a href="README.md"><img src="https://img.shields.io/badge/English-333333?style=flat" alt="English"></a>
    <a href="README.zh-CN.md"><img src="https://img.shields.io/badge/%E7%AE%80%E4%BD%93%E4%B8%AD%E6%96%87-333333?style=flat" alt="简体中文"></a>
    <a href="README.zh-TW.md"><img src="https://img.shields.io/badge/%E7%B9%81%E9%AB%94%E4%B8%AD%E6%96%87-333333?style=flat" alt="繁體中文"></a>
    <a href="README.ja.md"><img src="https://img.shields.io/badge/%E6%97%A5%E6%9C%AC%E8%AA%9E-333333?style=flat" alt="日本語"></a>
    <a href="README.ko.md"><img src="https://img.shields.io/badge/%ED%95%9C%EA%B5%AD%EC%96%B4-333333?style=flat" alt="한국어"></a>
    <a href="README.es.md"><img src="https://img.shields.io/badge/Espa%C3%B1ol-007AFF?style=flat" alt="Español"></a>
    <a href="README.pt-BR.md"><img src="https://img.shields.io/badge/Portugu%C3%AAs%20%28BR%29-333333?style=flat" alt="Português (BR)"></a>
  </p>

  <p>
    <a href="https://github.com/AlexTkDev/MacOSCleaner/releases/latest/download/MacOSCleaner.dmg"><img src="https://img.shields.io/badge/Direct_Download-.dmg-007AFF?style=for-the-badge&logo=apple&logoColor=white" alt="Descargar DMG"></a>
    &nbsp;
    <a href="https://alextkdev.github.io/MacOSCleaner/"><img src="https://img.shields.io/badge/Official_Website-Visit_Site-238636?style=for-the-badge&logo=safari&logoColor=white" alt="Sitio oficial"></a> &nbsp; <a href="https://github.com/AlexTkDev/MacOSCleaner"><img src="https://img.shields.io/github/stars/AlexTkDev/MacOSCleaner?style=for-the-badge&logo=github&label=Star%20on%20GitHub&color=f5c518" alt="Dar estrella a MacOSCleaner en GitHub"></a>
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
    <a href="LICENSE"><img src="https://img.shields.io/badge/License-GPLv3%2BCommons-blue?style=flat" alt="Licencia"></a>
    <a href="SECURITY.md"><img src="https://img.shields.io/badge/Security-Policy-blue?style=flat" alt="Política de seguridad"></a>
  </p>

  <p>
    <a href="https://trendshift.io/repositories/105013" target="_blank" rel="noopener">
      <img src="https://trendshift.io/api/badge/trendshift/repositories/105013/daily?language=Swift" alt="#10 Swift Repository Of The Day on Trendshift" width="250" height="55">
    </a>
    <a href="https://theusefulmedia.com/apps/usefuls/2026/macoscleaner/?utm_source=badge"><img src="https://theusefulmedia.com/apps/api/usefuls/badge/macoscleaner--mac.svg?t=dark" alt="The Usefuls 2026: Mac App of the Year" height="55">
</a>
  </p>

  <p>
    <a href="#features">✨ Funciones</a> &nbsp;•&nbsp;
    <a href="#demo">🎬 Demo</a> &nbsp;•&nbsp;
    <a href="#build-from-source">🛠️ Compilar desde el código fuente</a> &nbsp;•&nbsp;
    <a href="https://github.com/AlexTkDev/MacOSCleaner/discussions/66">🗺️ Hoja de ruta</a> &nbsp;•&nbsp;
    <a href="https://github.com/AlexTkDev/MacOSCleaner/wiki">📖 Documentación</a>
  </p>
</div>

---

<a id="safety"></a>
## 🛡️ Seguridad y arquitectura

| Principio | Implementación técnica |
| :--- | :--- |
| **Sin telemetría** | Sin demonios en segundo plano, analíticas ni registros remotos. Solo las comprobaciones opcionales de actualización de GitHub Releases usan la red (configurable en Ajustes). |
| **Eliminación segura** | Limpieza, Desinstalador, Analizador de espacio de disco, Buscador de duplicados y Servicios de inicio mueven los archivos a la Papelera (`trashItem(at:)`) de forma predeterminada. Omitir la Papelera es un interruptor en Ajustes y está desactivado por defecto. Los gestores de paquetes, Docker, entornos de simuladores, vaciado de DNS y reducción de instantáneas de Time Machine ejecutan el comando propio de la herramienta y no pasan por la Papelera. |
| **Rutas protegidas** | **Sistema y SIP:** Rechaza rutas SIP, `/System`, `/bin`, `/sbin`, `/private`, cachés de fuentes/iconos (`com.apple.fontd`, `com.apple.iconservices`, `/Library/Fonts`, `~/Library/Fonts`) y directorios Darwin por usuario (`/var/folders/…/C`, `…/X`). `/Library` y `/usr` se rechazan salvo ubicaciones conocidas de cachés y herramientas.<br>**Carpetas de usuario:** Protege Documentos, Escritorio, Descargas, Películas, Música e Imágenes. Los archivos internos solo se pueden eliminar cuando los seleccionas tú mismo (por ejemplo, en Archivos grandes o Duplicados).<br>**Secretos e IDEs:** Bloquea `~/.ssh`, `~/.gnupg`, `.env`, `.npmrc`, `.yarnrc`, `.pypirc`, carpetas de IDE (`.vscode`, `.idea`, `.zed`) y favoritos del Finder (`FavoriteItems.sfl3` / `.sfl4`). |
| **Análisis no destructivo** | El análisis nunca cierra aplicaciones ni modifica archivos. La limpieza pide a las apps abiertas que se cierren y nunca las fuerza a cerrarse. |
| **Tus datos siguen siendo tuyos** | Los restos que parecen licencias, partidas guardadas, claves, documentos, bases de datos o discos de máquinas virtuales se muestran con un motivo, pero nunca vienen preseleccionados. Lo mismo ocurre con los archivos compartidos con otra app instalada del mismo desarrollador. |
| **Código disponible** | Swift 6 nativo con actors y concurrencia estructurada. Las reglas principales de limpieza y análisis están en código fuente legible. |
| **IA en el dispositivo** | Los hashes de archivos y las explicaciones de `FoundationModels` se ejecutan localmente en tu Mac sin llamadas a la nube. |
| **Interfaz nativa** | Creada con SwiftUI y materiales Liquid Glass de macOS 26. Sin Electron ni contenedores web. |

---

<a id="demo"></a>
## 🎬 Demo y capturas de pantalla

<p align="center">
  <a href="https://youtu.be/WRcOeyLliuE">
    <img src="https://img.shields.io/badge/▶️_Watch_on_YouTube-Demo_Video-FF0000?style=for-the-badge&logo=youtube&logoColor=white" alt="Ver vídeo de demostración en YouTube">
  </a>
  <a href="https://youtu.be/WRcOeyLliuE">
    <img src="assets/screenshots/Dashboard_v3-2.png" alt="Ver demostración de MacOSCleaner en YouTube" width="90%">
  </a>
</p>

<p align="center">
  <img src="assets/screenshots/Cleanup_Scan_v3-2.png" width="48%" alt="Limpieza inteligente">
  <img src="assets/screenshots/Uninstaller_2_versions_v3-2.png" width="48%" alt="Desinstalador">
</p>
<p align="center">
  <img src="assets/screenshots/Privacy_v3-2.png" width="48%" alt="Privacidad">
  <img src="assets/screenshots/Disk_analyzer_v3-2.png" width="48%" alt="Analizador de espacio de disco">
</p>

<p align="center">
  <a href="assets/screenshots">Ver capturas de pantalla en alta resolución</a>
</p>

---

## 🚀 Descarga e instalación rápidas

1. **Descarga directa:** Obtén [`MacOSCleaner.dmg`](https://github.com/AlexTkDev/MacOSCleaner/releases/latest/download/MacOSCleaner.dmg) (notas de la versión y SHA-256 en [GitHub Releases](https://github.com/AlexTkDev/MacOSCleaner/releases/latest)).
2. **Monta y arrastra:** Abre el `.dmg` y arrastra `MacOSCleaner.app` a `/Applications`.
3. **Si macOS dice que no puede verificar MacOSCleaner:** En macOS 26, Gatekeeper puede bloquear el primer inicio («Apple no pudo verificar que “MacOSCleaner” no contenga software malicioso») porque la app usa firma ad-hoc. Haz esto únicamente con el DMG de la página oficial de [GitHub Releases](https://github.com/AlexTkDev/MacOSCleaner/releases/latest).
   1. Mueve `MacOSCleaner.app` a `/Applications` (paso 2).
   2. Intenta abrirla una vez. Después ve a **Ajustes del Sistema → Privacidad y seguridad**, desplázate hacia abajo, haz clic en **Abrir igualmente** y confirma.
   3. O bien, en Terminal:

      ```bash
      xattr -dr com.apple.quarantine /Applications/MacOSCleaner.app
      ```

      > *Esto elimina el indicador de cuarentena que macOS asigna a esa descarga. No modifica la app ni la seguridad del sistema.*

---

<a id="features"></a>
## ✨ Funciones

### 🧹 Limpieza inteligente
- **41 categorías de limpieza:** Cubre cachés del sistema, registros de usuario, cachés de navegadores, **311** aplicaciones y **117** entornos de desarrollo (Xcode, Docker, `uv`, `mise`, Rust, Go `modcache`, Python, Node, CocoaPods).
- **Cachés de proyectos e IA:** Detecta carpetas antiguas de compilación de proyectos (verificadas mediante marcadores de proyecto), instaladores olvidados (`.dmg`, `.pkg`, `.iso`, `.zip` inspeccionados sin montar), modelos locales de IA (Ollama, Hugging Face, LM Studio, MLX, Whisper), cachés de Claude Code y WhisperKit, y reducción segura de instantáneas de Time Machine (`thinlocalsnapshots`).
- **Seguridad en navegadores:** Apunta a plantillas exactas de caché por ID de paquete: los perfiles y extensiones permanecen intactos. Los elementos solo para revisión están desmarcados por defecto.
- **Modos de análisis:** **Economy** (prioridad de utilidad) o **Power** (núcleos de rendimiento, prioridad alta) en Ajustes → Limpieza, aplicado a todas las secciones. El primer inicio elige el modo según el hardware (≤ 4 núcleos P o ≤ 8 GB de RAM usan Economy por defecto; Apple Silicon con más núcleos usa Power), y Power baja a Economy en modo de bajo consumo o bajo presión térmica.
- **Archivos grandes, copias de seguridad y Homebrew:** Archivos grandes y antiguos lista elementos de más de 50, 100 o 500 MB con la fecha de última apertura. Las copias de seguridad de iOS se agrupan por dispositivo. `brew autoremove` es un elemento independiente. **Seleccionar todo** nunca marca datos de usuario.
- **Exclusiones e historial:** Excluye carpetas y volúmenes de cada análisis en Ajustes → Limpieza. Las limpiezas permanentes informan del cambio en el espacio libre de APFS, el historial se abre con `⌘Y` y los registros de depuración aparecen solo cuando el modo de depuración está activado.

### 🗑️ Desinstalador y restos
- **Descubrimiento amplio:** Encuentra apps en `/Applications`, `~/Applications` y `/Volumes/.../Applications` con permiso de escritura (incluidos enlaces simbólicos `.app`), incluso con la indexación de Spotlight desactivada.
- **Análisis profundo de restos:** Indexa **30** señales de evidencia y **2,640** rutas conocidas de residuos con concurrencia limitada y bajo consumo de memoria.
- **Eliminación en 3 etapas:** Envía una solicitud de cierre, ejecuta `launchd` bootout y luego mueve los archivos a la Papelera. Si una app no se cierra (por ejemplo, por un documento sin guardar), la eliminación se detiene y no se borra nada. Incluye limpieza del Dock, etiquetas TCC en línea, insignias de solo Intel y coincidencia por límites de palabra para evitar falsos positivos.
- **Filtros y restablecer datos:** Ordena por tamaño, último uso o nombre, y filtra apps sin usar (3/6/12 meses) y apps de Intel. **Restablecer datos** elimina los archivos seleccionados de una app manteniéndola instalada.
- **Varias versiones y permisos:** Si hay varias versiones instaladas, eliminar una borra solo su `.app` y conserva los datos compartidos. Las apps propiedad de root solicitan contraseña de administrador, y los errores de permisos enlazan a los ajustes de Gestión de apps y Acceso total al disco.
- **Escáner independiente de restos:** Agrupa los restos por app, encuentra entradas huérfanas de Homebrew Caskroom, admite elevación de administrador, organiza `LaunchAgents`/`LaunchDaemons` bajo `Launch Agents` y omite servicios activos de Homebrew, MacPorts y Nix para no marcar herramientas CLI.
- **Aviso de reinicio:** Muestra un banner de reinicio al eliminar demonios del sistema, paquetes `.kext`/`.systemextension`, auxiliares privilegiados o complementos de hardware.

### 🗂️ Buscador de duplicados y Analizador de espacio de disco
- **Buscador de duplicados:** Vista dividida maestro-detalle con verificación en 3 etapas (tamaño → SHA-256 de cabecera de 4 KB → SHA-256 completo), Vista rápida (`Space`), vistas previas de fotos en alta resolución, rutas truncadas en el centro y `Seleccionar todos los duplicados` / `Deseleccionar todo`. Los archivos se vuelven a calcular con hash antes de eliminarlos, los archivos modificados se omiten y siempre se conserva una copia intacta. Los clones de APFS y los enlaces duros se marcan y el tamaño recuperable los tiene en cuenta.
- **Analizador de espacio de disco:** Navegación bajo demanda por carpetas con rutas de migas de pan, tamaño por bloques asignados de APFS (`totalFileAllocatedSizeKey`), deduplicación de enlaces duros, Vista rápida (`Space`) y filtros de categoría (Vídeos, Audio, Fotos, Apps, Documentos, Archivos).
- Ambas herramientas aceptan carpetas arrastradas, omiten archivos de iCloud descargados sin bajarlos y solo analizan los volúmenes externos que elijas.

### ⚙️ Procesos, Servicios de inicio y Privacidad
- **Procesos y Servicios de inicio:** Monitor de CPU/RAM en vivo (protegiendo `kernel_task` y `launchd`) además de Servicios de inicio agrupando LaunchAgents, LaunchDaemons y Elementos de inicio de sesión (`sfltool dumpbtm`) con verificación de firma de código (filtro `Requieren atención`), desactivación/bootout y eliminación. Desactivar un elemento de inicio no cierra su app si la tienes abierta.
- **Huérfanos de IA y MCP:** Encuentra agentes de IA y servidores MCP en ejecución sin proceso padre o inactivos más allá del límite configurado (2, 4 u 8 horas). Solo lee `argc/argv` mediante `KERN_PROCARGS2` y nunca lee `envp`, por lo que nunca se accede a variables de entorno ni claves API. Los procesos gestionados por `launchd` y tu lista blanca no se tocan.
- **Privacidad:** Auditoría de solo lectura de permisos TCC (`tccutil reset` para concesiones de usuario), instantánea bajo demanda de sockets activos para los procesos del UID actual y auditoría de solo lectura de extensiones del navegador con niveles de riesgo en Safari, Chrome, Edge, Brave, Arc y Firefox.
- **Panel en vivo:** Muestra el espacio Usado, Libre, Purgable y Disponible, coincidiendo Disponible con el Finder. Los anillos progresivos de uso de disco animan el progreso por categoría y el conteo de bytes en vivo durante el análisis, junto con tarjetas rediseñadas de Operaciones recientes (fechas relativas, barras proporcionales de espacio liberado y etiquetas de modo `Papelera` / `Permanente` / `Mixto`).

### 🧠 macOS nativo y Apple Intelligence
- `FoundationModels` en el dispositivo clasifica los elementos como seguros, de precaución o peligrosos con explicaciones en streaming y un resumen de almacenamiento de Apple Intelligence en Ajustes.
- Automatización con Siri y Atajos mediante **6 App Intents**, con autenticación obligatoria para las acciones destructivas.
- Interfaz nativa Swift 6 / SwiftUI Liquid Glass con barra de navegación lateral de `48pt`, atajos de teclado (`⌘1`–`⌘9`, `⌘Y`, `⌘,`, `⌘F`) y **14 idiomas** (incluido árabe RTL).

<details>
<summary>Detalles técnicos</summary>

- **Rendimiento y shell:** `ScanResourcePolicy` (`Economy` / `Power`, las mismas categorías en ambos modos; las categorías y los cálculos de tamaño de directorio agotados se reintentan una vez con tiempo límite `2×` y alternativa `Tamaño desconocido`), ejecutor `BlockingIO` fuera del pool con `CancellationFlag`, `CleanupEventBatcher`, caché `PATH` de vuelo único `UserShellEnvironment` (comillas para `fish` / `nushell`), protecciones de seguridad `DarwinUserDirectories` y reinicio del sistema mediante `loginwindow`.
- **Desinstalador y tamaños:** `ResidualScanIndex` de una sola pasada (instantánea masiva de `URLResourceValues`), verificación de firma `SecStaticCode` en proceso, cálculo iterativo POSIX del tamaño de directorios (`fstatat` con `SF_DATALESS` y protección contra ciclos de inodos), preservación de nombres plist con versión (por ejemplo `python3.8.plist`) y comprobación de servicios activos de `homebrew.mxcl.*` / `homebrew.cask.*` / MacPorts / Nix.
- **APIs de sistema y privacidad:** URI SQLite de solo lectura (`?mode=ro&immutable=1`) para `TCC.db`, instantáneas de sockets con `libproc` (`proc_pidfdinfo`), navegación a pestañas de extensiones en Chromium mediante Apple Events (con alternativa al portapapeles).
- **App Intents:** `GetStorageStatusIntent` (solo lectura), además de `CleanCategoryIntent`, `CleanDeveloperCachesIntent`, `EmptyTrashIntent`, `RunScheduledCleanupIntent` y `CleanOrphanedAIAgentsIntent` protegidos con `.requiresAuthentication`.
- **Contenedores de UI:** `GlassEffectContainer`, `HSplitView`, `LazyVStack`.
- **Localizaciones (14):** inglés, ruso, ucraniano, alemán, francés, español, italiano, japonés, chino simplificado y tradicional, coreano, polaco, portugués brasileño y árabe.

</details>

El desglose completo de funciones está en la [Wiki de MacOSCleaner](https://github.com/AlexTkDev/MacOSCleaner/wiki). Las guías prácticas de limpieza están en [Developer Cleanup Guides](https://alextkdev.github.io/MacOSCleaner/guides/).

---

<a id="build-from-source"></a>
## 🛠️ Compilar desde el código fuente

**Requisitos previos:** macOS 26.0+, Xcode 26+, [XcodeGen](https://github.com/yonaskolb/XcodeGen).

```bash
git clone https://github.com/AlexTkDev/MacOSCleaner.git
cd MacOSCleaner/MacOSCleaner
xcodegen
open MacOSCleaner.xcodeproj
```

Compila y ejecuta con **⌘R**, o ejecuta las pruebas con **⌘U**.

### Verificar sumas de comprobación y firma de la versión

Compara la suma de comprobación del `.dmg` descargado con el valor SHA-256 publicado en [GitHub Releases](https://github.com/AlexTkDev/MacOSCleaner/releases):

```bash
shasum -a 256 MacOSCleaner.dmg
codesign -dv --verbose=4 /Applications/MacOSCleaner.app
```

## ⚠️ Limitaciones conocidas

- **No es un antivirus:** Las comprobaciones de inicio inspeccionan firmas, binarios y rutas de lanzamiento, no bases de datos de malware.
- **Acceso TCC:** La lectura de `TCC.db` del usuario requiere Acceso total al disco; el `TCC.db` del sistema está protegido por SIP. `tccutil reset` restablece decisiones previas en lugar de bloquear futuros avisos.
- **Acceso total al disco tras actualizaciones:** Como las compilaciones ad-hoc cambian el `CDHash` en cada actualización, macOS puede seguir ignorando la entrada anterior. Selecciona `MacOSCleaner` en **Ajustes del Sistema → Privacidad y seguridad → Acceso total al disco**, haz clic en `−` y vuelve a añadirla. En macOS 27.3+, la matriz Partial FDA comprueba los permisos individuales por separado.
- **Spotlight desactivado:** El listado de apps sigue funcionando cuando está configurado `mdutil -a -i off`; se omiten las búsquedas de `mdfind` y los campos de Spotlight son más limitados.
- **Volúmenes externos:** La limpieza automática nunca apunta a las raíces de `/Volumes`. Las copias de seguridad de Time Machine y las carpetas del sistema operativo (`.Spotlight-V100`, `.Trashes`) permanecen bloqueadas, y los errores de volumen de solo lectura o expulsado se informan directamente.
- **Auditoría de sockets (`EPERM`):** Sin root, `proc_pidfdinfo` solo lee los sockets propiedad del usuario actual; los demonios de root muestran `EPERM`.
- **Extensiones de navegador:** La inspección es de solo lectura; al hacer clic se abre la página de gestión del navegador (o se copia su URL si se deniega Automatización).
- **Solo bajo demanda:** No se ejecuta nada en segundo plano entre inicios.

---

<a id="community"></a>
## ⭐️ Soporte y comunidad

Si MacOSCleaner te resulta útil, considera darle una ⭐️ en GitHub. Ayuda a que más usuarios descubran el proyecto y apoya directamente su desarrollo continuo.

- <a href="https://github.com/AlexTkDev/MacOSCleaner/stargazers"><img src="https://img.shields.io/badge/GitHub-⭐️_Star_Repository-gold?style=flat&logo=github&logoColor=black" alt="Dar estrella al repositorio" align="absmiddle"></a> — [Dale estrella al repositorio](https://github.com/AlexTkDev/MacOSCleaner/stargazers) y sigue las versiones para recibir notificaciones de actualización.
- <a href="https://github.com/AlexTkDev/MacOSCleaner/discussions"><img src="https://img.shields.io/badge/Discussions-Forum-181717?style=flat&logo=discourse&logoColor=white" alt="Debates" align="absmiddle"></a> — [Haz preguntas, propón funciones y comparte comentarios.](https://github.com/AlexTkDev/MacOSCleaner/discussions)
- <a href="https://github.com/AlexTkDev/MacOSCleaner/issues"><img src="https://img.shields.io/badge/Issues-Tracker-E5534B?style=flat&logo=instabug&logoColor=white" alt="Seguimiento de incidencias" align="absmiddle"></a> — [Informa errores o sugiere mejoras de reglas.](https://github.com/AlexTkDev/MacOSCleaner/issues)
- <a href="https://github.com/AlexTkDev/MacOSCleaner/wiki"><img src="https://img.shields.io/badge/Wiki-Documentation-238636?style=flat&logo=gitbook&logoColor=white" alt="Documentación" align="absmiddle"></a> — [Resumen de la arquitectura y guías para desarrolladores.](https://github.com/AlexTkDev/MacOSCleaner/wiki)
- <a href="https://github.com/AlexTkDev/MacOSCleaner/discussions/66"><img src="https://img.shields.io/badge/Roadmap-3.3.0_in_development-8957E5?style=flat&logo=github&logoColor=white" alt="MacOSCleaner 3.3.0 en desarrollo" align="absmiddle"></a> — [MacOSCleaner 3.3.0 en desarrollo](https://github.com/AlexTkDev/MacOSCleaner/discussions/66)

<details>
<summary><b>🏅 Destacado y listado en</b> - más de 40 directorios de apps para Mac</summary>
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
  <a href="https://alextkdev.github.io/MacOSCleaner/#footer-partners-heading" title="All MacOS Cleaner partners"><img src="assets/badges/all-partners-dark.svg" alt="Ver todos los socios" height="38"></a>
</p>

</details>
<br>

> *Nota: Consulta [`CONTRIBUTING.md`](CONTRIBUTING.md) antes de abrir una pull request. Las contribuciones están sujetas al [Acuerdo de Licencia de Colaborador (CLA)](CLA.md) del proyecto.*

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
      <a href="https://github.com/AlexTkDev"><img src="https://img.shields.io/badge/GitHub-Follow_%40AlexTkDev-181717?style=flat&logo=github" alt="Seguir en GitHub"></a>
      <a href="https://orcid.org/0009-0002-8907-5406"><img src="https://img.shields.io/badge/ORCID-0009--0002--8907--5406-A6CE39?style=flat&logo=orcid&logoColor=white" alt="ORCID"></a>
      <a href="https://ko-fi.com/alextkdev"><img src="https://img.shields.io/badge/Ko--fi-Support-F16061?style=flat&logo=ko-fi&logoColor=white" alt="Ko-fi"></a>
      <a href="DONATE.md"><img src="https://img.shields.io/badge/Donate-Crypto-F7931A?style=flat&logo=bitcoin&logoColor=white" alt="Donar"></a>
    </td>
  </tr>
</table>

> Referencia de cita: [`CITATION.cff`](CITATION.cff)

---

## 📄 Licencia

Licencia dual:
- **[GNU GPLv3 + Commons Clause v1.0 (No comercial)](LICENSE)** — gratis únicamente para uso personal no comercial, proyectos académicos/educativos, pruebas y contribuciones upstream. Se prohíben la reventa comercial, los servicios de pago y la relicenciación comercial.
- **Licencia comercial / Permiso** — obligatoria antes de cualquier uso comercial por parte de una persona jurídica o física (incluidos uso empresarial interno, despliegue corporativo, trabajo para clientes, servicios de pago o distribución propietaria). Contacta al autor a través de [GitHub (@AlexTkDev)](https://github.com/AlexTkDev) o [LinkedIn](https://www.linkedin.com/in/aleksandrtk/) para consultas de licencia.
- **Restricciones de IA, TDM y agentes automatizados** — el entrenamiento de IA/ML, la minería de textos y datos (TDM), la indexación de código en RAG/nube y la clonación de código por agentes autónomos están estrictamente prohibidos (exclusión conforme a `Directive (EU) 2019/790 Art. 4(3)` y `EU AI Act Art. 53(1)(c)`; consulta [`LICENSE`](LICENSE), [`.well-known/tdmrep.json`](.well-known/tdmrep.json) y [`ai.txt`](ai.txt)).

> **Aviso de marca registrada**: La licencia no concede permiso para usar los nombres del proyecto ("MacOSCleaner", "MacOS Cleaner"), logotipos, iconos ni marca en versiones modificadas o redistribuciones de terceros.
