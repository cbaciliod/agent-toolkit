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

Hallazgos en texto, no en tabla: con rutas y frases largas GitHub aprieta las columnas y se lee mal.
Mismo estilo que `go-dev-technical`: etiqueta, archivo, problema y propuesta por separado, y la
verificación plegada. Numera de corrido y omite los niveles vacíos. Si algo impide fusionar (conflictos,
hilos abiertos, CI en rojo), va primero con ⛔.

Etiquetas: `[pci]` `[sql]` `[dinero]` `[reactivo]` `[tx]` `[mensajería]` `[concurrencia]` `[errores]`
`[capas]` `[jpa]` `[contrato]` `[config]` `[tests]` `[naming]` `[docs]`.

````markdown
## Revisión PR #{n} — {título}

{✅ **Sin bloqueadores** | ❌ **{n} bloqueadores** | ⚠️ **No verificado:** {razón}}. {Resumen en una frase.}

### {❌ Bloqueadores | 🔧 Debe corregirse | ❓ Consultas}

**1. `[etiqueta]` {título corto}**
📁 `{ruta/Archivo.java}:{línea}`

**Problema:** {qué pasa en ejecución y con qué entrada. Varios ejemplos, en lista.}

**Propuesta:** {cambio concreto, o la pregunta al autor}
```java
// solo si el código aclara más que la frase
```

---

### 💡 Opcionales

- [ ] **`{Archivo.java}:{línea}`** — `[etiqueta]` {problema}. {Propuesta}.

<details>
<summary>📊 Qué se verificó</summary>

- ✅ {tests y dónde corrieron}
- ✅ {x}/{y} líneas nuevas cubiertas
- ✅ {conflictos e hilos}
- ⚠️ No verificado: {qué y por qué}

</details>
````

Sin hallazgos, deja solo el veredicto y la verificación. Un ⚠️ que pueda cambiar el veredicto va
también arriba, no solo en la parte plegada. Fuera del bloque publicable, indica al usuario la acción
recomendada: `APPROVE`, `COMMENT` o `REQUEST_CHANGES`.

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
