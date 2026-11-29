# Radio SDR

Petite interface graphique pour l'écoute avec la clé RTL-SDR (RTL2832U) sur Linux.

<p align="center">
  <img src="imgs/principale.png" alt="Radio SDR">
</p>

- Démodulation : `rtl_fm` (FM large, FM étroite, AM, BLU USB/LSB)
- Sortie audio : `pacat` vers PipeWire / PulseAudio
- Volume et vumètre gérés dans le programme
- Favoris et réglages enregistrés dans `~/.config/radio-sdr/config.json`
- Écrit en Vala (GTK 4 / libadwaita), interface décrite en Blueprint (`fenetre.blp`)

## Installation

### Fedora

```bash
sudo dnf install vala meson gcc gtk4-devel libadwaita-devel json-glib-devel blueprint-compiler rtl-sdr pulseaudio-utils
```

### Debian / Ubuntu

```bash
sudo apt install valac meson gcc libgtk-4-dev libadwaita-1-dev libjson-glib-dev blueprint-compiler rtl-sdr pulseaudio-utils
```

## Dépendances

| Rôle                    | Fedora               | Debian / Ubuntu      |
|-------------------------|----------------------|----------------------|
| Compilateur Vala        | `vala`               | `valac`              |
| Système de construction | `meson`, `gcc`       | `meson`, `gcc`       |
| GTK 4                   | `gtk4-devel`         | `libgtk-4-dev`       |
| libadwaita (≥ 1.4)      | `libadwaita-devel`   | `libadwaita-1-dev`   |
| json-glib               | `json-glib-devel`    | `libjson-glib-dev`   |
| `blueprint-compiler`    | `blueprint-compiler` | `blueprint-compiler` |
| `rtl_fm`                | `rtl-sdr`            | `rtl-sdr`            |
| `pacat`                 | `pulseaudio-utils`   | `pulseaudio-utils`   |

`blueprint-compiler` sert seulement à la compilation : l'interface et `style.css`
sont intégrés à l'exécutable (GResource).

L'application utilise `Adw.ToolbarView`, `Adw.SpinRow` et `Adw.SwitchRow`, qui demandent **libadwaita 1.4 ou plus**.
Il faut donc au minimum **Ubuntu 24.04** ou **Debian 13 (Trixie)**. Debian 12 et Ubuntu 22.04 ont une version trop ancienne.

`pulseaudio-utils` fournit seulement l'outil `pacat`. Il fonctionne aussi avec PipeWire (via `pipewire-pulse`, installé par défaut sur les bureaux récents).

## Configurer la clé RTL-SDR

1. **Le pilote TV (DVB-T) ne doit pas prendre la clé.** Sinon `rtl_fm` affiche
   `usb_claim_interface error`. Le paquet Debian/Ubuntu le bloque déjà. Si le
   problème apparaît (par exemple sur Fedora) :

   ```bash
   echo 'blacklist dvb_usb_rtl28xxu' | sudo tee /etc/modprobe.d/blacklist-rtl-sdr.conf
   sudo modprobe -r dvb_usb_rtl28xxu
   ```

2. **Droits d'accès USB.** Le paquet `rtl-sdr` installe les règles udev. Sur
   Debian/Ubuntu, il faut peut-être aussi ajouter l'utilisateur au groupe
   `plugdev` :

   ```bash
   sudo usermod -aG plugdev "$USER"   # puis se déconnecter et se reconnecter
   ```

3. Débrancher puis rebrancher la clé. Pour vérifier qu'elle est bien vue :

   ```bash
   rtl_test -t
   ```

## Compilation et lancement

```bash
meson setup build
ninja -C build
./build/radio-sdr
```

