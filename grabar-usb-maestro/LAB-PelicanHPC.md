# Laboratorio PelicanHPC — Referencia rápida

Actualizado: 2026-09-17 · Host: Fedora 44, i7-12650H (6 núcleos P + 4 E = 16 CPUs lógicas), 16 GiB

## Máquinas (libvirt, qemu:///system)

| VM | RAM / vCPU | Redes | IPs |
|---|---|---|---|
| PelicanMaster | 1 GiB / 1 | `nfs-lab` (NAT) + `pelican-cluster` | 192.168.50.114 (eth0) · 10.11.12.1 (eth1) |
| PelicanNode1 | 1 GiB / 1 | `pelican-cluster` (PXE) | 10.11.12.2 |
| PelicanNode2 | 1 GiB / 1 | `pelican-cluster` (PXE) | 10.11.12.3 |
| PelicanNode3 | 1 GiB / 1 | `pelican-cluster` (PXE) | 10.11.12.4 |
| PelicanNode4 | 1 GiB / 1 | `pelican-cluster` (PXE) | 10.11.12.5 |

Nombres internos: `pel1` (master), `pel2`–`pel5` (nodos).

### MACs (fijan la IP vía `/etc/ethers` de Pelican)

| VM | MAC | IP |
|---|---|---|
| PelicanMaster (eth0 NAT) | 52:54:00:17:4e:8f | DHCP libvirt |
| PelicanMaster (eth1) | 52:54:00:d9:0f:74 | 10.11.12.1 |
| PelicanNode1 | 52:54:00:35:5a:7d | 10.11.12.2 |
| PelicanNode2 | 52:54:00:e9:6d:78 | 10.11.12.3 |
| PelicanNode3 | 52:54:00:76:7c:78 | 10.11.12.4 |
| PelicanNode4 | 52:54:00:fa:dd:8c | 10.11.12.5 |

## Redes libvirt

- **`nfs-lab`** — NAT, bridge `virbr50`, 192.168.50.0/24, DHCP de libvirt. Da Internet al master y acceso desde el host.
- **`pelican-cluster`** — aislada, bridge `virbr60`, **sin IP en el host y sin DHCP** (para no chocar con el DHCP de Pelican). El host NO llega a 10.11.12.x; si hiciera falta: `pkexec ip addr add 10.11.12.254/24 dev virbr60`.

## Decisiones tomadas

- **NICs `e1000`, no virtio**: PelicanHPC v4.1 (kernel 3.16) no trae driver virtio; con virtio solo aparecía `lo`. Limitación: red emulada, latencia alta → afecta a benchmarks con mucha comunicación.
- **Firmware BIOS + chipset q35**: el PXE de los nodos no arranca con UEFI.
- **ISO como CDROM SATA**, no como disco VirtIO ("Import existing OS image" hace que no arranque).
- **Ganglia desactivado** (`GANGLIA="NO"`): `gmond` consumía el 100 % de la vCPU en cada nodo.
- **`MAXNODES=5`**: `pelican_restart_hpc` escaneaba 100 IPs con fping y tardaba muchísimo.

## Arranque y parada

```bash
# Restaurar (master primero)
virsh -c qemu:///system start PelicanMaster && sleep 15 && \
  for i in 1 2 3 4; do virsh -c qemu:///system start PelicanNode$i; done

# Guardar estado (nodos primero) — sobrevive al apagado del PC
for v in PelicanNode1 PelicanNode2 PelicanNode3 PelicanNode4 PelicanMaster; do
  virsh -c qemu:///system managedsave $v; done
```

Sistema live: si se apaga sin `managedsave`, se pierde TODO (`/home` vive en RAM).

## Anclado de vCPU (obligatorio antes de medir)

Se aplica en caliente para no invalidar el `managedsave`, **por eso NO persiste**: hay que reaplicarlo tras cada arranque.

```bash
i=0
for v in PelicanMaster PelicanNode1 PelicanNode2 PelicanNode3 PelicanNode4; do
  virsh -c qemu:///system vcpupin $v 0 $((i*2)) --live
  virsh -c qemu:///system emulatorpin $v 12-15 --live
  i=$((i+1))
done
```

Una VM por núcleo P (CPUs 0, 2, 4, 6, 8); emuladores QEMU en los núcleos E (12-15). Verificar con `virsh vcpupin <vm> --live`: si sale `0-15`, se perdió.

Mapa del host: CPUs 0-11 = 6 núcleos P (4,6-4,7 GHz, 2 hilos c/u) · CPUs 12-15 = 4 núcleos E (3,5 GHz).

## Acceso

- Host → master: `ssh user@192.168.50.114` (clave ya autorizada).
- Master → nodos: `ssh 10.11.12.2` … `.5`, sin contraseña (clave `~/.ssh/pelicanhpc_rsa`, `~/.ssh/config` con `StrictHostKeyChecking no`).
- `/home/user` se comparte por NFS con los nodos → `authorized_keys` es el mismo archivo para las 5 máquinas.
- El sistema live regenera las claves de host en cada arranque: `ssh-keygen -R 192.168.50.114` si SSH protesta.

## MPI

**Open MPI 1.6.5** (antigua) + g++ 4.9.2.

- Mapeo por nodo: **`-bynode`**. `--map-by node` NO existe en esta versión (falla).
- Sobresuscripción: funciona sin flags (`-np 10` → 2 procesos por máquina). No existe `--oversubscribe`.
- Hostfile: `~/tmp/bhosts`, con el master en la ÚLTIMA línea. Sin `-bynode`, `-np 2` pone ambos procesos en el mismo nodo.

```bash
mpic++ hola.cpp -o hola
mpirun -np 5 -bynode --hostfile ~/tmp/bhosts ./hola
```

Detección de sintaxis para scripts:
```bash
if mpirun --version 2>&1 | head -1 | grep -qE ' 1\.[0-6]\.'; then
  MAPFLAG="-bynode"; else MAPFLAG="--map-by node"; fi
```

## Limitaciones a declarar en el informe

1. Las 5 "máquinas" son VMs sobre **un solo host físico**.
2. **Red emulada `e1000`**: latencia muy superior a una red real; domina en programas con comunicación frecuente.
3. **CPU heterogénea** (P y E): sin anclado, una vCPU en núcleo E ralentiza todo el trabajo síncrono.
4. Memoria, caché L3 y controlador de memoria **compartidos** entre los 5 "nodos".
5. Turbo y escalado de frecuencia → repetir cada medición y reportar **mediana y dispersión**.

## Respaldos en el host

`~/Documents/ClaudeCode/pelican-backup/` → `pelican_config`, `hola.cpp`, este archivo.

## Reconstrucción desde cero

Si se pierde el estado: arrancar el master con la ISO, copiar `pelican_config` a `/home/user/`, y ejecutar `pelican_setup_netdevice`, `pelican_terminalserver`, `pelican_setup_user` (¡respaldar antes `~/.ssh/authorized_keys`, que lo sobrescribe!) y `pelican_restart_hpc`. Todo sin asistente gracias a `pelican_config`.

## Diagnóstico térmico del host (2026-09-19)

Medido con `00_diagnostico_host.sh` en dos escenarios (VMs apagadas y encendidas en reposo).

- **VMs en reposo no afectan**: caída de frecuencia 6,2 % (A) vs 6,0 % (B). Se puede medir con las VMs encendidas.
- **Límite térmico, no de potencia**: PL1 = 90 W, pero la CPU se estabiliza en ~40 W a 95-97 °C (Tjmax 100). La refrigeración del portátil solo evacúa ~40 W.
- La frecuencia cae en los primeros ~20 s y luego oscila entre 3.486 y 3.700 MHz (±3-5 % de ruido permanente).

### Turbo: apagarlo antes de medir (crítico)

| | 1 hilo | 5 hilos | Penalización | Speedup medido (ideal 5) |
|---|---|---|---|---|
| Con turbo | 2,41 s | 2,71 s | 12,4 % | **4,45** |
| Sin turbo | 4,62 s | 4,66 s | 0,9 % | **4,96** |

Con turbo, P=1 corre en un núcleo a frecuencia máxima y P=5 con todos los núcleos degradados: se subestima el speedup un ~11 % por hardware, no por el algoritmo.

```bash
# Antes de medir
pkexec sh -c 'echo 1 > /sys/devices/system/cpu/intel_pstate/no_turbo'
# Al terminar (o reiniciar el equipo)
pkexec sh -c 'echo 0 > /sys/devices/system/cpu/intel_pstate/no_turbo'
```

Mantener el perfil de plataforma en `performance` (NO balanced: sigue permitiendo turbo variable y cambia la curva del ventilador a mitad de prueba).

Pausar `intel_lpmd` durante las mediciones: reubica tareas en los núcleos E. Lo hace `run_diagnostico.sh` junto con el resto de servicios prescindibles.

### Verificación con turbo apagado (2º diagnóstico, 2026-09-19)

| | Con turbo | Sin turbo |
|---|---|---|
| Frecuencia media | 3.678 MHz | **2.299 MHz** (base) |
| Dispersión min-max | 16,3 % | **0,04 %** |
| Caída en 150 s | 6,0 % | **0,0 %** |
| Temperatura | 96 °C (techo térmico) | **62 → 66 °C** |
| Potencia | 48 → 41 W | **19 W** |

Con el turbo apagado la frecuencia es constante (2.299-2.300 MHz en 125 muestras), no hay throttling y la CPU queda lejos del límite térmico. **Este es el estado correcto para medir.** El veredicto automático del script dice "no hace falta apagar el turbo" porque mide un sistema que ya lo tiene apagado: ignorarlo.

Archivos: `diagnostico_{A,B}_*_20260919_00{19,24}*.txt` (sin turbo) y `*_00{01,06}*.txt` (con turbo).

## Conocimiento de proyecto (Obsidian)

Vault: `Proyectos/PelicanHPC MPI Lab/` — Brief, State, Decisions, Map y References.
Playbook del arranque y la red: `Recursos/Playbooks/libvirt-QEMU-PelicanHPC - PelicanHPC v4.1 en KVM no arranca desde la ISO y no detecta la red.md`.

Esta ficha es la referencia operativa (comandos y parámetros); el vault guarda el estado, las decisiones y el handoff entre sesiones.
