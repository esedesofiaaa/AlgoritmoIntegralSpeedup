# Manual: experimento OpenMP en el portátil Fedora

Este manual explica cómo medir el speedup de los dos algoritmos (Bloques y Cíclica) en versión
**OpenMP** en el portátil Fedora. No hace falta saber programar: son comandos para copiar y pegar,
en orden. Tiempo total: **unas 1 h 15 min**, de las cuales ~50 min son de medición sin tocar el
equipo.

> **Regla de oro:** si cualquier paso termina en `[ERROR]`, `[FALLO]` o con un mensaje distinto
> al que dice este manual, **detente y envía el archivo de registro** de ese paso (sección 9).
> No sigas al paso siguiente ni intentes arreglarlo.

---

## 1. Qué se va a medir

Los mismos dos algoritmos del experimento MPI, pero repartiendo el trabajo entre **hilos de un solo
computador** en vez de entre 5 computadores. Se mide con 1, 2, 3, 4 y 5 hilos, 10 veces cada uno.
Los scripts dejan el portátil en un estado controlado (turbo apagado, cada hilo fijo en un núcleo
rápido) para que la medición sea comparable.

---

## 2. Antes de empezar

**Condiciones del portátil durante TODO el experimento:**

- [ ] Enchufado a la corriente (no con batería).
- [ ] Las **máquinas virtuales de Pelican APAGADAS** (virt-manager cerrado).
- [ ] Cerrados: navegador, editor, Claude Desktop, Mission Center y cualquier programa pesado.
- [ ] No usar el portátil mientras mide. No dejarlo suspenderse: en *Configuración → Energía*,
      desactiva la suspensión automática mientras dure la prueba.
- [ ] Sobre una superficie dura (no cama ni cojín), para que ventile.

**Comprueba que el compilador está instalado.** Abre una terminal y ejecuta:

```bash
g++ --version
```

Si dice `command not found`, instálalo (pide la contraseña):

```bash
sudo dnf install -y gcc-c++
```

---

## 3. Copiar el paquete

1. Copia `paquete-openmp-fedora.zip` a tu carpeta personal (por ejemplo, `~/` o `~/Documentos`).
2. Descomprímelo y entra a la carpeta:

```bash
cd ~
unzip paquete-openmp-fedora.zip
cd paquete-openmp-fedora
mkdir -p logs
```

**Todos los comandos siguientes se ejecutan desde esta carpeta** (`~/paquete-openmp-fedora`).
Si cierras la terminal, vuelve a entrar con `cd ~/paquete-openmp-fedora`.

Deberías ver esto con `ls`:

```
MANUAL-OPENMP-FEDORA.md   logs   scripts   src
```

---

## 4. Paso 00 — Preparar el portátil (2 min)

```bash
bash scripts/omp/00_preparar_fedora.sh 2>&1 | tee logs/00_preparar.txt
```

Te pedirá la contraseña **varias veces** en una ventana (es `pkexec`, para cambiar el turbo y el
perfil de energía). Es normal.

**Qué debes ver al final:**

- `[OK] turbo DESACTIVADO (no_turbo=1)`
- `[OK] CPU hibrida: nucleos P = 0-11, E = 12-15` (o parecido)
- `[OK] hilos 0..4 -> CPU 0 2 4 6 8`
- `no_turbo = 1 (debe ser 1)`
- `frecuencia actual = ... MHz (debe rondar 2300)`
- `PORTATIL LISTO.`

Si la frecuencia sale muy por encima de 2300 (por ejemplo, 3500 o más), el turbo no se apagó:
detente y envía `logs/00_preparar.txt`.

> Este paso **se pierde al reiniciar o suspender** el portátil. Si eso pasa, repítelo antes de
> seguir.

---

## 5. Paso 01 — Compilar (menos de 1 min)

```bash
bash scripts/omp/01_compilar_omp.sh 2>&1 | tee logs/01_compilar.txt
```

**Qué debes ver:** cuatro líneas `-> bin/omp/...` y **ningún** mensaje `warning` ni `error`.

---

## 6. Paso 02 — Verificar (unos 5 min) — OBLIGATORIO

```bash
bash scripts/omp/02_verificar_omp.sh 2>&1 | tee logs/02_verificar.txt
```

Hace cuatro chequeos. **Qué debes ver:**

| Chequeo | Debe decir |
|---|---|
| 0 · Entorno | `[OK]` en las 4 líneas de binarios y `turbo desactivado` |
| 1 · Reparto | `pacheco: cobertura COMPLETA` y `ciclica: cobertura COMPLETA` |
| 2 · Área | `OK` en las 10 filas y `las 10 areas coinciden` |
| 3 · Núcleos | cada `hilo N -> CPU X (esperada X)` con X igual en los dos lados, y `[OK]` en las dos propuestas |
| 4 · Relojes | `los relojes concuerdan` en las dos |

Al final debe decir **`TODOS LOS CHEQUEOS PASARON.`** Si dice `chequeo(s) fallaron`, **no sigas**:
envía `logs/02_verificar.txt`.

---

## 7. Paso 03 — Calibrar (unos 6 min)

```bash
bash scripts/omp/03_calibrar_omp.sh 2>&1 | tee logs/03_calibrar.txt
```

**Qué debes ver:** `pacheco P=1` alrededor de **24 s**, `ciclica P=1` alrededor de **49 s**, y
**`n ES ADECUADO`**. Si dice `n FUERA DE LA VENTANA`, no sigas: envía `logs/03_calibrar.txt`.

---

## 8. Paso 04 — Benchmark (dos sesiones de ~25 min)

Es la medición real. Se hace en **dos sesiones** de 5 rondas para no perder todo si algo se
interrumpe. **Durante cada sesión no toques el portátil.**

**Sesión 1:**

```bash
bash scripts/omp/04_benchmark_omp.sh --n 2100000000 --ronda-inicial 1 --ronda-final 5 --sesion omp_s1 2>&1 | tee logs/04_sesion1.txt
```

**Sesión 2** (justo después, sin reiniciar):

```bash
bash scripts/omp/04_benchmark_omp.sh --n 2100000000 --ronda-inicial 6 --ronda-final 10 --sesion omp_s2 2>&1 | tee logs/04_sesion2.txt
```

Verás pasar `RONDA DE CALENTAMIENTO`, luego `RONDA 1 de 5`, etc., con una línea por corrida. Al
final de cada sesión, en el `RESUMEN`:

- `corridas validas de esta tanda : 50`
- `corridas fallidas : 0`
- `fuera de tolerancia numerica : 0`

Si alguna de las dos últimas no es 0, termina igual la sesión y envía todo (sección 9).

> Si entre las dos sesiones el portátil se reinició o se suspendió, repite el **paso 00** antes de
> la sesión 2.

---

## 9. Paso final — Restaurar y enviar los resultados

**Restaurar el portátil** (reactiva el turbo):

```bash
bash scripts/omp/00_preparar_fedora.sh --restaurar 2>&1 | tee logs/99_restaurar.txt
```

**Empaquetar lo que hay que enviar:**

```bash
cd ~/paquete-openmp-fedora
tar czf resultados-openmp.tar.gz resultados logs
```

**Envía el archivo `resultados-openmp.tar.gz`.** Contiene:

- `resultados/omp/mediciones_omp.csv` → las mediciones (lo más importante).
- `logs/` → lo que mostró cada paso, para revisar que todo salió bien.

---

## 10. Si algo falla

**No intentes arreglarlo.** Envía el archivo `logs/` del paso que falló (o el `.tar.gz` de la sección
9 con lo que haya) y una captura de pantalla de la terminal. Estos son los casos más probables:

| Mensaje | Qué significa | Qué hacer |
|---|---|---|
| `g++: command not found` | falta el compilador | sección 2: `sudo dnf install -y gcc-c++` |
| `no existe .../intel_pstate/no_turbo` | el portátil usa otro control de frecuencia | detente y envía `logs/00_preparar.txt` |
| `solo hay N nucleos P fisicos` | no se detectaron bien los núcleos | detente y envía `logs/00_preparar.txt` |
| `falta .../lugares.txt` | no se hizo el paso 00 (o se borró) | repite el paso 00 |
| `el turbo esta activo` | el portátil se reinició o suspendió | repite el paso 00 |
| `se pidieron N hilos y el runtime dio M` | OpenMP no dio los hilos pedidos | detente y envía el log de ese paso |
| `[FALLO]` en cualquier chequeo del paso 02 | algo no cuadra en el reparto, el área o los núcleos | detente y envía `logs/02_verificar.txt` |
| La ventana de contraseña no aparece | falta polkit o se canceló | vuelve a ejecutar el paso; si se repite, envía el log |

Si se corta la luz o se interrumpe una sesión del paso 04, lo medido hasta ese momento queda
guardado en `resultados/omp/`. Envíalo igual: se puede continuar desde la ronda que faltó.
