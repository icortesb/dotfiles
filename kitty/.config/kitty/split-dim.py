# Atenua el fondo de los splits sin foco.
#
# Kitty 0.48 no tiene background_opacity por ventana: las unicas opciones son
# background_opacity (global), dim_opacity e inactive_text_alpha, y esta ultima
# solo desvanece el TEXTO -- el fondo del split inactivo queda identico. Por eso
# este watcher parchea el color profile de cada ventana en on_focus_change, que
# es la unica forma de reproducir dentro de kitty el efecto de Hyprland.
#
# El color sale de decoration.inactive_opacity = 0.85 (~/.config/hypr/hyprland.lua):
# sobre el background vigente, que cambia con el wallpaper (wallpaper-theme.py).
#
# Al ganar foco se repintan TODAS las ventanas del tab, no solo la que cambio:
# kitty no emite el evento focused=False de la ventana anterior cuando se crea
# un split nuevo, asi que el barrido completo mantiene el estado consistente.

from typing import Any

from kitty.boss import Boss
from kitty.fast_data_types import get_options, patch_color_profiles
from kitty.window import Window

DIM = 0.85


def _backgrounds() -> tuple[int, int]:
    c = get_options().background
    active = c.red << 16 | c.green << 8 | c.blue
    inactive = round(c.red * DIM) << 16 | round(c.green * DIM) << 8 | round(c.blue * DIM)
    return active, inactive


def _set_bg(window: Window, color: int) -> None:
    c = window.screen.color_profile.default_bg
    if (c.red << 16 | c.green << 8 | c.blue) == color:
        return  # ya esta, evita un refresh inutil
    patch_color_profiles({'background': color}, (), (window.screen.color_profile,), False)
    window.refresh()


def on_focus_change(boss: Boss, window: Window, data: dict[str, Any]) -> None:
    active_bg, inactive_bg = _backgrounds()
    if not data['focused']:
        _set_bg(window, inactive_bg)
        return
    tab = boss.active_tab
    if tab is None:
        _set_bg(window, active_bg)
        return
    for w in tab:
        _set_bg(w, active_bg if w.id == window.id else inactive_bg)
