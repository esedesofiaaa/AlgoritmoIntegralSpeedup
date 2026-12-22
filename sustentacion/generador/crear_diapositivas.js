// =============================================================================
//  crear_diapositivas.js - genera sustentacion/diapositivas.pptx
//
//  El orden y la numeracion de las diapositivas son los de
//  sustentacion/BORRADOR-SUSTENTACION.md; el "Que decir" de cada seccion va en
//  las notas del orador. Las figuras se leen de analisis/figuras/: si se
//  regeneran con graficar.py, basta volver a correr este script.
//
//  AVISO: la presentacion vigente es sustentacion/diapositivasRaulLozano_SofiaSantis.pptx,
//  editada a mano en PowerPoint. Este script genera desde cero y NO incluye esas
//  ediciones; escribe en diapositivas.pptx a proposito, para no pisarla.
//
//  Uso (desde la raiz del proyecto):
//    node sustentacion/generador/crear_diapositivas.js
// =============================================================================
const path = require("path");
const pptxgen = require("pptxgenjs");

const RAIZ = path.resolve(__dirname, "..", "..");
const FIG = (f) => path.join(RAIZ, "analisis", "figuras", f);
const SALIDA = path.join(RAIZ, "sustentacion", "diapositivas.pptx");

// Proporcion ancho/alto de cada figura (pixeles de los PNG a 300 ppp)
const RATIO = {
  "fig0a_corridas_total.png": 3360 / 2340, "fig0b_corridas_computo.png": 3360 / 2340,
  "fig0c_linea_base.png": 3060 / 1260, "fig1_tablas.png": 3210 / 2010,
  "fig2_tiempo.png": 2646 / 1192, "fig3_speedup.png": 2945 / 2362,
  "fig3_speedup_grafica.png": 2945 / 1309, "fig_integral.png": 3074 / 1640,
  "fig4_amdahl.png": 2669 / 1133, "fig5_administracion.png": 2673 / 1111,
  "fig6_desviacion.png": 2971 / 1586, "fig7_rango.png": 2952 / 1655,
  "respaldo/arranque_por_ronda.png": 2672 / 1050, "respaldo/eficiencia.png": 2647 / 1074,
};

// ------------------------------------------------------------------ estilo
const C = {
  noche: "14213D",      // fondo de portada, secciones y cierre
  tinta: "1F2933", tinta2: "52514E", tinta3: "8A8983",
  linea: "D9DDE3", suave: "F3F5F8",
  bloques: "2A78D6", ciclica: "EB6834",   // mismos colores que las figuras
  blanco: "FFFFFF", hielo: "C9D6EA",
};
const TIT = "Cambria", CUERPO = "Calibri";
const W = 13.333, H = 7.5, M = 0.6;

const pres = new pptxgen();
pres.layout = "LAYOUT_WIDE";
pres.title = "Speedup de la regla del trapecio con MPI";

// --------------------------------------------------------------- utilidades
function texto(slide, t, o) {
  slide.addText(t, Object.assign({ isTextBox: true, fontFace: CUERPO, color: C.tinta,
    fontSize: 15, valign: "top", margin: 0 }, o));
}

function encabezado(slide, n, seccion, titulo) {
  texto(slide, `${n} · ${seccion}`.toUpperCase(), { x: M, y: 0.32, w: 9, h: 0.3,
    fontSize: 11, color: C.tinta3, charSpacing: 1 });
  texto(slide, titulo, { x: M, y: 0.62, w: W - 2 * M, h: 0.75, fontFace: TIT, fontSize: 30,
    bold: true, color: C.tinta, valign: "middle" });
}

function nueva(n, seccion, titulo, notas) {
  const s = pres.addSlide();
  s.background = { color: C.blanco };
  encabezado(s, n, seccion, titulo);
  if (notas) s.addNotes(notas);
  return s;
}

// Coloca una figura dentro de una caja conservando su proporcion.
function figura(slide, archivo, caja, alinear = "centro") {
  const r = RATIO[archivo];
  let w = caja.w, h = w / r;
  if (h > caja.h) { h = caja.h; w = h * r; }
  const x = alinear === "izq" ? caja.x : caja.x + (caja.w - w) / 2;
  const y = caja.y + (caja.h - h) / 2;
  slide.addImage({ path: FIG(archivo), x, y, w, h,
    altText: `Figura ${archivo.replace(".png", "")}` });
  return { x, y, w, h };
}

function circulo(slide, x, y, d, relleno, etiqueta, colorTexto = C.blanco, tam = 14) {
  slide.addShape(pres.shapes.OVAL, { x, y, w: d, h: d, fill: { color: relleno },
    line: { color: relleno } });
  texto(slide, etiqueta, { x, y, w: d, h: d, align: "center", valign: "middle",
    fontSize: tam, bold: true, color: colorTexto });
}

function vinetas(slide, items, caja, tam = 15) {
  slide.addText(items.map((t, i) => ({ text: t, options: { bullet: true,
    breakLine: i < items.length - 1, paraSpaceAfter: 8 } })),
    Object.assign({ isTextBox: true, fontFace: CUERPO, fontSize: tam, color: C.tinta,
      valign: "top", margin: 0 }, caja));
}

function tarjeta(slide, x, y, w, h) {
  slide.addShape(pres.shapes.ROUNDED_RECTANGLE, { x, y, w, h, rectRadius: 0.08,
    fill: { color: C.suave }, line: { color: C.suave } });
}

// ============================================================ diapositivas
// 1 · Portada -----------------------------------------------------------------
{
  const s = pres.addSlide();
  s.background = { color: C.noche };
  texto(s, "SISTEMAS DISTRIBUIDOS · UPB", { x: M + 0.1, y: 1.2, w: 10, h: 0.35, fontSize: 13,
    color: C.hielo, charSpacing: 2 });
  texto(s, "Speedup de la regla del trapecio con MPI", { x: M + 0.1, y: 1.8, w: 11.5, h: 1.8,
    fontFace: TIT, fontSize: 44, bold: true, color: C.blanco });
  texto(s, "5 computadores físicos · 2 formas de repartir el trabajo · 100 corridas",
    { x: M + 0.1, y: 3.75, w: 11.5, h: 0.5, fontSize: 20, color: C.hielo });
  // motivo: los 5 nodos como circulos, el maestro distinto
  for (let i = 0; i < 5; i++) {
    circulo(s, M + 0.1 + i * 0.95, 5.1, 0.65, i === 0 ? C.ciclica : C.bloques,
      i === 0 ? "M" : String(i), C.blanco, 16);
  }
  texto(s, "maestro + 4 esclavos", { x: M + 0.1, y: 5.9, w: 5, h: 0.35, fontSize: 12,
    color: C.hielo });
  texto(s, "Septiembre de 2026", { x: M + 0.1, y: 6.55, w: 6, h: 0.35, fontSize: 13,
    color: C.hielo });
  s.addNotes("Vamos a mostrar cuánto se acelera un cálculo numérico cuando se reparte entre " +
    "varios computadores, y por qué la forma de repartirlo importa tanto como el número de máquinas.");
}

// 2 · El problema -------------------------------------------------------------
{
  const s = nueva(2, "El problema", "Calcular una integral repartiéndola entre nodos",
    "La función tiene primitiva conocida, así que cada corrida se compara contra el valor " +
    "exacto: un tiempo solo cuenta si el resultado es correcto. n se eligió para que cada " +
    "corrida dure entre 20 y 60 s: suficiente para que el ruido de arranque pese poco, sin que " +
    "el experimento se vuelva eterno. En la figura: a la izquierda todo el intervalo, donde las " +
    "unas 3 183 oscilaciones se ven como un área llena bajo la recta y = x; a la derecha un " +
    "acercamiento a [0, 10] con 12 trapecios, para ver cómo la regla aproxima el área. En el " +
    "experimento cada oscilación lleva unos 660 000 trapecios.");
  tarjeta(s, M, 1.65, 4.75, 1.75);
  texto(s, "∫₀¹⁰⁰⁰⁰  x · sin²(x)  dx", { x: M + 0.3, y: 1.8, w: 4.3, h: 0.8, fontFace: TIT,
    fontSize: 28, color: C.tinta });
  texto(s, "Regla del trapecio compuesta, comparada en cada corrida contra el valor exacto " +
    "de la primitiva.", { x: M + 0.3, y: 2.65, w: 4.2, h: 0.7, fontSize: 13, color: C.tinta2 });
  vinetas(s, [
    "n = 2 100 000 000 trapecios, divisible entre 1, 2, 3, 4 y 5",
    "Paralelizado con MPI, de 1 a 5 nodos",
    "Pregunta: ¿cuánto baja el tiempo al agregar nodos (speedup) y qué lo limita?",
  ], { x: M, y: 3.7, w: 4.75, h: 2.0 }, 15);
  figura(s, "fig_integral.png", { x: 5.65, y: 1.55, w: W - M - 5.65, h: 4.15 });
  const stats = [["2,1 × 10⁹", "trapecios por corrida"], ["1 a 5", "nodos"],
    ["2,06 × 10⁻¹²", "error relativo máximo en las 100 corridas"]];
  const cw = (W - 2 * M) / 3;
  stats.forEach(([v, l], i) => {
    const x = M + i * cw;
    texto(s, v, { x, y: 5.95, w: cw - 0.3, h: 0.7, fontFace: TIT, fontSize: 32, bold: true,
      color: i === 2 ? C.ciclica : C.bloques });
    texto(s, l, { x, y: 6.65, w: cw - 0.3, h: 0.4, fontSize: 13, color: C.tinta2 });
  });
}

// 3 · Dos formas de repartir --------------------------------------------------
{
  const s = nueva(3, "El problema", "Dos formas de repartir los trapecios",
    "Las dos propuestas son independientes y fieles a su fuente; no comparten código. Las dos " +
    "reparten bien la carga (cada proceso recibe n/P trapecios), pero la cíclica hace el doble " +
    "de evaluaciones de f. Ese es el punto de la siguiente diapositiva. El chequeo 1 de " +
    "02_verificar.sh imprimió exactamente estos repartos con n = 12 y P = 3.");
  const tonos = ["2F3E50", "6B7C8F", "B4C0CC"];
  const txt = [C.blanco, C.blanco, C.tinta];
  const filas = [
    { nombre: "Bloques (Pacheco)", color: C.bloques, dueño: (i) => Math.floor(i / 4),
      pie: "tramos contiguos · n + P evaluaciones de f",
      fuente: "Pacheco, An Introduction to Parallel Programming, §3.3.2" },
    { nombre: "Cíclica", color: C.ciclica, dueño: (i) => i % 3,
      pie: "intercalado (round-robin) · 2n evaluaciones de f",
      fuente: "Quinn, Parallel Programming in C with MPI and OpenMP, cap. 5; Grama et al., cap. 3" },
  ];
  filas.forEach((f, k) => {
    const y0 = 1.75 + k * 2.55;
    circulo(s, M, y0 + 0.02, 0.32, f.color, "");
    texto(s, f.nombre, { x: M + 0.45, y: y0, w: 5, h: 0.4, fontFace: TIT, fontSize: 20, bold: true });
    for (let i = 0; i < 12; i++) {
      const p = f.dueño(i);
      const x = M + i * 0.72;
      s.addShape(pres.shapes.ROUNDED_RECTANGLE, { x, y: y0 + 0.6, w: 0.62, h: 0.62,
        rectRadius: 0.06, fill: { color: tonos[p] }, line: { color: tonos[p] } });
      texto(s, String(i), { x, y: y0 + 0.6, w: 0.62, h: 0.62, align: "center",
        valign: "middle", fontSize: 14, bold: true, color: txt[p] });
    }
    texto(s, f.pie, { x: M, y: y0 + 1.35, w: 8.6, h: 0.35, fontSize: 14, color: C.tinta });
    texto(s, f.fuente, { x: M, y: y0 + 1.7, w: 8.6, h: 0.35, fontSize: 11.5, color: C.tinta3,
      italic: true });
  });
  // leyenda de procesos
  texto(s, "Proceso", { x: 9.8, y: 1.8, w: 2, h: 0.35, fontSize: 13, color: C.tinta2 });
  tonos.forEach((t, p) => {
    s.addShape(pres.shapes.ROUNDED_RECTANGLE, { x: 9.8, y: 2.25 + p * 0.55, w: 0.4, h: 0.4,
      rectRadius: 0.05, fill: { color: t }, line: { color: t } });
    texto(s, `P${p}`, { x: 10.35, y: 2.25 + p * 0.55, w: 1, h: 0.4, valign: "middle", fontSize: 14 });
  });
  tarjeta(s, 9.8, 4.2, 2.95, 2.2);
  texto(s, "12 trapecios entre 3 procesos: cada proceso recibe 4 en los dos casos. " +
    "Lo que cambia es cuáles.", { x: 10.0, y: 4.4, w: 2.55, h: 1.9, fontSize: 13.5,
    color: C.tinta });
}

// 4 · Por qué la cíclica tarda el doble ---------------------------------------
{
  const s = nueva(4, "El problema", "La cíclica tarda casi el doble, incluso con un nodo",
    "Dos trapecios vecinos comparten un lado. En bloques, los vecinos viven en el mismo proceso " +
    "y el punto compartido se calcula una vez. En la cíclica, el vecino del trapecio i está en " +
    "otro proceso, así que cada trapecio calcula sus dos lados. El algoritmo es el mismo para " +
    "cualquier P, por eso la diferencia existe incluso con un solo nodo: la razón es 1,94 en " +
    "P = 1, 2, 3, 4 y 5. No es un problema de red ni de nodos: es estructural. " +
    "Si preguntan por qué 1,94 y no 2: el control del bucle se paga una vez por vuelta en las dos, " +
    "y el procesador superpone parte de las dos evaluaciones. No lo medimos por separado.");
  const codigo = [
    { t: "Bloques", c: C.bloques, l: ["for (i = 1; i <= local_n - 1; i++)",
      "    integral += f(local_a + i*h);"], nota: "1 evaluación por punto: los puntos compartidos se reutilizan" },
    { t: "Cíclica", c: C.ciclica, l: ["for (i = rank; i < n; i += P)",
      "    suma_local += f(xi) + f(xi1);"], nota: "2 evaluaciones por trapecio: el vecino está en otro proceso" },
  ];
  codigo.forEach((b, k) => {
    const y = 1.75 + k * 2.4;
    circulo(s, M, y + 0.04, 0.3, b.c, "");
    texto(s, b.t, { x: M + 0.45, y, w: 4, h: 0.4, fontFace: TIT, fontSize: 19, bold: true });
    s.addShape(pres.shapes.ROUNDED_RECTANGLE, { x: M, y: y + 0.5, w: 7.2, h: 1.0,
      rectRadius: 0.06, fill: { color: "1E2530" }, line: { color: "1E2530" } });
    texto(s, b.l.join("\n"), { x: M + 0.25, y: y + 0.58, w: 6.8, h: 0.85, fontFace: "Courier New",
      fontSize: 15, color: "E6EDF3", valign: "middle" });
    texto(s, b.nota, { x: M, y: y + 1.6, w: 7.2, h: 0.35, fontSize: 13.5, color: C.tinta2 });
  });
  // cifras
  texto(s, "Con 1 nodo (cómputo)", { x: 8.6, y: 1.8, w: 4.2, h: 0.35, fontSize: 13, color: C.tinta2 });
  [["26,2 s", "Bloques", C.bloques], ["50,8 s", "Cíclica", C.ciclica]].forEach(([v, l, c], i) => {
    texto(s, v, { x: 8.6, y: 2.2 + i * 1.3, w: 4.2, h: 0.8, fontFace: TIT, fontSize: 44,
      bold: true, color: c });
    texto(s, l, { x: 8.6, y: 2.95 + i * 1.3, w: 4.2, h: 0.35, fontSize: 13, color: C.tinta2 });
  });
  tarjeta(s, 8.6, 5.0, 4.15, 1.55);
  texto(s, "Razón cíclica / bloques = 1,94 con P = 1, 2, 3, 4 y 5: es estructural, no depende " +
    "de los nodos.", { x: 8.8, y: 5.15, w: 3.8, h: 1.3, fontSize: 14 });
}

// 5 · El cluster --------------------------------------------------------------
{
  const s = nueva(5, "El montaje", "El clúster: 5 computadores en una red aislada",
    "El maestro reparte las direcciones por DHCP y el sistema operativo a los esclavos por la " +
    "red; los discos de las máquinas no se tocan. La red va aislada porque el DHCP de Pelican, " +
    "conectado a la red de la universidad, repartiría direcciones a equipos ajenos. " +
    "Si preguntan por qué un proceso por nodo si hay 16 hilos: el programa es MPI puro, sin hilos; " +
    "los 16 hilos son 8 núcleos con SMT; y aquí medimos escalabilidad entre nodos.");
  // switch
  s.addShape(pres.shapes.ROUNDED_RECTANGLE, { x: M + 0.1, y: 4.35, w: 4 * 1.4 + 0.9, h: 0.6,
    rectRadius: 0.08, fill: { color: C.tinta }, line: { color: C.tinta } });
  texto(s, "Switch Gigabit aislado", { x: M + 0.1, y: 4.35, w: 4 * 1.4 + 0.9, h: 0.6, align: "center",
    valign: "middle", fontSize: 13, bold: true, color: C.blanco });
  const nodos = [["pel1", "maestro", ".1"], ["pel2", "", ".2"], ["pel3", "", ".3"],
    ["pel4", "", ".4"], ["pel5", "", ".5"]];
  nodos.forEach(([n, rol, ip], i) => {
    const x = M + i * 1.4, y = 2.0;
    const c = i === 0 ? C.ciclica : C.bloques;
    s.addShape(pres.shapes.LINE, { x: x + 0.55, y: y + 1.55, w: 0, h: 4.35 - (y + 1.55),
      line: { color: C.tinta3, width: 1.5 } });
    circulo(s, x + 0.1, y, 0.9, c, i === 0 ? "M" : String(i), C.blanco, 18);
    texto(s, n, { x, y: y + 0.95, w: 1.1, h: 0.3, align: "center", fontSize: 13, bold: true });
    texto(s, `10.11.12${ip}`, { x: x - 0.1, y: y + 1.22, w: 1.3, h: 0.3, align: "center",
      fontSize: 10.5, color: C.tinta2 });
  });
  texto(s, "USB en el maestro · los esclavos arrancan por red (PXE) y corren en RAM · /home compartido por NFS",
    { x: M, y: 5.3, w: 6.9, h: 0.7, fontSize: 13, color: C.tinta2 });
  // especificaciones
  tarjeta(s, 7.85, 1.75, 4.9, 4.9);
  const esp = [["Equipo", "HP ProDesk 405 G6 SFF (×5, idénticos)"],
    ["CPU", "AMD Ryzen 7 PRO 4750G · 8 núcleos / 16 hilos"],
    ["RAM", "16 GB DDR4-3200 (un módulo)"],
    ["Sistema", "PelicanHPC v6 · Debian 13"],
    ["MPI", "Open MPI 5.0.7 · GCC 14.2"],
    ["Uso", "1 proceso MPI por nodo, fijo en un núcleo"]];
  esp.forEach(([k, v], i) => {
    texto(s, k, { x: 8.1, y: 2.0 + i * 0.75, w: 1.2, h: 0.6, fontSize: 13, bold: true,
      color: C.tinta2 });
    texto(s, v, { x: 9.3, y: 2.0 + i * 0.75, w: 3.3, h: 0.7, fontSize: 14 });
  });
}

// 6 · Como llegamos aqui ------------------------------------------------------
{
  const s = nueva(6, "El montaje", "Del clúster virtual al físico",
    "El primer montaje enseñó que el hardware puede fingir un resultado. Con turbo, un núcleo " +
    "solo va más rápido que cinco a la vez, así que P = 1 se medía en un procesador más rápido " +
    "que P = 5: el hardware solo daba 4,45 de speedup con 5 hilos. Por eso el turbo se apaga en " +
    "todo el experimento. El montaje físico quita las demás limitaciones de las máquinas " +
    "virtuales: red emulada, caché y memoria compartidas.");
  s.addShape(pres.shapes.LINE, { x: M + 0.45, y: 2.55, w: W - 2 * M - 0.9, h: 0,
    line: { color: C.linea, width: 3 } });
  const hitos = [
    ["19 sep", "Clúster virtual", "5 máquinas virtuales sobre un portátil con Fedora."],
    ["19 sep", "El turbo engaña", "Con turbo, el hardware solo da 4,45 de speedup con 5 hilos (ideal 5): un sesgo del 11 %. Sin turbo, 4,96."],
    ["25 sep", "Clúster físico", "5 computadores reales: red, caché y memoria propias en cada nodo."],
    ["25–28 sep", "Medición y análisis", "100 corridas en dos sesiones y análisis reproducible desde el CSV."],
  ];
  const ancho = (W - 2 * M) / 4;
  hitos.forEach(([f, t, d], i) => {
    const x = M + i * ancho;
    circulo(s, x + 0.2, 2.2, 0.7, i === 1 ? C.ciclica : C.bloques, String(i + 1), C.blanco, 18);
    texto(s, f, { x: x + 0.2, y: 3.1, w: ancho - 0.4, h: 0.35, fontSize: 13, color: C.tinta3 });
    texto(s, t, { x: x + 0.2, y: 3.45, w: ancho - 0.4, h: 0.5, fontFace: TIT, fontSize: 19, bold: true });
    texto(s, d, { x: x + 0.2, y: 4.05, w: ancho - 0.5, h: 2.2, fontSize: 14, color: C.tinta2 });
  });
}

// 7 · Controles ---------------------------------------------------------------
{
  const s = nueva(7, "El montaje", "Controles para medir el algoritmo y no el hardware",
    "Cada control responde a algo que vimos o que el protocolo tenía que descartar. El del núcleo " +
    "fijo lo descubrimos en el propio clúster: Open MPI 5 ata el proceso a un núcleo si hay 1 o 2 " +
    "procesos, pero al procesador entero (16 hilos) si hay más. Sin fijarlo, P = 1–2 y P = 3–5 " +
    "habrían corrido con reglas distintas.");
  const ctr = [
    ["Turbo apagado", "Tope de 3,6 GHz en los 5 nodos.", "Evita que P = 1 corra en un procesador más rápido que P = 5."],
    ["Modo performance", "Verificado en los 16 núcleos de cada nodo.", "Evita que la frecuencia suba y baje entre corridas."],
    ["Un proceso por nodo", "slots=1 · --map-by node", "Evita medir 5 procesos apilados creyendo que son 5 nodos."],
    ["Proceso fijo en un núcleo", "--bind-to core", "Evita que Open MPI use reglas distintas para P ≤ 2 y P > 2."],
    ["Red aislada", "Switch propio, sin cable a la pared.", "Evita tráfico ajeno y el DHCP de Pelican en la red de la universidad."],
    ["Resultado verificado", "Error relativo < 10⁻¹⁰ en cada corrida.", "Evita contar el tiempo de una corrida que calculó mal."],
  ];
  const cw = (W - 2 * M - 0.6) / 3, ch = 2.35;
  ctr.forEach(([t, como, evita], i) => {
    const x = M + (i % 3) * (cw + 0.3), y = 1.7 + Math.floor(i / 3) * (ch + 0.3);
    tarjeta(s, x, y, cw, ch);
    circulo(s, x + 0.25, y + 0.25, 0.55, C.bloques, String(i + 1), C.blanco, 15);
    texto(s, t, { x: x + 0.95, y: y + 0.28, w: cw - 1.1, h: 0.5, fontFace: TIT, fontSize: 18,
      bold: true, valign: "middle" });
    texto(s, como, { x: x + 0.25, y: y + 0.95, w: cw - 0.5, h: 0.45, fontSize: 13, color: C.tinta2 });
    texto(s, evita, { x: x + 0.25, y: y + 1.4, w: cw - 0.5, h: 0.85, fontSize: 14 });
  });
}

// 8 · Linea base --------------------------------------------------------------
{
  const s = nueva(8, "El montaje", "Los 5 nodos rinden igual: 0,5 % de diferencia",
    "Antes de medir, cada máquina corrió sola el mismo trabajo. Tardaron entre 26,153 y 26,286 s: " +
    "la más lenta es 0,5 % más lenta que la más rápida (factor 1,005; se consideran equivalentes " +
    "por debajo de 1,05). Esto importa porque, con reparto estático, el tiempo en paralelo lo " +
    "marca el nodo más lento. pel3 tuvo una corrida de 26,55 s y dos de 26,15 s: un pico " +
    "aislado, no una máquina más lenta.");
  figura(s, "fig0c_linea_base.png", { x: M, y: 1.6, w: 8.7, h: 4.6 }, "izq");
  texto(s, "1,005", { x: 9.75, y: 1.9, w: 3, h: 0.9, fontFace: TIT, fontSize: 48, bold: true,
    color: C.bloques });
  texto(s, "más lenta / más rápida", { x: 9.75, y: 2.8, w: 3, h: 0.4, fontSize: 14, color: C.tinta2 });
  texto(s, "Con reparto estático, el tiempo en paralelo lo marca el nodo más lento. Por eso se " +
    "mide cada nodo antes del benchmark.", { x: 9.75, y: 3.55, w: 3, h: 2.2, fontSize: 14.5 });
}

// 9 · Verificacion ------------------------------------------------------------
{
  const s = nueva(9, "El montaje", "Cinco comprobaciones antes de medir",
    "El chequeo 3 tenía un error que corregimos: la primera versión contaba su propio comando y " +
    "habría pasado aunque un nodo no trabajara. Tras corregirlo mostró 1 proceso por nodo, que " +
    "es lo esperado. En máquinas físicas, un nodo sin trabajo no se nota en el resultado final; " +
    "por eso este chequeo es clave.");
  const ch = [
    ["Reparto completo", "Las dos propuestas cubren los n trapecios, sin huecos ni repetidos."],
    ["Resultado correcto", "Las 10 configuraciones dan la misma área (error 10⁻¹² a 10⁻¹⁴)."],
    ["Los 5 nodos trabajan", "Un proceso en cada nodo durante una corrida (tras corregir el chequeo)."],
    ["Relojes coherentes", "El reloj del sistema y el de MPI difieren en 1–2 µs."],
    ["Calibración de n", "Con P = 1: bloques 26,2 s y cíclica 50,8 s, dentro de la ventana de 20–60 s."],
  ];
  ch.forEach(([t, d], i) => {
    const y = 1.7 + i * 1.0;
    circulo(s, M, y, 0.6, i === 2 ? C.ciclica : C.bloques, String(i + 1), C.blanco, 15);
    texto(s, t, { x: M + 0.85, y: y + 0.02, w: 3.6, h: 0.55, fontFace: TIT, fontSize: 18,
      bold: true, valign: "middle" });
    texto(s, d, { x: M + 4.5, y: y + 0.02, w: 7.6, h: 0.55, fontSize: 15, valign: "middle" });
  });
  texto(s, "Resultado: todos los chequeos pasaron. El chequeo 3 se corrigió y el 02 se repitió completo.",
    { x: M, y: 6.75, w: 12, h: 0.35, fontSize: 13, color: C.tinta2, italic: true });
}

// 10 · Protocolo --------------------------------------------------------------
{
  const s = nueva(10, "El montaje", "Protocolo: 100 corridas en orden intercalado",
    "Si se hicieran las 10 repeticiones seguidas de cada configuración, cualquier cambio durante " +
    "la hora de medición (calentamiento de las máquinas, temperatura de la sala) caería sobre una " +
    "configuración y parecería una diferencia entre propuestas. Intercalando, afecta a todas por " +
    "igual y se cancela en el speedup. Separar cómputo y total permite ver cuánto cuesta arrancar MPI.");
  // rejilla de rondas
  texto(s, "Cada ronda ejecuta una vez las 10 configuraciones", { x: M, y: 1.65, w: 6.5, h: 0.35,
    fontSize: 14, bold: true });
  const cfg = ["B1", "B2", "B3", "B4", "B5", "C1", "C2", "C3", "C4", "C5"];
  const rondas = ["cal.", "1", "2", "…", "10"];
  rondas.forEach((r, j) => {
    const y = 2.15 + j * 0.52;
    texto(s, r, { x: M, y, w: 0.6, h: 0.42, fontSize: 12, color: C.tinta2, valign: "middle" });
    cfg.forEach((c, i) => {
      const x = M + 0.7 + i * 0.58;
      const col = j === 0 ? C.linea : (i < 5 ? C.bloques : C.ciclica);
      if (r === "…") {
        texto(s, "⋮", { x, y, w: 0.5, h: 0.42, align: "center", fontSize: 14, color: C.tinta3 });
        return;
      }
      s.addShape(pres.shapes.ROUNDED_RECTANGLE, { x, y, w: 0.5, h: 0.42, rectRadius: 0.05,
        fill: { color: col }, line: { color: col } });
      texto(s, c, { x, y, w: 0.5, h: 0.42, align: "center", valign: "middle", fontSize: 10.5,
        bold: true, color: j === 0 ? C.tinta2 : C.blanco });
    });
  });
  texto(s, "B = Bloques, C = Cíclica, número = P. La fila «cal.» es el calentamiento: se mide y se descarta.",
    { x: M, y: 4.8, w: 6.6, h: 0.6, fontSize: 12, color: C.tinta2 });
  vinetas(s, ["2 propuestas × 5 valores de P × 10 rondas = 100 corridas",
    "Dos sesiones de 5 rondas (27 min cada una); el CSV se copia entre sesiones"],
    { x: M, y: 5.5, w: 6.6, h: 1.4 }, 14);
  // marcas de tiempo
  texto(s, "Cuatro marcas de tiempo, todas en el maestro", { x: 7.8, y: 1.65, w: 5, h: 0.35,
    fontSize: 14, bold: true });
  const x0 = 7.9, x1 = 12.6, yl = 2.9;
  s.addShape(pres.shapes.LINE, { x: x0, y: yl, w: x1 - x0, h: 0, line: { color: C.tinta3, width: 2 } });
  const marcas = [["M1", 0, "antes de mpirun"], ["M2", 0.28, "tras MPI_Barrier"],
    ["M3", 0.78, "tras MPI_Reduce"], ["M4", 1, "al terminar"]];
  marcas.forEach(([m, f, d]) => {
    const x = x0 + f * (x1 - x0);
    circulo(s, x - 0.22, yl - 0.22, 0.44, C.tinta, m, C.blanco, 11);
    texto(s, d, { x: x - 0.75, y: yl + 0.32, w: 1.5, h: 0.5, align: "center", fontSize: 11,
      color: C.tinta2 });
  });
  s.addShape(pres.shapes.RECTANGLE, { x: x0 + 0.28 * (x1 - x0), y: yl - 0.75, w: 0.5 * (x1 - x0),
    h: 0.3, fill: { color: C.bloques }, line: { color: C.bloques } });
  texto(s, "cómputo = M3 − M2", { x: x0 + 0.28 * (x1 - x0), y: yl - 0.75, w: 0.5 * (x1 - x0), h: 0.3,
    align: "center", valign: "middle", fontSize: 11, bold: true, color: C.blanco });
  tarjeta(s, 7.8, 4.0, 4.95, 2.6);
  texto(s, [
    { text: "Tiempo de cómputo = M3 − M2", options: { bold: true, breakLine: true } },
    { text: "solo la integral y la suma final.", options: { breakLine: true } },
    { text: " ", options: { breakLine: true, fontSize: 8 } },
    { text: "Tiempo total = M4 − M1", options: { bold: true, breakLine: true } },
    { text: "lo que tarda la corrida completa, incluido arrancar y cerrar MPI." },
  ], { x: 8.05, y: 4.2, w: 4.5, h: 2.3, fontSize: 14.5 });
}

// 11-18 · Resultados con figura ------------------------------------------------
function diapositivaFigura(n, titulo, archivo, notas, lateral) {
  const s = nueva(n, "Resultados", titulo, notas);
  if (lateral) {
    const f = figura(s, archivo, { x: M, y: 1.55, w: 8.9, h: 5.55 }, "izq");
    const x = f.x + f.w + 0.4;
    lateral(s, x, W - M - x);
  } else {
    figura(s, archivo, { x: M, y: 1.55, w: W - 2 * M, h: 5.6 });
  }
  return s;
}

diapositivaFigura(11, "Los datos: las 100 corridas", "fig0a_corridas_total.png",
  "Este es el CSV completo en limpio. Cada celda es una corrida. Se ve a simple vista que las 10 " +
  "repeticiones de cada columna son casi iguales, y que el tiempo baja al agregar nodos. La tabla " +
  "de tiempo de cómputo está en el anexo A1.",
  (s, x, w) => {
    texto(s, "120 filas en el CSV", { x, y: 1.9, w, h: 0.4, fontSize: 15, bold: true });
    vinetas(s, ["100 corridas válidas", "20 de calentamiento, descartadas", "0 fuera de tolerancia"],
      { x, y: 2.4, w, h: 1.6 }, 14);
    texto(s, "Las 10 repeticiones de cada columna son casi iguales: la variación es de milisegundos.",
      { x, y: 4.2, w, h: 1.6, fontSize: 14, color: C.tinta2 });
  });

diapositivaFigura(12, "Resumen: Ts, Tp y speedup", "fig1_tablas.png",
  "Ts es el promedio con un nodo; Tp el promedio con P nodos. Con 5 nodos, el cómputo de bloques " +
  "baja de 26,153 s a 5,236 s: speedup 4,995. La cíclica: 50,776 s a 10,175 s, speedup 4,990. En " +
  "tiempo total los speedups bajan a 4,618 y 4,767 porque se suma el arranque de MPI. La marca † " +
  "en Bloques P = 1: tras la pausa entre rondas, arrancar MPI tarda ~0,74 s en vez de ~0,57 s; " +
  "solo afecta al tiempo total de esa fila (anexo A3).",
  (s, x, w) => {
    texto(s, "Con 5 nodos", { x, y: 1.9, w, h: 0.4, fontSize: 15, bold: true });
    [["4,995", "Bloques · cómputo", C.bloques], ["4,990", "Cíclica · cómputo", C.ciclica],
      ["4,618", "Bloques · total", C.bloques], ["4,767", "Cíclica · total", C.ciclica]].forEach(([v, l, c], i) => {
      texto(s, v, { x, y: 2.35 + i * 1.08, w, h: 0.62, fontFace: TIT, fontSize: 30, bold: true, color: c });
      texto(s, l, { x, y: 2.95 + i * 1.08, w, h: 0.35, fontSize: 12.5, color: C.tinta2 });
    });
  });

diapositivaFigura(13, "El tiempo baja al agregar nodos", "fig2_tiempo.png",
  "Esta es la curva que baja. Con 5 nodos, bloques pasa de 26,2 s a 5,2 s y la cíclica de 50,8 s a " +
  "10,2 s. La cíclica está siempre arriba porque hace el doble de trabajo. La siguiente diapositiva " +
  "muestra lo mismo como speedup, que sube.");

diapositivaFigura(14, "Speedup = Ts / Tp: casi ideal en cómputo", "fig3_speedup_grafica.png",
  "El speedup dice cuántas veces más rápido es con P nodos que con uno. Como Tp está en el " +
  "denominador, cuando el tiempo baja el speedup sube; el ideal es la diagonal Speedup = P. En " +
  "cómputo las dos propuestas quedan prácticamente sobre la diagonal. En tiempo total se separan " +
  "del ideal por el arranque de MPI, que no se reparte. Si preguntan si la fórmula contempla el " +
  "tiempo de cada nodo: Tp es el tiempo de reloj de la corrida completa y lo marca el nodo más " +
  "lento, porque la marca final se toma después de MPI_Reduce. Si preguntan por dividir Tp entre P: " +
  "anexo A4.",
  (s, x, w) => {
    texto(s, "Speedup = Ts / Tp", { x, y: 1.9, w, h: 0.5, fontFace: TIT, fontSize: 22, bold: true });
    texto(s, "Ts: promedio con P = 1\nTp: promedio medido con P nodos", { x, y: 2.5, w, h: 0.9,
      fontSize: 14, color: C.tinta2 });
    tarjeta(s, x, 3.6, w, 1.5);
    texto(s, "26,153 / 5,236 = 4,995", { x: x + 0.2, y: 3.8, w: w - 0.4, h: 0.5, fontSize: 17, bold: true,
      color: C.bloques });
    texto(s, "Bloques, 5 nodos, cómputo", { x: x + 0.2, y: 4.35, w: w - 0.4, h: 0.4, fontSize: 12.5,
      color: C.tinta2 });
    texto(s, "Tp lo marca el nodo más lento: la marca final se toma después de MPI_Reduce.",
      { x, y: 5.35, w, h: 1.3, fontSize: 13.5 });
  });

diapositivaFigura(15, "La medición es repetible: variación menor al 0,6 %", "fig6_desviacion.png",
  "Casi todas las configuraciones varían menos de 22 ms entre sus 10 corridas; ninguna supera el " +
  "0,6 % de su promedio. Dos columnas sobresalen, las dos con causa conocida: Bloques P = 1 en " +
  "tiempo total (109 ms, el arranque de MPI tras la pausa) y Cíclica P = 5 (54 ms, un pico aislado " +
  "en la ronda 5). La desviación absoluta crece con la duración de la corrida: la cíclica con P = 1 " +
  "tiene 22 ms, pero dura 51 s.");

diapositivaFigura(16, "Mínimo, máximo y barras de error", "fig7_rango.png",
  "Marcador = promedio, barra gruesa = más o menos 1 desviación estándar, línea fina = de la corrida " +
  "más rápida a la más lenta. El eje está en milisegundos respecto al promedio porque sobre el tiempo " +
  "absoluto (5 a 51 s) las barras no se verían. Casi todo cae dentro de 55 ms. Bloques P = 1 total " +
  "va de −207 a +125 ms: el mínimo son las rondas 1 y 6, las únicas sin pausa previa.");

diapositivaFigura(17, "Por qué el total no llega al ideal", "fig5_administracion.png",
  "Arrancar y cerrar MPI (lanzar procesos por SSH, MPI_Init, MPI_Finalize) cuesta casi lo mismo en " +
  "toda corrida, unos 0,5 a 0,6 s. El cómputo se divide entre P nodos; ese costo no. Por eso pesa más " +
  "al crecer P: en bloques pasa del 2,6 % del total con 1 nodo al 9,9 % con 5; en la cíclica del " +
  "1,0 % al 5,4 %. Pesa más en bloques porque su cómputo dura la mitad.");

diapositivaFigura(18, "Ley de Amdahl: T(P) = a + b / P", "fig4_amdahl.png",
  "Amdahl modela el tiempo como una parte fija que no se reparte más una parte que se divide entre " +
  "P. Ajustado por mínimos cuadrados sobre las 100 corridas de tiempo total: bloques a = 0,529 s y " +
  "b = 26,30 s; cíclica a = 0,614 s y b = 50,66 s, con R² de al menos 0,99995. La parte fija a " +
  "coincide con el costo de arrancar MPI. Si preguntan por el speedup máximo: el modelo da unos 51 " +
  "y 84, pero es una extrapolación muy lejos de los datos y supone que el arranque no crece con más " +
  "nodos; tómese como cota teórica.");

// 19 · Incidencias ------------------------------------------------------------
{
  const s = nueva(19, "Balance", "Incidencias del montaje y cómo se resolvieron",
    "Ningún problema afectó las mediciones, porque todos se detectaron y corrigieron antes del " +
    "benchmark. El del chequeo 3 es el más serio: una verificación que siempre pasa no verifica " +
    "nada. Todo está registrado en CHANGELOG.md y en el historial de Git.");
  const filas = [
    ["El portátil perdía internet al conectarse", "El DHCP de Pelican le daba ruta por defecto", "IP fija sin puerta de enlace"],
    ["El 4.º esclavo se habría quedado sin IP", "Concesión DHCP vieja ocupando 1 de 4 direcciones", "Liberar la concesión"],
    ["La USB era PelicanHPC v6, no v4.1", "Open MPI 5 en vez de 1.x", "Adaptar los scripts"],
    ["El turbo no se apagaba", "Máquinas AMD; el script solo manejaba Intel", "Soporte para AMD"],
    ["Afinidad distinta según P", "Regla por defecto de Open MPI 5", "--bind-to core explícito"],
    ["La línea base fallaba en el maestro", "Open MPI 5 rechaza -host con su IP", "Hostfile de una línea"],
    ["El chequeo 3 siempre pasaba", "Contaba su propio comando", "Buscar el nombre exacto del proceso"],
  ];
  const cab = { bold: true, color: C.tinta2, fontSize: 13, fill: { color: C.suave } };
  const rows = [[{ text: "Incidencia", options: cab }, { text: "Causa", options: cab },
    { text: "Solución", options: cab }]].concat(filas.map((f, i) => f.map((t, j) => ({ text: t,
    options: { fontSize: 13.5, bold: j === 0, color: i === 6 && j === 0 ? C.ciclica : C.tinta } }))));
  s.addTable(rows, { x: M, y: 1.65, w: W - 2 * M, colW: [4.4, 4.3, 3.43], fontFace: CUERPO,
    border: { type: "solid", pt: 0.75, color: C.linea }, rowH: 0.6, valign: "middle",
    margin: [0.05, 0.12, 0.05, 0.12] });
}

// 20 · Limitaciones -----------------------------------------------------------
{
  const s = nueva(20, "Balance", "Limitaciones",
    "Declararlas es parte del resultado. Ninguna invalida la comparación entre propuestas ni la " +
    "curva de speedup hasta 5 nodos.");
  const lim = [
    ["Tiempo por nodo dentro de la corrida", "Solo el maestro toma marcas de tiempo."],
    ["Solo hasta 5 nodos", "Más allá, cualquier afirmación es extrapolación."],
    ["Turbo apagado", "Los tiempos no se comparan con otra máquina; sí entre sí."],
    ["Arranque tras la pausa (Bloques P = 1)", "Sin él, el speedup total de bloques bajaría de 4,618 a ≈ 4,595."],
    ["Un solo modo de energía", "Se midió en performance; no se comparó con otros."],
    ["Memoria en canal simple", "Un módulo por máquina, igual en las 5: no las diferencia."],
  ];
  const cw = (W - 2 * M - 0.3) / 2;
  lim.forEach(([t, d], i) => {
    const x = M + (i % 2) * (cw + 0.3), y = 1.7 + Math.floor(i / 2) * 1.7;
    tarjeta(s, x, y, cw, 1.45);
    circulo(s, x + 0.25, y + 0.42, 0.6, C.tinta3, String(i + 1), C.blanco, 15);
    texto(s, t, { x: x + 1.1, y: y + 0.2, w: cw - 1.3, h: 0.5, fontFace: TIT, fontSize: 17, bold: true });
    texto(s, d, { x: x + 1.1, y: y + 0.72, w: cw - 1.3, h: 0.6, fontSize: 14, color: C.tinta2 });
  });
}

// 21 · Conclusiones -----------------------------------------------------------
{
  const s = pres.addSlide();
  s.background = { color: C.noche };
  texto(s, "21 · CONCLUSIONES", { x: M, y: 0.32, w: 9, h: 0.3, fontSize: 11, color: C.hielo, charSpacing: 1 });
  texto(s, "Qué muestran los datos", { x: M, y: 0.62, w: 12, h: 0.75, fontFace: TIT, fontSize: 30,
    bold: true, color: C.blanco, valign: "middle" });
  const st = [["4,99", "speedup de cómputo con 5 nodos, en las dos propuestas"],
    ["1,94×", "la cíclica tarda casi el doble con cualquier P"],
    ["~0,57 s", "costo fijo de arrancar MPI: limita el speedup total"]];
  const cw = (W - 2 * M) / 3;
  st.forEach(([v, l], i) => {
    const x = M + i * cw;
    texto(s, v, { x, y: 1.8, w: cw - 0.3, h: 1.1, fontFace: TIT, fontSize: 60, bold: true,
      color: i === 1 ? C.ciclica : "7FB2F0" });
    texto(s, l, { x, y: 2.95, w: cw - 0.5, h: 0.8, fontSize: 15, color: C.hielo });
  });
  const cc = [
    "El algoritmo escala casi al ideal: la parte serial del cómputo no se distingue de cero.",
    "Escalar bien no es ser eficiente: la cíclica escala igual de bien, pero parte del doble de trabajo. Bloques es la mejor en tiempo absoluto.",
    "Lo que separa el total del ideal es el costo fijo de desplegar el trabajo, como predice Amdahl.",
  ];
  cc.forEach((t, i) => {
    const y = 4.35 + i * 0.85;
    circulo(s, M, y + 0.02, 0.45, C.bloques, String(i + 1), C.blanco, 13);
    texto(s, t, { x: M + 0.7, y, w: 11.3, h: 0.75, fontSize: 16, color: C.blanco, valign: "middle" });
  });
  s.addNotes("Tres cifras: 4,99 de speedup de cómputo con 5 nodos en las dos propuestas; 1,94 veces " +
    "más lenta la cíclica con cualquier P, porque hace el doble de trabajo; y unos 0,57 s de costo " +
    "fijo de arrancar MPI, que es lo que separa el speedup total del ideal, como predice Amdahl.");
}

// 22 · Preguntas --------------------------------------------------------------
{
  const s = pres.addSlide();
  s.background = { color: C.noche };
  texto(s, "Preguntas", { x: M + 0.1, y: 2.3, w: 12, h: 1.3, fontFace: TIT, fontSize: 54,
    bold: true, color: C.blanco });
  texto(s, "Datos, scripts y figuras en el repositorio del proyecto: cada figura se regenera desde el CSV con un comando.",
    { x: M + 0.1, y: 3.8, w: 11, h: 0.9, fontSize: 18, color: C.hielo });
  for (let i = 0; i < 5; i++) {
    circulo(s, M + 0.1 + i * 0.95, 5.3, 0.65, i === 0 ? C.ciclica : C.bloques,
      i === 0 ? "M" : String(i), C.blanco, 16);
  }
  s.addNotes("Todos los datos, scripts y figuras están en el repositorio del proyecto; cada figura " +
    "se regenera desde el CSV con un comando.");
}

// A1-A4 · Anexos ----------------------------------------------------------------
function anexo(n, titulo, archivo, notas) {
  const s = nueva(n, "Anexo", titulo, notas);
  figura(s, archivo, { x: M, y: 1.55, w: W - 2 * M, h: 5.6 });
}
anexo("A1", "Las 100 corridas: tiempo de cómputo", "fig0b_corridas_computo.png",
  "Misma estructura que la diapositiva 11, con el tiempo de cómputo (M3 − M2).");
anexo("A2", "Eficiencia = speedup / P", "respaldo/eficiencia.png",
  "Qué fracción de lo ideal aporta cada nodo. En cómputo es de al menos 0,998 con cualquier P; en " +
  "tiempo total, con 5 nodos, 0,924 en bloques y 0,953 en la cíclica.");
anexo("A3", "El arranque de P = 1 después de la pausa entre rondas", "respaldo/arranque_por_ronda.png",
  "Cada ronda empieza con Bloques P = 1. Tras la pausa de 60 s entre rondas, arrancar MPI tarda de " +
  "0,70 a 0,81 s; en las rondas 1 y 6, que siguen al calentamiento sin pausa, de 0,49 a 0,52 s. El " +
  "resto de configuraciones: unos 0,57 s. Solo afecta al tiempo total de esa configuración. Causa " +
  "probable, no comprobada: arranque en frío de mpirun tras la pausa.");
{
  const s = nueva("A4", "Anexo", "¿Y si Tp se dividiera entre P?",
    "Si Tp se dividiera además entre P, el speedup saldría P veces mayor: con 5 nodos, 25, por encima " +
    "del máximo teórico P = 5. Dividir entre P corresponde si Tp fuera la suma de los tiempos de todos " +
    "los nodos, por ejemplo tiempo de CPU; aquí Tp es el tiempo de reloj de la corrida completa. " +
    "Pendiente de confirmar con el profesor.");
  const cab = { bold: true, color: C.tinta2, fill: { color: C.suave } };
  const datos = [["1", "26,153 s", "1,00", "1,0"], ["2", "13,079 s", "2,00", "4,0"],
    ["5", "5,236 s", "4,99", "25,0"]];
  const rows = [[{ text: "P", options: cab }, { text: "Tp medido (cómputo, Bloques)", options: cab },
    { text: "Ts / Tp", options: cab }, { text: "Ts / (Tp / P)", options: cab }]]
    .concat(datos.map((f) => f.map((t, j) => ({ text: t, options: { bold: j >= 2,
      color: j === 3 ? C.ciclica : (j === 2 ? C.bloques : C.tinta) } }))));
  s.addTable(rows, { x: M, y: 1.8, w: 7.4, colW: [0.9, 3.0, 1.6, 1.9], fontFace: CUERPO,
    fontSize: 16, border: { type: "solid", pt: 0.75, color: C.linea }, rowH: 0.62,
    valign: "middle", margin: [0.05, 0.15, 0.05, 0.15] });
  tarjeta(s, 8.5, 1.8, 4.25, 3.0);
  texto(s, [
    { text: "Con 5 nodos daría 25", options: { bold: true, breakLine: true, fontSize: 18 } },
    { text: "por encima del máximo teórico: con P procesadores, el speedup ideal es P.",
      options: { breakLine: true } },
    { text: " ", options: { breakLine: true, fontSize: 8 } },
    { text: "Dividir entre P sí corresponde si Tp fuera la suma de los tiempos de todos los nodos " +
      "(por ejemplo, tiempo de CPU). Aquí Tp es el tiempo de reloj de la corrida completa." },
  ], { x: 8.75, y: 2.05, w: 3.8, h: 2.6, fontSize: 14.5 });
  texto(s, "Pendiente de confirmar con el profesor.", { x: M, y: 4.6, w: 7.4, h: 0.4,
    fontSize: 14, italic: true, color: C.tinta2 });
}

pres.writeFile({ fileName: SALIDA }).then((f) => console.log("escrito", path.relative(RAIZ, f)));
