# `scan <path>` — auditoría de un servicio existente

Aplican todas las reglas de `SKILL.md`. Cambia el alcance: se audita el código completo, no un diff.
**No modifica código ni crea ramas.**

## 1. Punto de partida

Audita la rama principal actualizada, en un worktree para no tocar el trabajo del usuario:

```bash
git fetch origin && BASE=$(git symbolic-ref --short refs/remotes/origin/HEAD | sed 's#origin/##')
git -c core.autocrlf=false worktree add --detach "$TMP/scan" "origin/$BASE"
git -C "$TMP/scan" rev-parse --short HEAD      # va en el encabezado del reporte
```

Si el usuario pide auditar su copia de trabajo, hazlo ahí y dilo en el encabezado.

## 2. Evidencia

```bash
bash "$SKILL/scripts/toolchain.sh" "$TMP/scan" "$TMP/logs"
perl "$SKILL/scripts/sweep.pl" "$TMP/scan/<path>" > "$TMP/sweep.txt"
```

En un proyecto multi-módulo, corre el sweep por módulo.

## 3. Análisis

- Recorre `checks.md` completo. En un scan pesan más los problemas **repetidos**: cuenta los sitios.
- Agrupa por causa. Veinte `log.debug(objeto)` son un hallazgo con veinte sitios, no veinte hallazgos.
- Mapea los flujos críticos (dinero, mensajería, auth) y léelos enteros aunque el sweep no marque nada.
- Lista las funciones de esos flujos sin test.

## 4. Roadmap

Usa `report-template.md` sin las secciones propias del PR y agrega:

| Prioridad | Qué entra |
|---|---|
| **P0** | Exposición de datos de tarjeta o secretos, inyección, cruce de tenants, dinero mal calculado |
| **P1** | Pérdida de mensajes, bloqueo del event loop, fugas, errores ocultos, transacciones rotas |
| **P2** | Capas, N+1, timeouts, dependencias obsoletas |
| **P3** | Nombres, duplicación, modernización |

```text
Fase 1 · P0 · fix/<TICKET>-<slug>     ~{X} líneas · {n} archivos
  - ruta:línea   problema -> arreglo
  Depende de: nada
```

- Cada fase cabe en un PR: ≤400 líneas de producción, ≤10 archivos, un solo problema, tests incluidos.
  Si no cabe, divídela.
- No mezcles prioridades. Una fase P0 debe poder revisarse en diez minutos.
- Si un cambio habilita varios otros, va primero aunque su prioridad sea menor.
- Los cambios en flujos de dinero llevan antes un test que fije el comportamiento actual.
- Las cifras de líneas son estimaciones por lectura: dilo.
- **Diferido:** lo que requiere una decisión de negocio o depende de otro equipo, con su razón.

Un secreto expuesto en el historial de git no se arregla borrándolo: recomienda **rotarlo**, y avisa al
usuario de inmediato, sin esperar al reporte ni citar el valor.
