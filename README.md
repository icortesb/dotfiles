# 🧩 Dotfiles

Configs de Arch Linux + Hyprland, gestionadas con GNU Stow.

> Escrito en español porque el destinatario es mi yo futuro y el asistente
> que me ayude a reinstalar. Si abrís esto sin contexto, empezá por
> "Instalación" y después por "Ajustes de sistema".

## Stack actual

| Rol | Programa |
|---|---|
| Compositor | Hyprland (config en **Lua**, ver trampa #1) |
| Barra / notificaciones / OSD | HyprPanel (fork parcheado, ver trampa #2) |
| Lanzador | walker + elephant |
| Terminal | kitty |
| Editor | Neovim (LazyVim + nord.nvim) |
| Wallpaper | awww (wrapper de swww) + selector en Quickshell |
| Lock / idle | hyprlock + hypridle |
| Shell | zsh |

Paquetes stow: `bin claude hypr hyprpanel kitty nvim walker walls zsh`

**Ya no se usan** waybar, swaync, wofi ni hyprpaper. Si un historial viejo
o una guía te dice que los instales, está desactualizado.

--------------------------------------------------

## Instalación

```bash
git clone https://github.com/icortesb/dotfiles.git ~/.dotfiles
cd ~/.dotfiles
./bootstrap.sh
```

`bootstrap.sh` instala paquetes de repos oficiales y de AUR, respalda las
configs existentes que no sean symlinks en `~/.dotfiles-backup-<fecha>`,
aplica stow, registra el hook de notificaciones de Claude Code, genera la
config de HyprPanel y detecta monitores.

Pide sudo una vez, para `pacman -S`. El resto no necesita root.

### Qué se adapta solo a la máquina

`hyprpanel/.config/hyprpanel/generate.sh` genera `config.json` y `modules.json` a
partir de los `*.base.json` y decide según el hardware:

| Detecta | Cómo | Efecto |
|---|---|---|
| Notebook | existe `/sys/class/power_supply/BAT*` | agrega el módulo `battery` a la barra |
| Máquina de trabajo | existe `~/MDG/mdg-infra` | agrega el módulo `custom/mobidb` |
| Red sin NetworkManager | — | usa `custom/iwd` en lugar de `network` |

**No hace falta tocar nada de esto a mano en la notebook.** Los
`config.json` / `modules.json` generados están gitignorados a propósito:
editar siempre los `*.base.json`.

Para regenerar a mano: `bash ~/.config/hyprpanel/generate.sh && hyprpanel -q; hyprpanel`

Monitores: `bash ~/.config/hypr/scripts/detect-monitors.sh`

--------------------------------------------------

## Al traer cambios (`git pull`)

`git pull` actualiza el repo pero **no deshace nada en el sistema**. Cuando
un commit *elimina* algo, quedan dos cosas colgadas:

- **Symlinks de stow rotos.** Stow no los limpia solo cuando desaparece el
  archivo original. `stow -R <paquete>` (restow) reordena el paquete;
  `stow -D <paquete>` lo desmonta entero.
- **Units de systemd que siguen enabled.** Borrar el `.service` del repo no
  lo para ni lo deshabilita. Peor: una vez que el archivo no existe,
  `systemctl --user disable` ya no lo encuentra y hay que sacar los symlinks
  a mano.

Por eso el orden correcto es **deshabilitar servicios antes de pullear**, no
después.

Chequeo rápido post-pull:

```bash
find ~/.config -xtype l                          # symlinks rotos
systemctl --user list-units --state=not-found    # units fantasma
systemctl --user --failed
```

### Migraciones pendientes

Cada commit que elimine algo deja acá su procedimiento, con fecha. Aplicá
las entradas posteriores al último pull de *esta* máquina; son idempotentes,
repetirlas no rompe nada. **No las borres**: otra máquina puede no haberlas
corrido todavía.

#### 2026-12-30 — wallpapers de cine: bajarlos desde la lista `wallpaper-cinema.txt`

`hyprpanel/.config/hyprpanel/wallpaper-cinema.txt` tiene los 119 nombres de la
carpeta `cinema/` del pool (la pestaña **CINEMA** del picker). Las imágenes no
van en el repo (~193 MB): se bajan de wallhaven con el ID que cierra cada
nombre. Es un **agregado**: no borra ni pisa nada, y saltea las que ya están.
En cada máquina a la que le falten, después del pull:

```bash
bash <<'EOF'
list=~/.dotfiles/hyprpanel/.config/hyprpanel/wallpaper-cinema.txt
pool="${WALLPAPER_DIR:-$HOME/Pictures/wallpapers}"
[ -d "$pool/images" ] && pool="$pool/images"
export dest="$pool/cinema"; mkdir -p "$dest"
get() {
  f=$1; ext=${f##*.}; id=${f%.*}; id=${id##*-}
  [ -s "$dest/$f" ] && exit 0
  curl -fsS --retry 3 -m 120 -o "$dest/$f.part" \
    "https://w.wallhaven.cc/full/${id:0:2}/wallhaven-$id.$ext" &&
    mv "$dest/$f.part" "$dest/$f" || { rm -f "$dest/$f.part"; echo "FALLÓ: $f"; }
}
export -f get
xargs -P4 -I{} bash -c 'get "$1"' _ {} < "$list"
echo "faltan: $(while read -r f; do [ -s "$dest/$f" ] || echo "$f"; done < "$list" | wc -l)"
EOF
```

Chequeo: tiene que terminar en `faltan: 0`. Si falla alguna, volvé a correrlo.
El picker relee la carpeta cada vez que se abre, no hace falta reiniciar nada.
Si el pool todavía no existe en esa máquina, cloná antes el set base (paso 5 de
`hyprpanel/.config/hyprpanel/README.md`): `git clone` no acepta una carpeta con
archivos.

#### 2026-12-24 — notificaciones de HyprPanel: limpiado instantáneo y sin acumular días viejos

Las notificaciones se apilaban de días anteriores y el botón **Clear** del panel
las borraba de a una (lento). Tres cambios, es un **agregado** (no borra nada):

- `hyprpanel/config.base.json`: `notifications.clearDelay: 0` → el botón **Clear**
  limpia todo de golpe en vez de una por una.
- `hypr/hyprland.lua`: keybind **SUPER+SHIFT+N** → `hyprpanel clearNotifications`
  (limpia al instante desde el teclado).
- `hypr/hyprland.lua`: un `hyprpanel clearNotifications` en el arranque de sesión
  (`hyprland.start`) para no arrastrar notificaciones de días anteriores.

Aunque no borra nada, el `config.json` es generado y los binds no se recargan
solos, así que en cada máquina después del pull:

```bash
cd ~/.dotfiles && git pull
~/.config/hyprpanel/generate.sh   # regenera config.json con clearDelay; y reiniciar HyprPanel
hyprctl reload                    # registra el keybind SUPER+SHIFT+N
```

El auto-limpiado del login corre solo en la próxima sesión. Chequeo del keybind:
`hyprctl binds -j | jq '[.[]|select(.key=="N")]|length'` tiene que dar **2**
(SUPER+N abre el menú, SUPER+SHIFT+N limpia). Para revertir: sacá las dos líneas
de `clearNotifications` del `hyprland.lua` y `notifications.clearDelay` del
`config.base.json`, regenerá y recargá.

#### 2026-12-28 — el fork de HyprPanel compila con `dart-sass` 2 (se retira el pin)

Dart Sass 2 eliminó las funciones globales `transparentize()` y `darken()`, que
el SCSS de HyprPanel usa ~118 veces: las deja literales en el CSS, GTK no las
parsea y todo el tema cae al default (pastillas blancas). Desde el 2026-12-18
se evitaba con `IgnorePkg = dart-sass`; ahora el PKGBUILD aplica
`dart-sass-2.patch`, que las redefine con `sass:color`, y el pin ya no hace
falta. En cada máquina, y en este orden (primero el paquete, después el pin):

```bash
# 1. reconstruir e instalar el paquete parcheado (pkgrel 2)
cd ~/.dotfiles/pkgbuilds/ags-hyprpanel-grouped
makepkg -Ccf && sudo pacman -U ags-hyprpanel-grouped-r633.55fcb55-2-x86_64.pkg.tar.zst

# 2. sacar dart-sass de IgnorePkg, si está
sudo sed -i -E '/^IgnorePkg[[:space:]]*=/ s/[[:space:]]+dart-sass\b//' /etc/pacman.conf

# 3. regenerar el CSS y reiniciar
hyprpanel -q; hyprpanel
```

Chequeo: `grep -cE 'transparentize\(|darken\(' /tmp/hyprpanel/main.css` tiene
que dar **0**.

#### 2026-10-16 — se retira el botón NAT64 (módulo `custom/nat64`)

Telecentro nos sacó del CGNAT y IPv4 volvió a andar, así que se borraron el
módulo, `scripts/nat64.sh` y la regla de polkit. **Antes del pull**, si el botón
está en `NAT64`, apagalo con un click para que vuelva el DNS original. Después:

```bash
cd ~/.dotfiles && git pull
~/.config/hyprpanel/generate.sh   # y reiniciar HyprPanel
rm -f ~/.local/state/nat64-orig
sudo rm -f /etc/polkit-1/rules.d/50-resolved-dns-wheel.rules
resolvectl dns                    # tiene que mostrar el DNS del ISP, no nat64.net
```

Si ya hiciste el pull con NAT64 prendido: `sudo resolvectl revert wlan0`
(iwd) o `nmcli con mod <conexión> ipv4.dns "" ipv6.dns "" ipv4.ignore-auto-dns no ipv6.ignore-auto-dns no && nmcli con up <conexión>` (NetworkManager).

#### 2026-10-12 — botón NAT64 en HyprPanel (módulo `custom/nat64`) — retirado el 2026-10-16

Cuando el CGNAT de Telecentro corta IPv4 (GitHub da `No route to host`),
el botón de la barra (`󰖟 off` / `󰖟 NAT64`) cambia el DNS de la conexión
activa a DNS64 de nat64.net, así los hosts solo-IPv4 salen por IPv6. Un click
alterna; al apagarlo restaura el DNS original (guardado en
`~/.local/state/nat64-orig`). No se versionan los `config.json`/`modules.json`, se regeneran:

```bash
cd ~/.dotfiles && git pull
~/.config/hyprpanel/generate.sh   # y reiniciar HyprPanel
```

#### 2026-10-13 — botón NAT64 también en máquinas iwd (sin NetworkManager) — retirado el 2026-10-16

Sin NetworkManager, `nat64.sh` cambia el DNS de la interfaz por defecto con
`resolvectl` (iwd + systemd-resolved). Solo sirve en una red con IPv6 global;
si no hay, el tooltip lo avisa con ⚠. iwd puede volver a poner su DNS al
reconectar: el botón vuelve a `off` y alcanza con otro click. Si el click tira
"¿falta la regla de polkit?", instalá la regla que deja a `wheel` cambiar el DNS:

```bash
sudo install -m644 ~/.dotfiles/system/polkit/50-resolved-dns-wheel.rules /etc/polkit-1/rules.d/
```

#### 2026-10-12 — notificaciones de Claude Code: una sola a la vez (paquete `claude`)

Cada aviso de Claude Code ("needs your permission", "waiting for your
input") se apilaba en HyprPanel. Ahora un hook `Notification` los manda con
`notify-send -r` y cada uno **reemplaza** al anterior (el id se guarda en
`$XDG_RUNTIME_DIR/claude-notify-id`, compartido entre todas las sesiones).
Es un paquete stow nuevo, `claude`, con `~/.claude/hooks/notify-replace.sh`.
`~/.claude/settings.json` y `~/.claude.json` **no** se versionan (tienen
permisos y estado propios de cada máquina); `claude/setup-settings.sh` les
agrega solo el hook y `preferredNotifChannel=notifications_disabled`
(si no, llegan los avisos nativos *además* del hook). Idempotente.

Requiere `notify-send` (libnotify) y `jq`. Si ya existe un `~/.claude/hooks`
real (no symlink), stow protesta: movelo o borralo antes.

```bash
cd ~/.dotfiles && git pull
stow claude
bash claude/setup-settings.sh
```

Reiniciá las sesiones de Claude abiertas: los hooks se leen al iniciar.
Para confirmar:

```bash
readlink -f ~/.claude/hooks/notify-replace.sh      # apunta a ~/.dotfiles/claude/...
jq -c .hooks ~/.claude/settings.json
echo '{"message":"prueba"}' | ~/.claude/hooks/notify-replace.sh   # aparece un aviso; repetirlo lo reemplaza
```

#### 2026-10-12 — módulo `custom/temp` en la barra de HyprPanel

Suma la temperatura de CPU (k10temp Tctl) y GPU (amdgpu edge/junction) entre
`cpu` y `ram`; el click abre `watch sensors` en kitty. Vive en
`config.base.json` / `modules.base.json` + `scripts/temp-label.sh`. Necesita
`lm_sensors` (ya en `bootstrap.sh`). Los `config.json` / `modules.json` están
gitignorados, así que **hay que regenerarlos** o el módulo no aparece:

```bash
cd ~/.dotfiles && git pull
sudo pacman -S --needed lm_sensors
bash ~/.config/hyprpanel/generate.sh && hyprpanel -q; hyprpanel
```

En una máquina sin `k10temp` (CPU Intel) el módulo muestra `󰔏  -` con el
tooltip "k10temp not found": hay que adaptar el chip en `temp-label.sh`.

#### 2026-09-25 — hyprlock.conf tenía 5 keys que ya no existen en 0.9.x (commit `63cca21`)

`hyprlock` 0.9.6 sacó `general:disable_loading_bar` (se eliminó la barra de
carga entera, PR #714), `general:grace` (ahora es el flag `--grace`, PR
#802), `general:no_fade_in` (reemplazado por el sistema de animaciones, PR
#631) e `input-field:fail_transitions` (idem, ahora es
`animation=inputFieldColors,...`); `fail_timeout` se movió de `input-field`
a `general` (PR #718). Las 5 keys viejas no rompían nada, pero tiraban un
"config option does not exist" en el log en cada lock. También se corrigió
un bug preexistente en el script inline del label de música (`else echo ""
fi` sin `;` antes de `fi`, que tiraba "unexpected end of file" cada vez que
corría) y se agregó `--grace 2` al `lock_cmd` de `hypridle.conf` para que
el lock por idle tenga la misma gracia que el manual (`SUPER + L` ya lo
pasaba).

`git pull` alcanza, no hay que restow ni reiniciar nada — son symlinks a
archivos de config, no units de systemd. Para confirmar que se aplicó:

```bash
hyprlock --grace 2 > /tmp/hyprlock-test.log 2>&1 &
sleep 1
grep "Config error" /tmp/hyprlock-test.log   # no debería imprimir nada
```

Desbloqueá normal después. Si el grep todavía muestra errores, revisá que
`~/.config/hypr/hyprlock.conf` y `hypridle.conf` sean symlinks a este repo
(`readlink -f ~/.config/hypr` tiene que apuntar a `~/.dotfiles/hypr/...`).

#### 2026-09-09 — se eliminó `battery-notify` (commit `9351ae4`)

HyprPanel ya trae su propio aviso de batería baja, así que se borraron el
script `hypr/.config/hypr/scripts/battery-notify.sh`, su unit de usuario
`battery-notify.service` y el helper `bat()` del `.zshrc`.

Si esta máquina **todavía no pulleó**:

```bash
systemctl --user disable --now battery-notify.service   # primero esto
cd ~/.dotfiles && git pull
systemctl --user daemon-reload
rm -f ~/.config/hypr/scripts/battery-notify.sh
```

Si **ya pulleaste**, el unit desapareció y `disable` falla con "Unit file
does not exist": sacá los symlinks a mano.

```bash
rm -f ~/.config/systemd/user/battery-notify.service \
      ~/.config/systemd/user/default.target.wants/battery-notify.service \
      ~/.config/hypr/scripts/battery-notify.sh
systemctl --user daemon-reload
```

En las dos variantes, la función `bat()` sigue viva en las shells ya
abiertas hasta que abras una nueva; `unset -f bat` la saca en el acto.

Además, el paquete stow `systemd` quedó **sin archivos** (era su único
contenido) y salió de `STOW_PACKAGES` en `bootstrap.sh` y de la lista de
paquetes de este README: git no versiona directorios vacíos, así que en un
clone nuevo `systemd/` no existe y `stow systemd` cortaba el bootstrap con
`set -euo pipefail`. Si volvés a agregar units de usuario, recreá el
directorio y sumá el paquete a las **dos** listas.

--------------------------------------------------

## Ajustes de sistema (fuera de dotfiles) — TODO ESTO NECESITA SUDO

Stow solo maneja `~`. Lo de abajo vive en `/etc` y `/boot`, no se
versiona acá, y **hay que rehacerlo en cada máquina nueva**. Verificado en
el desktop el 2026-09-06; en la notebook conviene confirmar cada uno antes
de aplicarlo, sobre todo el bootloader.

### 1. Builds de AUR en paralelo y sin paquetes -debug

El de mayor retorno: sin `MAKEFLAGS`, makepkg compila en **un solo core**.
Y `debug` en `OPTIONS` genera un paquete `-debug` por cada build de AUR,
que después queda huérfano (en el desktop había 30).

```bash
sudo sed -i 's/^#MAKEFLAGS=.*/MAKEFLAGS="-j$(nproc)"/' /etc/makepkg.conf
sudo sed -i 's/ debug lto)/ !debug lto)/' /etc/makepkg.conf
```

### 2. Arranque

```bash
# systemd-boot: el timeout por defecto de 30s es tiempo muerto puro.
# Si hay dual-boot conviene 5, no 1, para poder elegir Windows.
sudo sed -i 's/^timeout 30/timeout 5/' /boot/loader/loader.conf

# Bloquea el arranque ~12s esperando red que nadie necesita todavía
sudo systemctl disable NetworkManager-wait-online.service
```

⚠️ Confirmá primero que la notebook use systemd-boot: `bootctl status`.
Si usa GRUB, el equivalente es `GRUB_TIMEOUT` en `/etc/default/grub` y
después `grub-mkconfig -o /boot/grub/grub.cfg`.

### 3. Mantenimiento automático

```bash
sudo systemctl enable --now paccache.timer   # poda la cache a 3 versiones
sudo systemctl enable --now fstrim.timer     # TRIM semanal en SSD

sudo mkdir -p /etc/systemd/journald.conf.d
echo -e '[Journal]\nSystemMaxUse=500M' | sudo tee /etc/systemd/journald.conf.d/size.conf

sudo pacman -S reflector
sudo systemctl enable --now reflector.timer
```

⚠️ Configurá el país en `/etc/xdg/reflector/reflector.conf`
(`--country Brazil,Chile,Argentina`) o te manda a mirrors de Europa.

Habilitar los timers **no limpia lo que ya está acumulado**. Una vez:

```bash
sudo paccache -rk3
sudo paccache -ruk0
sudo journalctl --vacuum-size=500M
```

### 4. Higiene puntual

```bash
sudo pacman -Rns $(pacman -Qdtq)            # huérfanos
sudo DIFFPROG="nvim -d" pacdiff             # archivos .pacnew pendientes
```

En `pacdiff` hay que tipear la letra **y después Enter**: Enter solo
cuenta como respuesta vacía y responde "Invalid answer" en loop.

### 5. Seguridad — revisar, no copiar a ciegas

En el desktop, Samba estaba escuchando en `0.0.0.0:445` con un share
`guest ok = yes`, sin ningún firewall instalado. Revisá qué expone la
notebook antes de conectarla a una red ajena:

```bash
ss -tulpn | grep -v '127.0.0.1\|::1'
systemctl is-enabled firewalld ufw nftables
```

En una notebook que se conecta a redes que no controlás, un firewall no
es opcional. `firewalld` es el que mejor se lleva con NetworkManager.

--------------------------------------------------

## Trampas conocidas

**1. `hyprland.lua` es la config viva.** `hyprland.conf` fue eliminado en
2026-09-06. El autostart (walker, elephant, generate.sh) va en el bloque
de autostart del `.lua`, no en un `exec-once` de hyprlang.

**2. HyprPanel es un fork parcheado.** El paquete es
`ags-hyprpanel-grouped`, construido desde `~/Dev/HyprPanel` (rama
`feat/group-notifications-by-app`), no desde el PKGBUILD pelado de AUR.
**Instalar `ags-hyprpanel-git` desde AUR revierte el parche de agrupado de
notificaciones.** El PKGBUILD vive en `pkgbuilds/ags-hyprpanel-grouped/`:

```bash
cd ~/.dotfiles/pkgbuilds/ags-hyprpanel-grouped
makepkg -Ccf && sudo pacman -U ags-hyprpanel-grouped-*.pkg.tar.zst
#      ^^ -C limpia src/ antes (si no, pkgver se queda en el commit viejo)
#         -c borra src/ y pkg/ después (si no, quedan ~160 MB tirados)
```

**3. Cambiar la paleta implica tocar 4 lugares.** No hay una fuente única
de color todavía; cada app tiene su paleta escrita a mano. Si cambiás una,
cambiá las cuatro o vuelve la incoherencia:

| Archivo | Qué define |
|---|---|
| `kitty/.config/kitty/color.ini` | los 16 colores de la terminal |
| `kitty/.config/kitty/split-dim.py` | `ACTIVE_BG` / `INACTIVE_BG` **hardcodeados en hex** |
| `hyprpanel/.config/hyprpanel/config.base.json` | ~380 valores de la barra |
| `hypr/.config/hypr/hyprland.lua` | bordes de ventana |

`split-dim.py` es el que se olvida: repinta el fondo en cada cambio de
foco, así que si queda con el color viejo revierte todo lo demás.

**4. `matugen-bin` está instalado pero no conectado a nada.** No hay
`~/.config/matugen` ni templates. Es el candidato natural para resolver la
trampa #3 (colores derivados del wallpaper), pero hoy no hace nada.

**5. HyprPanel y `dart-sass`.** El SCSS de HyprPanel es viejo y `sass` sale con
código 0 aunque deje funciones sin evaluar; GTK entonces descarta el tema entero
(pastillas blancas). Con `dart-sass` 2 lo resuelve `dart-sass-2.patch` en el
PKGBUILD (migración del 2026-12-28). **Si la barra aparece blanca después de un
`-Syu`, mirá esto primero**: Sass 3 va a eliminar `@import` y otras funciones
globales que el SCSS todavía usa.

--------------------------------------------------

## Sistema de diseño

Paleta **Nord**, tipografía **JetBrainsMono Nerd Font**. Los tres fondos
coinciden en `#2e3440` (terminal, editor y barra).

| Rol | Hex |
|---|---|
| Fondo (nord0) | `#2e3440` |
| Superficie (nord1) | `#3b4252` |
| Selección (nord2) | `#434c5e` |
| Muted (nord3) | `#4c566a` |
| Texto (nord4) | `#d8dee9` |
| Acento (nord8) | `#88c0d0` |
| Frost (nord7 / nord9 / nord10) | `#8fbcbb` `#81a1c1` `#5e81ac` |
| Aurora (rojo/naranja/amarillo/verde/violeta) | `#bf616a` `#d08770` `#ebcb8b` `#a3be8c` `#b48ead` |

Geometría: `rounding = 8` en Hyprland para que las ventanas coincidan con
los pills de la barra (`theme.bar.buttons.radius` = `0.5em`).
`rounding_power` tiene que ser `2.0`: con `0` el redondeo no se renderiza.

--------------------------------------------------

## Nota para asistentes de IA

- **Después de un `git pull`, leé "Al traer cambios".** Si el pull trajo
  eliminaciones, el repo ya no las tiene pero la máquina sí: units de
  systemd enabled apuntando a la nada y symlinks de stow rotos. Hay una
  lista de migraciones con fecha ahí; aplicá las que esta máquina no corrió
  y **no las borres del README** después de aplicarlas.
- **No corras `sudo` en comandos no interactivos.** No hay askpass: el
  comando falla, y cada fallo cuenta para `pam_faillock`. Tres seguidos
  bloquean el sudo del usuario 10 minutos (`deny=3`, `unlock_time=600`),
  y parece que la contraseña dejó de andar. Pasale los comandos con sudo
  al usuario para que los corra él. Si ya pasó: `faillock --user <user>`
  muestra los intentos, y se limpia con `su -` + `faillock --reset`.
- Reiniciar kitty mata la sesión del asistente si corre dentro de kitty.
  Los cambios de `kitty.conf` y `color.ini` se aplican con
  `pkill -USR1 -x kitty`, pero los **watchers** (`split-dim.py`) solo se
  recargan en ventanas nuevas.
- Hyprland con config Lua **no acepta `hyprctl keyword`** ("can't work with
  non-legacy parsers"). Para aplicar cambios: editar el `.lua` +
  `hyprctl reload`.
- Verificá los colores midiendo píxeles de una captura (`grimblast save
  screen` + PIL), no a ojo.

--------------------------------------------------

## Desinstalar

```bash
cd ~/.dotfiles
stow -D bin claude hypr hyprpanel kitty nvim walker walls zsh
```

Borrar los symlinks es seguro. Borrar archivos dentro de `~/.dotfiles`
borra las configs reales.
