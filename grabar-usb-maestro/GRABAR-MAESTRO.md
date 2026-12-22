# Cómo grabar la memoria USB del MAESTRO

Laboratorio MPI sobre PelicanHPC v6.1 · 5 PCs (1 maestro + 4 esclavos)
Documento verificado el 25-sep-2026 probando cada paso en máquina virtual.

---

## Qué vas a crear

Una memoria USB de al menos **8 GB** con dos particiones:

| Partición | Formato | Contenido |
|---|---|---|
| 1 | La imagen ISO volcada tal cual | Sistema PelicanHPC de solo lectura |
| 2 | ext4, **etiqueta `PELHOME`** | `/home` persistente: configuración, código y resultados |

La segunda partición es lo que hace que el maestro **no haya que reconfigurarlo nunca**: al arrancar, PelicanHPC busca una partición con la etiqueta `PELHOME` y la monta como `/home`. Sin ella, todo vive en RAM y se pierde al apagar.

## Lo que necesitas

1. La imagen **`pelicanhpc-v6.1-nodesktop.iso`** y su archivo de checksums `pelicanhpc-v6.1-sha256sum`, ambos desde SourceForge:
   `https://sourceforge.net/projects/pelicanhpc/files/`
2. La carpeta **`home-maestro/`** que acompaña a este documento.
3. Un equipo con Linux para grabar.

---

## Paso 1 — Verificar la imagen

```bash
cd <carpeta donde están la ISO y el sha256sum>
sha256sum -c pelicanhpc-v6.1-sha256sum --ignore-missing
```

Debe decir **`pelicanhpc-v6.1-nodesktop.iso: La suma coincide`**. Si no coincide, la descarga está corrupta: bájala otra vez y no continúes.

## Paso 2 — Identificar la memoria USB

Con la memoria conectada:

```bash
lsblk -o NAME,SIZE,TRAN,RM,MODEL,LABEL
```

Busca el dispositivo con `TRAN=usb` y `RM=1`, por ejemplo `/dev/sdb`. **Anótalo bien.**

> ⚠️ **El paso siguiente borra por completo el dispositivo que indiques.** Si te equivocas de letra, destruyes un disco con datos. Comprueba el tamaño y el modelo antes de seguir. En el resto del documento se usa `/dev/sdX`: sustitúyelo por el tuyo.

Si el sistema la montó automáticamente, desmóntala antes:

```bash
sudo umount /dev/sdX*
```

## Paso 3 — Volcar la imagen

```bash
sudo dd if=pelicanhpc-v6.1-nodesktop.iso of=/dev/sdX bs=4M status=progress oflag=direct conv=fsync
```

Tarda varios minutos. La imagen es híbrida: arranca tanto en **UEFI** como en **BIOS/Legacy**.

## Paso 4 — Crear la partición PELHOME

El volcado deja el resto de la memoria sin usar. Ahí va la partición persistente:

```bash
sudo partprobe /dev/sdX
sudo parted -s /dev/sdX mkpart primary ext4 2GiB 100%
sudo partprobe /dev/sdX
```

Comprueba con `lsblk /dev/sdX` qué número recibió (normalmente `/dev/sdX3`, porque la ISO ya ocupa dos entradas). Formatea y etiqueta:

```bash
sudo mkfs.ext4 -L PELHOME /dev/sdX3
```

La etiqueta **debe ser exactamente `PELHOME`**, en mayúsculas. Verifícalo:

```bash
lsblk -o NAME,FSTYPE,LABEL /dev/sdX
```

## Paso 5 — Copiar el home del maestro

```bash
sudo mkdir -p /mnt/pelhome
sudo mount /dev/sdX3 /mnt/pelhome
sudo cp -r home-maestro/user /mnt/pelhome/
sudo chown -R 1000:1000 /mnt/pelhome/user
sudo chmod +x /mnt/pelhome/user/scripts/*.sh /mnt/pelhome/user/scripts/host/*.sh
sudo umount /mnt/pelhome
```

El `chown` a `1000:1000` es importante: es el UID del usuario `user` dentro de PelicanHPC. Sin eso, el sistema arranca pero el usuario no puede escribir en su propia carpeta.

> **No añadas un archivo `pw`.** Si existe, PelicanHPC se salta la copia de `/etc/skel` y el usuario se queda sin `.ssh` ni configuración de shell. Comprobado. La contraseña se fija sola en el primer arranque.

## Paso 6 — Comprobar antes de ir al aula

```bash
lsblk -o NAME,SIZE,FSTYPE,LABEL /dev/sdX
```

Debe verse algo así:

```
sdX
├─sdX1  1.2G  iso9660  PelicanHPC
├─sdX2   ...  vfat
└─sdX3   ...  ext4     PELHOME
```

---

## Qué pasa al arrancar el maestro

**Primer arranque** (solo la primera vez):
PelicanHPC ve la partición `PELHOME`, la monta como `/home`, detecta que falta el archivo de contraseña, copia la configuración inicial del usuario, fija la contraseña por defecto y se detiene ahí. **No levanta el clúster todavía.** Es normal. Reinicia.

**Arranques siguientes:**
Lee `pelican_config` y levanta el clúster entero sin preguntar nada: asigna la 10.11.12.1 a su interfaz de red, arranca DHCP, TFTP y NFS, y genera el archivo de hosts para MPI. Termina en el login `pel1`.

**Credenciales:** usuario `user`, contraseña `PelicanHPC`.

## Configuración de la BIOS del maestro

- **Arranque por USB** en primer lugar.
- Da igual UEFI o Legacy: la imagen soporta ambos.
- **Secure Boot** puede quedarse activado: la imagen trae el cargador `shim` firmado. Si aun así no arranca, desactívalo.

## Ajuste que quizá tengas que hacer

Si el maestro tiene **dos tarjetas de red**, edita `pelican_config` y pon en `CLUSTER_NETWORK` la que va al switch del clúster. Con una sola tarjeta, `eth0` es correcto.

Para saber el nombre real, arranca el maestro y ejecuta `ip link`.

---

## Contenido de `home-maestro/`

```
user/
  pelican_config        Configuración del clúster (arranque desatendido)
  src/
    trap_pacheco.cpp    Propuesta 1: bloques contiguos
    trap_ciclica.cpp    Propuesta 2: descomposición cíclica
  scripts/
    flags.sh            Banderas de compilación comunes a ambas propuestas
    hosts5.txt          Lista de máquinas para mpirun (maestro primero)
    01a_compilar_pacheco.sh
    01b_compilar_ciclica.sh
    02_verificar.sh     Cuatro comprobaciones antes de medir
    03_calibrar.sh      Ajusta n para corridas de 20-60 s
    04_benchmark.sh     Toma las mediciones (110 corridas)
    host/00_preparar_host.sh   (era para el montaje con VMs; no aplica aquí)
```

Los scripts detectan solos la versión de Open MPI y usan `--map-by node` o `-bynode` según corresponda.

## Una advertencia sobre las mediciones

Los tiempos de referencia que aparecen en los scripts (`pacheco ~24 s`, `ciclica ~49 s`) se midieron en otro equipo y con otro compilador. **Hay que recalibrar `n` con `03_calibrar.sh`** antes de tomar datos buenos.
