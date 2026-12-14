# PartyEars — Frontend

Frontend de **PartyEars** desarrollado con **Dart y Flutter**, organizado por módulos. El proyecto forma parte de un monorepositorio que también contiene el backend en **Python/Django**.

Esta guía explica cómo preparar el entorno, descargar el repositorio y ejecutar la aplicación en **Windows**, **Linux** o un **dispositivo Android**.

> **Estado actual:** la app usa el servidor real: cuentas, catálogo, cola individual, party sincronizada, chat (P-05A) y sala de voz (P-05B, WebRTC entre los dispositivos, ver contrato 6.1).

## Requisitos

### Obligatorios

- **Git:** [descargar Git](https://git-scm.com/downloads).
- **Flutter SDK (canal stable):** [instalar Flutter](https://docs.flutter.dev/install). **Dart ya viene incluido**; no es necesario instalarlo por separado.
- **Editor:** [Visual Studio Code](https://code.visualstudio.com/) con las extensiones **Flutter** y **Dart**, o Android Studio con sus plugins correspondientes.
- Conexión a Internet durante la primera descarga de dependencias.

El entorno inicial del proyecto se creó con **Flutter 3.47.7**. Para reproducir ese entorno, se recomienda usar esa versión o una compatible con el `pubspec.yaml` y `pubspec.lock` del repositorio. **No actualices Flutter ni las dependencias principales para todo el equipo sin coordinarlo.**

### Según la plataforma que quieras ejecutar

| Destino | Herramientas adicionales |
| --- | --- |
| **Windows (escritorio)** | Windows 10/11 compatible, **Visual Studio** (no solo VS Code) con **Desktop development with C++**. |
| **Linux (escritorio)** | Compilador C++, CMake, Ninja, pkg-config y bibliotecas de GTK (ver sección Linux). |
| **Android** | Android Studio, Android SDK, SDK Platform-Tools, SDK Command-line Tools y NDK si la compilación lo solicita; teléfono con depuración USB o emulador. |

No hace falta instalar herramientas de **todas** las plataformas: solo las correspondientes al destino donde vayas a desarrollar.

## 1. Clonar el repositorio

Abre una terminal (PowerShell en Windows, o una terminal normal en Linux):

```bash
git clone URL_DEL_REPOSITORIO
cd PartyEars
```

Sustituye `URL_DEL_REPOSITORIO` por la dirección real de GitHub proporcionada por el equipo.

La estructura principal es:

```text
PartyEars/
├── .git/
├── .gitignore
├── partyears-backend/        # API Django
└── partyears-frontend/       # Aplicación Flutter
    ├── android/
    ├── linux/
    ├── windows/
    ├── lib/
    ├── test/
    ├── pubspec.yaml
    ├── pubspec.lock
    └── README.md
```

Entra a la carpeta del frontend:

```bash
cd partyears-frontend
```

> **Importante:** el proyecto Flutter **ya está creado** y versionado. **No ejecutes `flutter create` ni `git init`** después de clonarlo; hacerlo es innecesario y podría modificar archivos del equipo.

## 2. Instalar y verificar Flutter

Si todavía no tienes Flutter, instálalo siguiendo la [guía oficial](https://docs.flutter.dev/install). Añade la carpeta `bin` del SDK de Flutter a la variable de entorno **PATH**, y reinicia la terminal.

En la terminal ejecuta:

```bash
flutter --version
dart --version
flutter doctor -v
```

`flutter doctor -v` muestra qué componentes necesitas instalar o corregir. Las advertencias de plataformas que **no** vayas a desarrollar no impiden trabajar en tu plataforma elegida.

### Windows: preparar aplicaciones de escritorio

1. Instala [Visual Studio Community](https://visualstudio.microsoft.com/downloads/) o una edición compatible.
2. Abre **Visual Studio Installer** y añade la carga de trabajo **Desktop development with C++** (incluyendo MSVC, CMake y Windows SDK).
3. Ejecuta `flutter doctor -v` y comprueba la sección **Visual Studio - develop Windows apps**.

**Visual Studio Code no sustituye a Visual Studio** para compilar el ejecutable nativo de Windows.

### Linux (Ubuntu, Xubuntu, Debian o derivados): preparar escritorio

Instala las herramientas de compilación:

```bash
sudo apt update
sudo apt install -y clang cmake ninja-build pkg-config libgtk-3-dev libstdc++-12-dev libmpv-dev \
    libsecret-1-dev libjsoncpp-dev
flutter doctor -v
```

El reproductor (`media_kit`) usa **libmpv**: `libmpv-dev` se necesita para compilar y `libmpv2` (o el paquete `mpv`) para ejecutar la app. En Windows y Android la librería viene incluida en la compilación. `libsecret-1-dev` y `libjsoncpp-dev` los pide el guardado seguro del token (`flutter_secure_storage`).

Compila el destino Linux **desde Linux** y el destino Windows **desde Windows**.

### Android: preparar un teléfono o emulador

1. Instala [Android Studio](https://developer.android.com/studio) y completa su configuración inicial.
2. Abre **SDK Manager**. Instala la plataforma Android compatible con el proyecto y, en **SDK Tools**, verifica **Android SDK Build-Tools**, **Android SDK Platform-Tools**, **Android SDK Command-line Tools** y las herramientas adicionales que solicite la compilación.
3. Si el SDK solicita aceptar licencias, ejecuta:

   ```bash
   flutter doctor --android-licenses
   ```

   Las versiones nuevas de Android CLI pueden indicar que `--licenses` ya no es necesario; comprueba el resultado real de `flutter doctor`.
4. Para usar un teléfono físico: habilita **Opciones de desarrollador** y **Depuración USB**, conéctalo por cable de datos y acepta la autorización de la computadora.
5. Comprueba los dispositivos:

   ```bash
   flutter devices
   ```

   También puedes crear y arrancar un emulador desde **Android Studio > Device Manager**.

> **NDK:** si Android/Gradle muestra el error `Android sdkmanager did not install NDK 28.2.13676358`, abre **SDK Manager > SDK Tools > Show Package Details > NDK (Side by side)** e instala **28.2.13676358**. No cambies la versión requerida por Gradle solo para ocultar el error.

## 3. Instalar las dependencias del frontend

Ubicado en `PartyEars/partyears-frontend`, ejecuta:

```bash
flutter pub get
```

Este comando descarga las dependencias declaradas en `pubspec.yaml` respetando las versiones resueltas en `pubspec.lock`. Es normal que aparezcan avisos sobre versiones más recientes disponibles; no equivalen a errores.

Para comprobar el proyecto:

```bash
flutter analyze
flutter test
```

Antes de subir cambios, ambos comandos deberían finalizar sin errores. Si una prueba falla, revisa su salida en vez de borrarla automáticamente.

## 4. Ejecutar PartyEars

Primero identifica los destinos disponibles:

```bash
flutter devices
```

### Windows

En **Windows**, ejecuta:

```bash
flutter run -d windows
```

### Linux

En **Linux**, ejecuta:

```bash
flutter run -d linux
```

### Android

Con el teléfono conectado y autorizado, o con un emulador activo:

```bash
flutter devices
flutter run -d ID_DEL_DISPOSITIVO
```

Reemplaza `ID_DEL_DISPOSITIVO` por el identificador que muestre `flutter devices`. **No copies el identificador USB de otro integrante.**

### Navegador (opcional)

El proyecto compartido originalmente contiene `android/`, `linux/` y `windows/`. **No des por hecho que también está habilitada la plataforma web.** Solo si el repositorio ya incluye la carpeta `web/` y el equipo decidió soportarla, se puede ejecutar:

```bash
flutter run -d chrome
```

Añadir `web/` es una decisión de proyecto que debe versionarse y coordinarse; no es un paso obligatorio de instalación.

### Pruebas del reproductor

Las pruebas del reproductor corren la app real con libmpv y un servidor local que imita el audio de `music` (rangos HTTP y token en la cabecera):

```bash
flutter test integration_test/reproductor_test.dart -d linux
```

En Windows, cambia `-d linux` por `-d windows`.

La prueba de punta a punta de la party (T-55) usa los servicios reales: levanta `party` (8003), `queue` (8004) y `music` (8002) con al menos 4 canciones en el catálogo, más los servidores gRPC de `party` y `music` (`./partyearsBackend.sh todos` los arranca todos), y pasa dos tokens de usuarios distintos firmados con la clave de desarrollo. Cada corrida necesita usuarios nuevos, porque un usuario solo puede estar en una party a la vez:

```bash
flutter test integration_test/party_e2e_test.dart -d linux \
  --dart-define=TOKEN_ANFITRION=<jwt> --dart-define=TOKEN_MIEMBRO=<jwt>
```

Sin los tokens, la prueba se omite.

La de la sala de voz (T-58) necesita `party` (8003) y `streaming` (8005), con los mismos dos tokens: dos clientes entran, se conectan por WebRTC y el anfitrión silencia y bloquea al otro.

```bash
flutter test integration_test/voz_e2e_test.dart -d linux \
  --dart-define=TOKEN_ANFITRION=<jwt> --dart-define=TOKEN_MIEMBRO=<jwt>
```

### Durante la ejecución

- En la terminal donde corre `flutter run`, presiona **`r`** para **Hot Reload**.
- Presiona **`R`** para **Hot Restart**.
- Presiona **`q`** para salir, o **Ctrl + C** para detener la ejecución.

### Generar los paquetes para repartir (T-61)

Cada paquete se genera en su propia plataforma: Windows en Windows, y Linux y Android en Linux (o Android también en Windows). `PARTYEARS_SIMULADO=false` asegura que la app use el servidor real y no el backend falso en memoria de las pruebas, donde las cuentas y canciones desaparecen al cerrarla. `PARTYEARS_HOST` es el servidor con el que abre la app la primera vez; quien la use puede cambiarlo con el botón **⋮** de la esquina de la pantalla de inicio de sesión.

```bash
SERVIDOR=https://tresdesevpn.ddns.net:8443

# Linux: carpeta portable comprimida
flutter build linux --release --dart-define=PARTYEARS_SIMULADO=false --dart-define=PARTYEARS_HOST=$SERVIDOR
tar -czf PartyEars-linux-x64.tar.gz -C build/linux/x64/release bundle

# Android: APK para instalar directo en el teléfono
flutter build apk --release --dart-define=PARTYEARS_SIMULADO=false --dart-define=PARTYEARS_HOST=$SERVIDOR
cp build/app/outputs/flutter-apk/app-release.apk PartyEars-android.apk
```

```powershell
# Windows (PowerShell)
flutter build windows --release --dart-define=PARTYEARS_SIMULADO=false --dart-define=PARTYEARS_HOST=https://tresdesevpn.ddns.net:8443
# Junto al .exe, las DLL de Visual C++ (sin ellas no abre en una PC que nunca instaló el redistribuible)
Copy-Item C:\Windows\System32\msvcp140.dll, C:\Windows\System32\vcruntime140.dll, C:\Windows\System32\vcruntime140_1.dll build\windows\x64\runner\Release\
# Instalador (requiere Inno Setup 6): genera PartyEars-windows-x64-instalador.exe
& "C:\Program Files (x86)\Inno Setup 6\ISCC.exe" /DVersion=1.0.0 windows\instalador.iss
```

Al fusionar en `main`, GitHub Actions (`.github/workflows/paquetes.yml`) genera los tres paquetes y los publica como un *release* del repositorio; también se puede lanzar a mano desde la pestaña Actions. Para que cada APK se pueda instalar encima del anterior, todos deben firmarse con la misma llave: guarda tu `debug.keystore` como el secreto `ANDROID_DEBUG_KEYSTORE` del repositorio (en Windows: `[Convert]::ToBase64String([IO.File]::ReadAllBytes("$env:USERPROFILE\.android\debug.keystore")) | gh secret set ANDROID_DEBUG_KEYSTORE`). Así los APK de GitHub y los de tu PC son la misma app.

Para usarlos:

- **Linux:** descomprimir y ejecutar `bundle/partyears_frontend`. El equipo necesita `libmpv2`, `libsecret-1-0`, `libjsoncpp` y GTK 3 (`sudo apt install libmpv2 libsecret-1-0 libjsoncpp26 libgtk-3-0`).
- **Windows:** ejecutar `PartyEars-windows-x64-instalador.exe`. Instala solo para el usuario, sin pedir administrador, y crea el acceso en el menú Inicio. Como no está firmado, Windows muestra "Windows protegió tu PC": elegir *Más información* → *Ejecutar de todas formas*. Un instalador nuevo actualiza encima del anterior.
- **Android:** copiar el APK al teléfono y abrirlo; Android pide permitir la instalación de fuentes desconocidas. El APK va firmado con la llave de depuración, así que sirve para instalarlo a mano, no para publicarlo en una tienda.

El paquete de la app es `mx.uv.partyears`. Un teléfono con una compilación anterior (`com.example.partyears_frontend`) la ve como otra app: hay que desinstalar la vieja y volver a iniciar sesión.

## 5. Estructura modular del código

El código de Flutter está dentro de `lib/`:

```text
lib/
├── main.dart
├── app/
│   ├── party_ears_app.dart
│   └── navigation/
│       └── main_shell.dart
├── core/
│   └── theme/
│       └── app_theme.dart
└── features/
    ├── auth/
    │   └── presentation/
    │       ├── login_screen.dart
    │       └── register_screen.dart
    ├── home/
    │   └── presentation/home_screen.dart
    ├── music/
    │   └── presentation/music_screen.dart
    ├── party/
    │   └── presentation/party_screen.dart
    ├── queue/
    │   └── presentation/queue_screen.dart
    ├── voice/
    │   ├── data/voz_service.dart
    │   ├── par_voz.dart
    │   ├── sesion_voz.dart
    │   └── presentation/voice_screen.dart
    └── profile/
        └── presentation/profile_screen.dart
```

- **`main.dart`:** punto de entrada de la aplicación.
- **`app/`:** configuración general y navegación adaptable a la pantalla.
- **`core/`:** elementos compartidos, como el tema visual; se ampliará cuando exista infraestructura común de red.
- **`features/`:** funcionalidades independientes. Por ahora las pantallas están en `presentation/`.
- **`test/`:** pruebas automáticas; deben mantenerse al cambiar pantallas o navegación.

Al añadir funcionalidades reales, cada módulo podrá incorporar sus propias carpetas de modelos, servicios, repositorios y estado, sin concentrar toda la lógica en `main.dart`.

## 6. Trabajar con el backend

El backend Django se encuentra en `../partyears-backend/`; sigue **su propio `README.md`** para instalar Python, dependencias, variables de entorno, PostgreSQL y ejecutar el servidor.

La app se conecta al servidor que se elige con el botón **⋮** de la esquina de la pantalla de inicio de sesión (`localhost`, `tresdesevpn.ddns.net:8443`, `192.168.1.75:8443` o una dirección personalizada): la IP de una PC de desarrollo (HTTP, un puerto por servicio) o la dirección del servidor desplegado: `https://tresdesevpn.ddns.net:8443` desde internet y `https://192.168.1.75:8443` desde su red local o la VPN (ver `../despliegue/README.md`). El valor inicial sale de `--dart-define=PARTYEARS_HOST=...`, y si no se da es `localhost`. Con `--dart-define=PARTYEARS_SIMULADO=true` la app usa un backend falso en memoria, sin servidor; lo que se haga ahí (cuentas incluidas) se pierde al cerrarla. Los endpoints están en `../docs/contrato-api.md`.

Ten en cuenta que:

- `localhost` dentro de Android se refiere al **teléfono**, no al equipo que ejecuta Django.
- Para probar desde un teléfono en la misma red, se utilizará una dirección alcanzable del servidor y Django deberá aceptar las conexiones correspondientes.
- El frontend **no debe conectarse directamente a PostgreSQL** ni incluir contraseñas, tokens permanentes o claves privadas en el código fuente.

## 7. Flujo de trabajo para colaboradores

Antes de empezar una tarea, situado en `partyears-frontend/`, actualiza el código desde la rama acordada por el equipo:

```bash
git pull
flutter pub get
```

> Ejecuta `git pull` desde la carpeta raíz del repositorio o desde el frontend: Git detecta la raíz automáticamente. No lo hagas si tienes cambios locales sin guardar o confirmar; primero consérvalos apropiadamente.

Para trabajar sin modificar directamente la rama principal, crea una rama de funcionalidad desde `partyears-frontend/` (Git reconoce el monorepositorio):

```bash
git switch -c feature/nombre-del-modulo
```

Después de editar:

```bash
flutter analyze
flutter test
git status
```

Prepara y guarda solo los cambios que correspondan a tu tarea:

```bash
git add lib test pubspec.yaml pubspec.lock
git commit -m "Implementar cambios del frontend"
git push -u origin feature/nombre-del-modulo
```

Ajusta `git add` a los archivos realmente modificados, incluidos `android/`, `windows/`, `linux/` o recursos cuando corresponda. Abre un Pull Request para integrar el trabajo según las reglas del equipo.

**No subas** `build/`, `.dart_tool/`, configuraciones locales (`android/local.properties`), claves de firma ni secretos. En cambio, **sí se versionan** `lib/`, `test/`, los proyectos de plataforma, `pubspec.yaml` y `pubspec.lock`.

## 8. Problemas frecuentes

| Problema | Qué revisar |
| --- | --- |
| `flutter` no se reconoce | Flutter SDK instalado y su carpeta `bin` agregada a `PATH`; reabrir la terminal. |
| `No devices found` | `flutter devices`, emulador iniciado o teléfono autorizado por USB. |
| Android: `cmdline-tools component is missing` | Instalar **Android SDK Command-line Tools** desde SDK Manager. |
| Android: fallo de NDK | Instalar en SDK Manager la **versión exacta** indicada por Gradle. |
| Windows: faltan componentes de Visual Studio | Instalar la carga **Desktop development with C++** en Visual Studio Installer. |
| Linux: faltan compiladores o GTK | Instalar los paquetes indicados en la sección Linux. |
| Paquetes no encontrados | Ejecutar `flutter pub get` dentro de `partyears-frontend/`. |
| `flutter analyze` muestra advertencias | Corregir imports no usados y otros problemas antes del commit. |
| La prueba menciona `MyApp` | Es una prueba del proyecto Flutter predeterminado; debe usar la clase actual `PartyEarsApp`. |

Como último recurso ante archivos de compilación inconsistentes (no para solucionar cualquier error de código):

```bash
flutter clean
flutter pub get
```

## 9. Ejecución habitual

Una vez configurado el entorno, los comandos cotidianos son:

```bash
cd PartyEars/partyears-frontend
flutter pub get
flutter run -d windows    # En Windows
# o: flutter run -d linux # En Linux
# o: flutter run -d ID_DEL_DISPOSITIVO # En Android
```

El comando `cd` anterior es ilustrativo: si ya estás en `partyears-frontend/`, no vuelvas a entrar.

## Documentación oficial

- [Instalar Flutter](https://docs.flutter.dev/install)
- [Configurar Flutter para Windows](https://docs.flutter.dev/platform-integration/windows/setup)
- [Configurar Flutter para Linux](https://docs.flutter.dev/platform-integration/linux/setup)
- [Configurar Flutter para Android](https://docs.flutter.dev/platform-integration/android/setup)
- [Administración de dependencias en Flutter](https://docs.flutter.dev/packages-and-plugins/dependency-management)

---

**Nota para colaboradores:** ejecuten los comandos de Flutter dentro de `partyears-frontend/`. Las instrucciones del backend Django están documentadas de forma independiente en `partyears-backend/README.md`.
