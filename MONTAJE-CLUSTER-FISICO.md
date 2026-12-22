# Montaje del clúster físico — 5 computadores, paso a paso

**Contexto:** se abandona el montaje con VMs sobre un host Fedora. Ahora son 5 computadores
idénticos de sala de cómputo, conectados por un switch propio y aislado, con PelicanHPC v4.1.

**Tiempo:** 2–3 h el primer montaje (lo que más tarda es la BIOS de cada máquina) + 45 min de
medición.

---

## 0. Antes del día de la prueba — dos cosas que no puedes dejar para después

### ⚠️ A. Prueba de arranque en UNA máquina (20 min). **Hazla sí o sí.**

PelicanHPC v4.1 tiene un kernel antiguo. **Si no reconoce la tarjeta de red de esos
computadores, no hay PXE y no hay clúster.** Es el punto de fallo número uno de todo el
montaje, y no puedes descubrirlo el día de la prueba con 5 máquinas ya sobre la mesa.

Arranca **una sola** máquina del laboratorio con la USB y ejecuta:

```bash
ip link                              # ¿aparece eth0, además de lo?
lspci -k | grep -A3 -i ethernet      # ¿hay "Kernel driver in use"?
```

| Resultado | Qué significa |
|---|---|
| Aparece `eth0` con driver | ✅ Sigue adelante con v4.1 |
| No aparece `eth0` | ❌ Necesitas **v6.1** (`pelicanhpc-v6.1-mate.iso`, 1,6 GB). Y entonces hay que cambiar `-bynode` por `--map-by node` en los scripts 02, 03 y 04 |

Chipsets frecuentes en salas de cómputo: **Realtek RTL8111/8168** e **Intel I219** — soportados
desde hace más de una década, casi seguro funcionan. El riesgo está en máquinas de 2023 en
adelante con **Intel I225/I226 de 2.5 Gb**, posteriores a v4.1.

> Una segunda USB con v6.1 cuesta nada y elimina ese riesgo. Vale la pena llevarla.

### ⚠️ B. ¿Tienes acceso a la BIOS de esas máquinas?

En muchos laboratorios universitarios **la BIOS está protegida con contraseña de
administrador** y el arranque desde USB o red está bloqueado. Si es el caso, necesitas al
encargado del laboratorio. Averígualo antes: sin acceso a la BIOS no hay PXE ni arranque
desde USB, y el montaje entero es imposible.

Aprovecha y pide también: permiso para usar las 5 máquinas 3–4 horas seguidas, y permiso
para desconectarlas de la red de pared.

---

## 1. Material

```
☐ 1 USB ≥ 4 GB con PelicanHPC v4.1   (solo el maestro arranca de aquí)
☐ 1 USB pequeña con el proyecto       ← ver nota abajo, mucha gente lo olvida
☐ 1 switch Gigabit suelto, ≥ 5 puertos, SIN conexión a internet
☐ 5 cables Ethernet cat 5e o superior
☐ 1 regleta
☐ Monitor y teclado (al menos para configurar cada BIOS)
```

> **Por qué la segunda USB:** la imagen de PelicanHPC se graba en crudo (`dd`), así que esa
> memoria queda **de solo lectura** y no puedes meterle archivos. Y como la red estará
> aislada, no hay forma de descargar el código. Lleva el proyecto en una segunda memoria
> formateada en FAT32 o exFAT.

### Grabar la USB (desde tu Mac o cualquier otro equipo)

```bash
diskutil list                          # identifica la USB, p. ej. /dev/disk4
diskutil unmountDisk /dev/disk4
sudo dd if=pelicanhpc-v4.1.iso of=/dev/rdisk4 bs=4m status=progress
diskutil eject /dev/disk4
```

En Linux: `sudo dd if=...iso of=/dev/sdX bs=4M status=progress conv=fsync`.
En Windows: Rufus o balenaEtcher, en modo imagen DD.

⚠️ **Verifica dos veces el identificador del disco.** `dd` sobrescribe sin preguntar.

---

## 2. Montaje físico

```
     ┌──────────┐  ┌──────────┐  ┌──────────┐  ┌──────────┐  ┌──────────┐
     │ MAESTRO  │  │  NODO 1  │  │  NODO 2  │  │  NODO 3  │  │  NODO 4  │
     │   USB    │  │   PXE    │  │   PXE    │  │   PXE    │  │   PXE    │
     └────┬─────┘  └────┬─────┘  └────┬─────┘  └────┬─────┘  └────┬─────┘
          └─────────────┴─────────────┴─────────────┴─────────────┘
                               SWITCH (aislado)
                          ✗ sin cable a la pared
                          ✗ sin internet
```

### 🚨 La red DEBE estar aislada

El maestro de PelicanHPC **levanta su propio servidor DHCP**. Si lo conectas a la red de la
universidad, repartirá direcciones a máquinas que no son tuyas y **tumbarás la red del
laboratorio**. El administrador de red se va a enterar.

**Desconecta los cables de pared de las 5 máquinas** y conéctalas solo a tu switch. El switch
no va conectado a nada más.

---

## 3. BIOS — qué hacer en CADA computador

Al ser máquinas idénticas, el menú es el mismo en las cinco. Se entra normalmente con
`F2`, `F10`, `Supr` o `Esc` justo al encender.

### En LAS CINCO máquinas

| Ajuste | Valor | Dónde suele estar | Por qué |
|---|---|---|---|
| **Secure Boot** | `Disabled` | Boot / Security | PelicanHPC no está firmado; con Secure Boot no arranca |
| **CSM / Legacy Boot** | `Enabled` | Boot | v4.1 es anterior al arranque UEFI generalizado |
| **Intel Turbo Boost** | `Disabled` | Advanced → CPU Configuration | Elimina el sesgo por duración de la corrida (ver §7) |
| **Wake on LAN / PXE ROM** | `Enabled` | Advanced → Network Stack | Sin esto el arranque por red ni siquiera aparece |

> Si no encuentras **Turbo Boost** en la BIOS, no pasa nada: el script `00_preparar_nodos.sh`
> intenta desactivarlo desde el sistema. Si tampoco se puede, se mide igual y se declara como
> limitación.

### Solo en el MAESTRO

```
Orden de arranque:  1º USB   2º disco duro
```

### Solo en los 4 ESCLAVOS

```
Orden de arranque:  1º RED (PXE / "Network Boot" / "IPv4 PXE")   2º disco duro
```

> Los discos duros de los esclavos **no se tocan**: PelicanHPC corre enteramente en RAM. No
> borras nada de esos computadores. Al apagarlos, vuelven a arrancar su Windows o su Linux
> normal, siempre que devuelvas el orden de arranque.

### ✍️ Anota lo que cambiaste

Vas a tener que revertirlo al terminar. Una foto de cada pantalla de BIOS antes de tocarla te
ahorra problemas.

---

## 4. Arrancar el maestro

1. USB puesta, enciende la máquina designada como maestro.
2. En el menú de arranque de PelicanHPC, la opción por defecto sirve.
3. Arranca a un escritorio o a una consola. Usuario `user` (PelicanHPC v4 suele entrar solo;
   si pide contraseña, es la que indica su documentación).
4. Teclado en español, si te estorba el layout US:
   ```bash
   sudo loadkeys es          # consola
   setxkbmap -layout es      # entorno gráfico
   ```
   (Es justo lo que hacía el `keboard.sh` que les dio el docente.)

5. Comprueba la red **antes de seguir**:
   ```bash
   ip addr show          # eth0 debe tener una IP
   ip link               # el estado debe ser UP
   ```

---

## 5. Convertir el maestro en servidor del clúster

```bash
pelican_setup
```

Qué esperar:

1. Pregunta **qué interfaz de red** usar → elige la que está conectada al switch (normalmente
   `eth0`). Si tiene varias, esto importa.
2. Configura DHCP, TFTP y NFS, y se queda esperando a que arranquen los nodos.
3. Cuando hayan arrancado, te pide **confirmar cuántos nodos** hay.

> El diálogo exacto varía entre versiones. La idea es siempre la misma: elegir interfaz,
> levantar el servidor de netboot, arrancar los nodos, confirmar el conteo.

---

## 6. Arrancar los 4 esclavos

**De uno en uno, esperando a que cada uno aparezca antes de encender el siguiente.** Así, si
uno falla, sabes cuál.

Qué debes ver en la pantalla del esclavo:

```
  PXE ROM ...
  DHCP ... OK           ← le llegó IP del maestro
  TFTP ... downloading  ← está descargando el sistema
  Booting ...
```

| Síntoma | Causa probable |
|---|---|
| "No boot device found" | PXE no está primero en el orden de arranque |
| Se queda en `DHCP...` sin IP | Cable, puerto del switch, o el maestro no terminó `pelican_setup` |
| Llega IP pero falla el TFTP | El servicio del maestro no arrancó; repite `pelican_setup` |
| Arranca su Windows normal | No cambiaste el orden de arranque en esa máquina |

Cuando los 4 estén arriba, confirma el número en el maestro. Verifica:

```bash
cat /home/user/tmp/bhosts      # deben aparecer las 5 direcciones
```

---

## 7. Copiar el proyecto y preparar el clúster

```bash
# monta la segunda USB en el maestro y copia el proyecto
mkdir -p /home/user/integral-mpi
cp -r /media/*/integral-mpi/* /home/user/integral-mpi/
cd /home/user/integral-mpi
```

⚠️ **Tiene que quedar bajo `/home/user/`**: es el directorio que PelicanHPC comparte por NFS.
Fuera de ahí, los esclavos no verán los binarios y todo fallará de forma confusa.

```bash
bash scripts/00_preparar_nodos.sh
```

Este script sustituye al viejo `00_preparar_host.sh` (que era para VMs con `virsh`). Ahora:

1. **Descubre los nodos vivos** y **genera `scripts/hosts5.txt`** solo, con el maestro primero
   y `slots=1` en todas las líneas. Ya no hay que escribir IPs a mano.
2. Verifica **SSH sin contraseña** hacia cada nodo.
3. Verifica que los 4 esclavos **ven `/home/user` por NFS**.
4. **Desactiva el turbo** en las 5 máquinas, o te dice que lo hagas desde la BIOS.
5. Comprueba que **la versión de MPI es la misma en los 5** y que `-bynode` es el flag correcto.

---

## 8. Línea base por máquina — paso NUEVO

```bash
bash scripts/01a_compilar_pacheco.sh
bash scripts/01b_compilar_ciclica.sh
bash scripts/00b_linea_base.sh
```

Mide **cada máquina por separado** con `-np 1`. No existía en el montaje con VMs, donde los
5 nodos eran idénticos por construcción.

**Dos máquinas del mismo modelo no rinden igual** si una tiene el disipador con polvo, la
pasta térmica seca, la RAM en un solo canal o un ajuste distinto de BIOS. Una máquina 15 %
más lenta contamina **todas** las mediciones, y eso **no se ve en el CSV final**.

El script responde tres cosas:

```
[1] ¿Son equivalentes?   factor de heterogeneidad = t_lenta / t_rápida
                         < 1,05  → perfecto
                         < 1,15  → aceptable, declararlo
                         > 1,15  → ATENCIÓN: revisa esa máquina

[2] ¿Cuál debe ser el maestro?   Ver §9. Si son equivalentes, da igual.

[3] ¿Es correcto n?   Debe dar 20-60 s en la máquina MÁS LENTA.
```

---

## 9. Por qué importa cuál máquina es el maestro

Solo aplica si las máquinas resultan **no** ser equivalentes. Con reparto estático, **el tiempo
total lo marca el nodo más lento**, porque el `MPI_Reduce` espera a todos.

Ejemplo con máquinas de **24, 24, 30, 36 y 48 s**:

| P | Maestro = la más RÁPIDA (24 s) | Maestro = la más LENTA (48 s) |
|---|---|---|
| 1 | T=24,0 → S=1,00 | T=48,0 → S=1,00 |
| 2 | T=12,0 → S=2,00 | T=24,0 → S=2,00 |
| 3 | T=10,0 → S=2,40 | T=16,0 → S=3,00 |
| 4 | T= 9,0 → S=2,67 | T=12,0 → S=4,00 |
| 5 | T= 9,6 → **S=2,50** ⬅ **bajó** | T= 9,6 → **S=5,00** |

**Mismo hardware, resultado opuesto.** Con el maestro rápido, el speedup *baja* al pasar de 4 a
5 nodos y tu gráfica parece un desastre — sin que sea culpa del algoritmo.

La razón: si el maestro es el más lento, él **siempre** es el cuello de botella y siempre
recibe exactamente `n/P`, así que `S(P) = P` exacto. Además, **el orden en que añades esclavos
deja de importar**; con el maestro rápido, el orden cambia los resultados de P=2,3,4 y tendrías
que justificar por qué elegiste ese orden.

> **Si cambias el maestro, hay que ejecutar el benchmark DESDE esa máquina**, porque las marcas
> `M1` y `M4` las toma la shell y deben venir del mismo reloj que el rank 0.

---

## 10. Secuencia completa de medición

```bash
bash scripts/02_verificar.sh 2100000000      # 4 chequeos. BLOQUEANTE (~4 min)
bash scripts/03_calibrar.sh  2100000000      # ajusta n si hace falta (~4 min)
bash scripts/04_benchmark.sh --n 2100000000  # las 100 corridas (~45 min)
```

**Sin cambios respecto al montaje con VMs.** Los `.cpp`, `flags.sh` y los scripts 02, 03 y 04
quedan exactamente igual. Toda la verificación previa sigue siendo válida.

El chequeo 3 de `02_verificar.sh` (carga en los 5 nodos durante una corrida) ahora es **más**
importante que antes: con máquinas físicas, un nodo que no recibió trabajo pasa completamente
desapercibido.

---

## 11. Al terminar

```bash
bash scripts/00_preparar_nodos.sh --restaurar    # reactiva el turbo
```

1. **Copia el CSV a la USB** antes de apagar nada. PelicanHPC corre en RAM: **al apagar se
   pierde todo.**
   ```bash
   cp -r resultados/ /media/<tu-usb>/
   sync
   ```
   Esto es lo más importante de esta sección. Perder 45 minutos de mediciones por apagar sin
   copiar es un error muy fácil de cometer.

2. Apaga los esclavos y el maestro.
3. **Revierte la BIOS** de las 5 máquinas: orden de arranque, Secure Boot, CSM, Turbo.
4. Vuelve a conectar los cables de pared.

---

## 12. Cómo cambian las limitaciones del informe

| Limitación anterior (VMs) | Ahora |
|---|---|
| "5 VMs sobre un solo host físico" | ✅ **eliminada** — 5 computadores independientes |
| "Red `e1000` emulada, latencia irreal" | ✅ **eliminada** — red Gigabit real |
| "Caché L3 y controlador de memoria compartidos" | ✅ **eliminada** — memoria y caché independientes |
| "CPU heterogénea P/E dentro del mismo chip" | ✅ eliminada (sustituida por la heterogeneidad *entre* máquinas, que la línea base cuantifica) |
| "Techo de hardware medido = 4,96, no 5,00" | 🔄 hay que volver a medirlo, y debería acercarse mucho más a 5,00 |
| Turbo desactivado → frecuencia base | se mantiene |

**Y un cambio de fondo:** el sesgo de turbo *multinúcleo* **desaparece**. Con VMs, `P=1` usaba
1 núcleo del chip y `P=5` usaba 5 del mismo chip, con presupuestos de potencia distintos. Ahora
cada máquina corre **un proceso en un núcleo**, tanto con `P=1` como con `P=5`: el escalón de
turbo ya no aplica.

Queda el efecto de **duración**: en el maestro, la corrida de `P=1` dura ~5 veces más que la de
`P=5`, y si la CPU hace boost solo al principio, la larga queda penalizada. Más débil que antes,
pero por eso se sigue apagando el turbo.

> **Vale la pena rehacer el micro-benchmark del techo de hardware en este montaje**, con 1 a 5
> máquinas. Y si conservas los resultados del clúster virtual, tienes de regalo una comparación
> *clúster virtual vs. clúster físico* que es material excelente para las conclusiones.

---

## 13. Contingencias

| Problema | Acción |
|---|---|
| v4.1 no reconoce la red | Cambia a v6.1 y sustituye `-bynode` por `--map-by node` en 02, 03 y 04 |
| BIOS con contraseña | Necesitas al encargado del laboratorio. Sin eso el montaje es imposible |
| Un esclavo no arranca por PXE | Revisa su orden de arranque y su cable. Si no hay forma, **mide con 4 nodos** y ajusta el experimento a `P=1..4`: es mejor un experimento honesto con 4 nodos que uno forzado con 5 |
| El switch no tiene puertos suficientes | 4 nodos también sirven. No encadenes switches: añade latencia variable |
| No se puede desactivar el turbo en ninguna máquina | Se mide igual. Declararlo como limitación y esperar más dispersión (CV más alto) |
| Una máquina sale >15 % más lenta en la línea base | Revísala (polvo, pasta térmica, RAM, perfil de BIOS) o ponla de maestro |
| Se corta la luz a mitad del benchmark | Se pierde todo (RAM). Rehacer. Por eso conviene partir en sesiones de 5 rondas y copiar el CSV a la USB entre una y otra |

---

## 14. Resumen de archivos

```
NUEVOS
  scripts/00_preparar_nodos.sh    descubre nodos, genera hostfile, apaga turbo, verifica
  scripts/00b_linea_base.sh       mide cada máquina sola (paso nuevo)
  MONTAJE-CLUSTER-FISICO.md       este documento

OBSOLETO
  scripts/host/00_preparar_host.sh   era para VMs con virsh; ya no aplica

SIN CAMBIOS
  src/trap_pacheco.cpp    src/trap_ciclica.cpp    scripts/flags.sh
  scripts/01a  scripts/01b  scripts/02  scripts/03  scripts/04

GENERADO AUTOMÁTICAMENTE
  scripts/hosts5.txt      lo escribe 00_preparar_nodos.sh; ya no se edita a mano
```
