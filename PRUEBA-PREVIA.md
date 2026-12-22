# Prueba previa — una máquina, 30 minutos

**Haz esto antes de grabar nada, comprar nada o citar a nadie.** Responde las tres preguntas
que pueden hacer imposible todo el montaje, y ninguna de ellas se puede resolver el día de la
prueba.

**Llevas:** una USB con PelicanHPC v4.1 + una USB pequeña vacía (FAT32) con `prueba_previa.sh`.

---

## PARTE 1 — ¿Te deja entrar a la BIOS? (5 min, **sin la USB todavía**)

Enciende una máquina del laboratorio y pulsa repetidamente, apenas aparezca el logo:

```
F2   ·   F10   ·   Supr / Del   ·   Esc   ·   F1
```

☐ **Entré sin contraseña** → sigue a la parte 2.

☐ **Pide contraseña de administrador** → 🚫 **BLOQUEO.** Para aquí. Necesitas al encargado del
laboratorio. No sigas gastando tiempo: sin BIOS no hay arranque desde USB ni PXE, y el montaje
es imposible. Pídele al encargado estos cuatro ajustes en las 5 máquinas:

> `Secure Boot = Disabled` · `CSM/Legacy Boot = Enabled` · `PXE / Network Stack = Enabled` ·
> `Intel Turbo Boost = Disabled`
> Más: orden de arranque **USB primero** en una máquina y **RED primero** en las otras cuatro.

### Si entraste, anota mientras estás ahí

```
☐ ¿Existe "Secure Boot"?            SÍ / NO    ¿se puede desactivar?  SÍ / NO
☐ ¿Existe "CSM" o "Legacy Boot"?    SÍ / NO
☐ ¿Existe "Network Boot" / "PXE"?   SÍ / NO    ← si NO existe, no hay clúster
☐ ¿Existe "Intel Turbo Boost"?      SÍ / NO
☐ ¿Se puede cambiar el orden de arranque?  SÍ / NO
☐ Marca y modelo de la máquina:  ______________________
```

⚠️ **Toma una foto de cada pantalla antes de tocarla.** Vas a tener que revertirlo todo.

Para esta prueba: pon `Secure Boot = Disabled`, `CSM = Enabled` y **USB primero** en el orden
de arranque. Guarda y reinicia.

---

## PARTE 2 — ¿Arranca PelicanHPC? (10 min)

Con la USB puesta, enciende.

☐ **Arranca y llega a un escritorio o consola** → sigue a la parte 3.

☐ **No arranca, o se queda en negro** → prueba en este orden:
   1. Que `Secure Boot` esté en `Disabled`
   2. Que `CSM / Legacy Boot` esté en `Enabled`
   3. Si sigue sin arrancar → 🔄 **necesitas v6.1**. No insistas con v4.1.

Si el teclado está en inglés y te estorba:

```bash
sudo loadkeys es          # en consola
setxkbmap -layout es      # en entorno gráfico
```

---

## PARTE 3 — ¿Reconoce la tarjeta de red? (10 min) ← **la pregunta crítica**

**Conecta un cable de red a la máquina** (a tu switch, o a cualquier cosa — solo importa que
el enlace esté arriba). Luego, desde la USB pequeña:

```bash
bash /media/<tu-usb>/prueba_previa.sh
```

El script tarda 30 segundos y recoge todo de golpe. Busca en la salida la sección 3:

```
>>> VEREDICTO: interfaz 'eth0' DETECTADA. PelicanHPC v4.1 SIRVE.
```

☐ **Dice DETECTADA** → ✅ Vas con v4.1. Todo el material que ya tienes sirve sin cambios.

☐ **Dice NO SE DETECTO NINGUNA INTERFAZ** → 🔄 Graba una USB con **v6.1**
(`pelicanhpc-v6.1-mate.iso`, 1,6 GB) y repite la parte 3. Avísame: hay que cambiar `-bynode`
por `--map-by node` en los scripts 02, 03 y 04.

### Lo demás que el script recoge de paso

| Sección | Para qué sirve |
|---|---|
| 1–2 | Versión de PelicanHPC y si arrancó en UEFI o Legacy |
| 4 | CPU y RAM — el inventario de máquinas |
| 5 | Si se puede apagar el turbo desde el sistema o hay que hacerlo en la BIOS |
| 6 | Versión de MPI, y **si el flag correcto es `-bynode` o `--map-by node`** |
| 7 | Que `mpic++ -std=c++11` compile y que `mpirun` ejecute de verdad |
| 8 | **Nanosegundos por evaluación de `f`** → con eso fijo el `n` exacto para estas máquinas |

La sección 8 es la que más me sirve a mí. Imprime algo así:

```
100M evaluaciones en 1.155 s  =  11.55 ns por evaluacion
=> con n=2.1e9:  pacheco ~24 s   ciclica ~49 s
```

Si esos dos números caen entre 20 y 60 s, `n = 2 100 000 000` queda confirmado. Si no, te digo
el valor correcto antes de que montes nada.

---

## Al terminar

```bash
cp prueba_previa_*.txt /media/<tu-usb>/
sync
```

**Devuelve la BIOS como estaba** (orden de arranque, Secure Boot, CSM) y mándame el `.txt`.

---

## Resumen de decisiones

| Resultado de la prueba | Qué hacer |
|---|---|
| BIOS con contraseña | 🚫 Parar. Contactar al encargado del laboratorio |
| No hay opción "Network Boot / PXE" en la BIOS | 🚫 Parar. Sin PXE no hay clúster con PelicanHPC |
| v4.1 no arranca | 🔄 Usar v6.1 |
| v4.1 arranca pero no ve la red | 🔄 Usar v6.1 + cambiar `-bynode` → `--map-by node` |
| Todo bien | ✅ Grabar la USB definitiva y montar el clúster (ver `MONTAJE-CLUSTER-FISICO.md`) |

**Lo que NO cambia en ningún caso:** los dos `.cpp`, `flags.sh` y los scripts `01a`, `01b`,
`02`, `03` y `04`.
