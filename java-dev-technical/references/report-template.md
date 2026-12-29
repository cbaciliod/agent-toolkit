# Plantillas del reporte de `review`

Léelas al escribir el reporte, no antes. Hay dos formatos:

| Formato | Cuándo |
|---|---|
| **Corto** (por defecto) | Lo que se muestra al usuario y se publica en el PR |
| **Completo** | Si el usuario lo pide, o si hay bloqueadores que necesitan explicación y código |

Si se pidió otro idioma, traduce etiquetas y texto; el código, las rutas y los iconos no cambian.
Escribe para quien va a corregir: qué pasa en ejecución y cómo se arregla, sin jerga del skill.

## Niveles

| Nivel | Significado | ¿Frena el merge? |
|---|---|---|
| ❌ Bloqueador | Expone datos, afecta dinero, pierde mensajes, rompe un contrato o no compila | Sí |
| 🔧 Debe corregirse | Falla en un caso realista pero acotado | Sí, hasta corregirlo |
| ❓ Consulta | No se puede confirmar solo leyendo el código | Hasta que respondan |
| 💡 Opcional | Mejora menor | No |

## Formato corto

Una fila por hallazgo, ordenadas por nivel. El hallazgo dice qué falla y con qué entrada; la propuesta,
el cambio exacto. Si algo impide fusionar (conflictos, hilos abiertos, CI en rojo), va antes de la
tabla con ⛔. Lo que no se pudo comprobar se dice en "No verificado"; si no hay nada, omite esa línea.

````markdown
## Revisión PR #{n}

**Veredicto:** {✅ Sin bloqueadores | ❌ {n} bloqueadores | ⚠️ No verificado: {razón}}{, con {n} consultas antes de aprobar}

| # | Nivel | Dónde | Hallazgo | Propuesta |
|---|---|---|---|---|
| 1 | {nivel} | `{Archivo}:{línea}` | {qué falla y con qué entrada} | {cambio exacto} |

**Verificado:** {tests y dónde corrieron} · {x}/{y} líneas nuevas cubiertas · {conflictos e hilos}
**No verificado:** {qué y por qué}
````

Sin hallazgos, cambia la tabla por "Sin hallazgos" y conserva la línea de verificado.
Fuera del bloque publicable, indica al usuario la acción recomendada: `APPROVE`, `COMMENT` o
`REQUEST_CHANGES`.

## Formato completo

Omite las secciones vacías, salvo la de verificación.

````markdown
## Revisión PR #{n} — {título}

**{archivos} archivos** · **+{prod} prod / +{test} test** · Riesgo **{alto|medio|bajo}** · Spring Boot {v} / Java {v} · {WebFlux|MVC}

{Solo si hay algo que impide fusionar:}
> ⛔ **El PR no puede fusionarse todavía**
> - Conflictos con `{base}`: {archivos}
> - Hilos sin resolver: {n} (CodeRabbit {a}, personas {b})
> - CI: {check} en rojo — {primera línea real del error}

**Veredicto:** {✅ Aprobado | ❌ {n} bloqueadores | ⚠️ No verificado: {razón}} — {una frase}

### ❌ Bloqueadores

**1. {qué se rompe, en una línea}** — `{ruta}:{línea}`

{Con qué entrada o estado falla y qué ve el cliente o el negocio.}

```java
// propuesta
```

### 🔧 Debe corregirse

- [ ] `{ruta}:{línea}` — {problema y consecuencia}. **Propuesta:** {cambio exacto}

### 🎯 Alcance

{Falta, sobra o está mal respecto al ticket. O "sin spec disponible".}

### ❓ Preguntas al autor

- `{ruta}:{línea}` — {lo que no se pudo confirmar leyendo el código}

<details><summary>💡 Opcionales ({n})</summary>

- `{ruta}:{línea}` — {sugerencia}
</details>

<details><summary>📊 Qué se verificó</summary>

| Verificación | Estado | Evidencia |
|---|:--:|---|
| Compila | | JDK usado, o "por CI" |
| Tests | | |
| Cobertura de líneas nuevas (mínimo 70 %) | | {x}/{y}; líneas sin cubrir |
| Checkstyle / SpotBugs | | |
| Fusionable, hilos y CI | | |
| Tamaño y título (NKH1) | | |
| 1 Seguridad y PCI | | |
| 2 SQL | | |
| 3 Dinero | | |
| 4 Reactivo | | |
| 5 Transacciones | | |
| 6 Mensajería | | |
| 7 Concurrencia | | |
| 8 Errores y recursos | | |
| 9 Capas y diseño | | |
| 10 JPA | | |
| 11 Dependencias y configuración | | |
| 12 Tests | | |

Estados: ✅ revisado y limpio · ❌ con hallazgos · ⚠️ no verificado (con razón) · N/A (con razón)
</details>

{Preexistente, no lo introduce este PR: una línea por punto, si importa.}

**Acción recomendada en GitHub:** {APPROVE | COMMENT | REQUEST_CHANGES}
````

## Antes de entregarlo

- Ninguna fila sin evidencia. Lo que no se ejecutó es ⚠️, nunca ✅.
- No hay ✅ Aprobado si el bloque ⛔ está presente.
- Relee cada `ruta:línea` contra la cabeza del PR.
- Ningún dato de tarjeta, cuenta, credencial o llave en el texto, incluidos los fragmentos de código.
