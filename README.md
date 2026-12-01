# 4chan iOS Client (`ChanClient`)

App iOS en pantalla completa para **4chan.org**, optimizada para **iPhone 15 Pro Max** e **iOS 27** (con `UILaunchScreen` nativo, adaptación automática a Dynamic Island / Home Indicator, colores de tema dinámicos e icono oficial de 4chan).

## Características
- **Pantalla completa real (edge-to-edge)** sin barras de navegador, optimizada para la pantalla de 6.7" del iPhone 15 Pro Max (`430x932` pt / `1290x2796` px).
- **Adaptación automática de tema**: detecta el tema activo de 4chan (`Yotsuba`, `Yotsuba B`, `Tomorrow` modo oscuro, etc.) para igualar el color de fondo detrás de la Dynamic Island y la barra de inicio.
- **Gestos nativos**: deslizar desde los bordes para ir atrás/adelante y deslizar hacia abajo para recargar (`Pull-to-Refresh`).
- **Multimedia**: reproducción inline de video/GIF, Picture-in-Picture y pantalla completa en elementos `<video>`.
- **Icono de 4chan**: icono opaco de `1024x1024` sin transparencias para evitar esquinas negras en iOS.

## Descargar el `.ipa`
1. Ve a la pestaña **Actions** de este repositorio en GitHub.
2. Abre la ejecución más reciente de **Build Unsigned IPA**.
3. Descarga el artefacto **`ChanClient-unsigned-ipa`** e instálalo en tu iPhone mediante AltStore, SideStore, Sideloadly o TrollStore.
