# Checks de Java Spring Boot

El número coincide con el que imprime `scripts/sweep.pl`. Los checks 1 a 8 pueden ser bloqueadores;
del 9 al 13 son "debe corregirse" o nit salvo que se indique.

## 1. Seguridad y PCI (bloqueador)

**Logs.** El caso más común no es `log.info(pan)`, sino registrar el **objeto completo**:

```java
log.debug("request {}", transactionRequest);          // toString() de Lombok imprime todos los campos
log.debug("message: {}", gson.toJson(event));         // el JSON ignora cualquier @ToString.Exclude
```

- Abre la clase registrada y sus objetos anidados. Si llevan PAN, cuenta, CVV, PIN, vencimiento o
  track, es bloqueador aunque sea `debug`: el nivel se cambia por variable de entorno.
- `@ToString.Exclude` protege `toString()`, no la serialización JSON.
- Arreglo: registrar identificadores (`trackingId`, `correlationId`) o un valor enmascarado.
- También cuentan los mensajes de excepción, las métricas y los atributos de span.
- El CVV nunca se guarda ni se cachea, ni siquiera de forma temporal.

**Secretos.** Un literal en código o yml, y también el valor por defecto `${ENV_CLAVE:valorReal}`.
Un default obvio de desarrollo local es "debe corregirse": si falta la variable en producción, el
servicio arranca con él en vez de fallar. Lo correcto es `${ENV_CLAVE}` sin default.

**Entrada y web**

- `@RequestBody` sin `@Valid`, o un objeto anidado sin `@Valid`: sus restricciones no se ejecutan.
- `permitAll`, CSRF desactivado con sesión por cookie, u orígenes CORS `*` con credenciales.
- Actuator con `include: '*'`: `env`, `heapdump` o `loggers` accesibles exponen datos o permiten
  subir el nivel de log. Comprueba si está en un puerto interno y, desde Spring Boot 3.5, que nadie
  haya vuelto a habilitar `heapdump` (viene sin acceso por defecto).
- Respuestas de error con stack trace, SQL o nombres internos.

**Multi-tenant.** Toda consulta, clave de caché y mensaje lleva el tenant. Usar un tenant por defecto
cuando falta en la sesión puede cruzar datos entre clientes: exige que la ausencia sea un error.

**Cripto y deserialización.** MD5/SHA-1/DES, `AES` sin modo (equivale a ECB), `Random` para tokens,
TLS que acepta cualquier certificado, `ObjectInputStream`, tipado por defecto de Jackson, y parsers
XML sin deshabilitar DTD.

## 2. SQL (bloqueador si entra dato externo)

- Concatenar o formatear un **valor variable** en SQL. Unir constantes (`SELECT + FROM + WHERE`) es
  una expresión constante y es válido: no lo reportes.
- `Sort` o nombres de columna que vienen del cliente en consultas nativas: exige una lista permitida.
- `:param` en vez de concatenar no arregla un nombre de tabla o columna; también requiere lista.
- `update`/`delete` sin `where`, o sin filtro de tenant.
- Los cambios de esquema deben ser compatibles con la versión anterior, porque ambas conviven durante
  el despliegue.

## 3. Dinero (bloqueador)

- `double`/`float` en montos, comisiones o tasas; `new BigDecimal(double)`; `doubleValue()` a mitad de
  un cálculo.
- **Quitar el separador decimal en vez de convertir**: `amount.replace(".", "")` convierte `"1.0"` en
  `10` y `"1.00"` en `100`. La conversión correcta es con `BigDecimal` y `setScale`:

```java
new BigDecimal(amount).setScale(currencyDecimals, RoundingMode.UNNECESSARY).unscaledValue()
```

- `UNNECESSARY` lanza si sobran decimales: es lo deseado, siempre que la validación previa devuelva el
  error de negocio correcto.
- Asumir 2 decimales: CLP y PYG usan 0. Los decimales dependen de la moneda.
- `divide` sin redondeo lanza `ArithmeticException` con decimales periódicos.
- `BigDecimal.equals` distingue `1.0` de `1.00`: usa `compareTo`.
- Campos de ancho fijo (ISO 8583): rechaza lo que no cabe; no lo trunques ni lo desbordes.
- Separadores de miles: `"1,2"` o `"1,,2"` deben rechazarse, no limpiarse.
- **Idempotencia:** una operación de dinero que se reintenta (cliente, `retry`, reentrega del broker)
  debe reconocer el duplicado.
- **Timeout no es rechazo.** Si se agota la espera, la operación pudo aplicarse: responder "rechazado"
  sin reversa ni consulta de estado descuadra saldos.

Pide tests con `"1"`, `"1.0"`, `"1.00"`, `"0"`, el máximo, el máximo + 1 y un valor malformado.

## 4. Código reactivo (bloqueador en WebFlux)

- **Bloquear el event loop:** `.block()`, `Thread.sleep`, `RestTemplate`, JDBC/JPA fuera de
  `boundedElastic`. Unas pocas peticiones lentas congelan todo el servicio.
- **`Mono.just(repo.find(id))` ejecuta la consulta al ensamblar**, en el hilo que llama, aunque después
  lleve `subscribeOn`. Lo correcto:

```java
Mono.fromCallable(() -> repository.find(id)).subscribeOn(Schedulers.boundedElastic())
```

- `switchIfEmpty(metodo())` invoca `metodo()` siempre. Si tiene efectos fuera del `Mono` que devuelve,
  usa `Mono.defer`. Con `Mono.error(new X())` solo cuesta crear la excepción: es nit.
- `.subscribe()` dentro de un operador: se pierden errores, contexto y cancelación.
- `fromCallable` que devuelve `null` termina vacío: ¿hay un `switchIfEmpty`?
- **Contexto:** `ThreadContext`, `MDC` y `ThreadLocal` no viajan entre hilos por sí solos. Un valor
  puesto y no limpiado aparece en la petición de **otro cliente**. Exige el `Context` de Reactor o
  propagación configurada, sobre todo para el tenant. Lo mismo vale para `Span.current()`.
- **Timeout en toda llamada externa**, y menor que el del cliente que nos llama.
- `retry` sobre una operación no idempotente; `retry` sin límite ni espera.
- `onErrorResume`/`onErrorComplete` que ocultan el fallo sin log ni código de error.
- `flatMap` sobre una lista grande sin límite de concurrencia: usa `flatMap(f, n)`.
- Recursos por petición (mapas, sinks): deben limpiarse en `doFinally`, que cubre éxito, error y
  cancelación. `doOnSuccess` no cubre los otros dos.

## 5. Transacciones (bloqueador si afecta dinero)

- `@Transactional` llamado desde la misma clase (`this.metodo()`) o sobre un método privado no abre
  transacción.
- Por defecto una excepción **checked no hace rollback**; tampoco una capturada dentro del método.
- `@Transactional` con JPA/JDBC en un método que devuelve `Mono`: la transacción se cierra al devolver
  el `Mono`, antes de que se ejecute. Debe envolver el trabajo bloqueante dentro de `fromCallable`,
  por ejemplo en otro bean o con `TransactionTemplate`.
- Llamada HTTP dentro de la transacción: retiene la conexión y agota el pool si el externo se cuelga.
- **Doble escritura:** guardar en BD y publicar al broker en pasos separados. Si el segundo falla, queda
  inconsistente. Propón outbox, o publicar después del commit con recuperación explícita.
- `@Modifying` sin limpiar el contexto de persistencia puede devolver entidades desactualizadas.

## 6. Mensajería RabbitMQ (bloqueador)

- **Nombres:** exchange, cola, routing key y tipo de evento deben coincidir con la contraparte. Un error
  aquí publica sin fallar y no llega a nadie. Busca el nombre en el otro servicio; si no tienes acceso,
  `⚠️ NO VERIFICADO`.
- **Ack automático** (`automaticAck = true`, `AcknowledgeMode.NONE`): si el proceso cae a mitad, el
  mensaje se pierde. Puede ser una decisión válida, por ejemplo una respuesta cuya espera ya venció:
  busca la justificación antes de reportar.
- **Reentrega infinita:** con Spring AMQP, una excepción reencola por defecto. Un mensaje malformado
  entra en bucle. Debe haber DLQ, reintentos limitados o `AmqpRejectAndDontRequeueException`.
- **Consumidor idempotente:** todo mensaje puede llegar dos veces.
- **Petición y respuesta por correlación:** registra el `correlationId` **antes** de publicar. Si se
  registra después, una respuesta rápida llega primero y se descarta.
- Correlación en memoria con varias réplicas: la respuesta debe volver a la misma instancia.
- Tamaño de los mapas en vuelo: sin limpieza en timeout y error, es una fuga de memoria.
- Cambio de la clase del mensaje: ¿la versión anterior del consumidor puede leerlo?

## 7. Concurrencia (bloqueador)

- Un campo mutable en un `@Service`, `@Component` o `@RestController` es compartido por todas las
  peticiones: mezcla datos entre clientes.
- `HashMap`/`ArrayList` compartidos; `SimpleDateFormat` estático (usa `DateTimeFormatter`).
- Comprobar y luego actuar (`containsKey` + `put`): usa `computeIfAbsent` o `putIfAbsent`.
- `ConcurrentHashMap` sin límite ni expiración usado como caché.
- `CompletableFuture.supplyAsync` sin executor, o `parallelStream` con E/S: compiten por el pool común.
- `ExecutorService` creado por petición o nunca cerrado.
- `@Async` con autoinvocación (no es asíncrono) o que devuelve `void` (la excepción solo va al log).
- `@Scheduled` con varias réplicas: corre en todas. ¿Necesita bloqueo distribuido?

## 8. Errores y recursos (bloqueador si oculta un fallo)

- **Se pierde la causa:** `throw new X(e.getMessage())`. Pasa `e` como causa.
- `log.error("...", e.getMessage())` no deja stack trace: el `Throwable` va como último argumento.
  Antes confirma que el mensaje no contenga datos sensibles.
- `catch (Exception e)` que sigue como si nada, o devuelve `null` o un valor de éxito.
- `InterruptedException` capturada sin `Thread.currentThread().interrupt()`.
- `Optional.get()` sin comprobar; `Boolean` o número nulo que se desempaqueta en un `if`.
- `finally` con `return`: oculta la excepción.
- Streams, conexiones, `Files.lines` fuera de `try-with-resources`.
- **Fail-closed:** si falla una validación, un antifraude o la carga de configuración, no se aprueba.

## 9. Capas y diseño

| Capa | Hace | No hace |
|---|---|---|
| `controllers` | HTTP, validación de forma, mapeo a respuesta | Reglas de negocio, acceso a BD |
| `services` | Reglas de negocio, orquestación | Conocer `ServerWebExchange` o `ResponseEntity` |
| `repositories` | Consultas y mapeo de filas | Decidir códigos de negocio |
| `events` | Traducir mensajes desde y hacia el servicio | Reglas de negocio |

- Una entidad JPA devuelta por un controller acopla el contrato a la tabla y puede exponer columnas.
- Inyección por constructor con campos `final`. `@Autowired` en campo solo en tests.
- `new ObjectMapper()` / `new Gson()` ignoran la configuración del contexto (fechas, módulos).
- Los pares `contracts/IAlgo` + `implementations/Algo` son convención de varios repos: no los reportes.
- **Duplicación:** repórtala solo con el conteo de sitios, evidencia de que cambian por la misma razón y
  el dueño propuesto. Si no, tolérala: una mala abstracción cuesta más.
- Lógica repetida que ya existe en una librería interna: cítala. Si la librería tiene el bug, dilo.

**Nombres.** Propón siempre el reemplazo exacto. Reporta nombres que **mienten** (un `getX` que escribe,
un `isValid` que lanza) antes que los feos. `Data`, `Info`, `Manager` o `process` son nit.

## 10. JPA y consultas

- **N+1:** una relación LAZY recorrida en un bucle o en un mapper. Usa proyección, `join fetch` o
  `@EntityGraph`.
- `join fetch` de colección con paginación: Hibernate pagina en memoria.
- `findAll()` sin límite; `limit` del cliente sin máximo; página que puede quedar en `-1`.
- `(:p is null or col = :p)` impide usar índices en tablas grandes: pide el plan de ejecución.
- `@Data` en `@Entity`: `equals`/`hashCode` y `toString` recorren relaciones LAZY.
- `ddl-auto` distinto de `none` o `validate` fuera de tests es **bloqueador**.
- Un índice o columna nuevos deben tener su script de BD. Sin él, `⚠️ NO VERIFICADO`.

## 11. Dependencias, configuración y versión

- `SNAPSHOT` en una versión que va a producción: el binario cambia sin que cambie el código.
- Dependencia nueva: ¿hace falta?, ¿versión fija?, ¿tiene CVE? Mira el resultado del escaneo del CI.
- Con Spring Boot 3 o superior, `javax.validation`, `persistence`, `servlet` y `annotation` pasan a
  `jakarta`. `javax.sql`, `javax.crypto` y `javax.net` siguen igual.
- En un servicio WebFlux, una librería que arrastra `spring-boot-starter-web` cambia el servidor.
- Propiedad `${ENV_X}` nueva sin default: ¿está en los valores de despliegue de **todos** los ambientes?
  Si falta, el pod no arranca. Es bloqueador si se confirma.
- `allow-bean-definition-overriding: true` fuera de tests oculta un conflicto de beans.
- Subida de versión en `pom.xml` y entrada en `CHANGELOG.md`, si el repo lo hace en sus últimos PRs.

## 12. Tests

- **`StepVerifier` sin `.verifyComplete()`, `.verify()` o `.expectError(...).verify()` no ejecuta nada**
  y siempre pasa. Es el primer sitio donde mirar.
- Llamar a un método que devuelve `Mono` sin suscribirse: tampoco prueba nada.
- ¿El test **fallaría sin el cambio**? En un bugfix, pide el test que reproduce el bug.
- Rutas de error: timeout, respuesta vacía, código de rechazo, mensaje malformado, mensaje duplicado.
- Mocks de lo que se quiere probar; `assertNotNull` como única aserción; `@Disabled` sin razón.
- `Thread.sleep` en tests: usa Awaitility o `StepVerifier.withVirtualTime`.
- Nombres en camelCase con el patrón `metodoWhenCondicionShouldResultado`, sin guiones bajos.
- `@MockBean` está obsoleto desde Spring Boot 3.4 a favor de `@MockitoBean`, y Spring Boot 4 lo elimina:
  nit en 3.4+, no lo pidas en versiones anteriores.
- Datos de tarjeta en fixtures: solo de prueba y enmascarados. Si parecen reales, **detente y avisa**.

Un método público nuevo sin ningún test es "debe corregirse"; si decide o mueve dinero, bloqueador.

## 13. Legibilidad (nit)

- Comentarios en inglés, cortos y explicando el porqué. El banner legal existente no se toca.
- `@SuppressWarnings` o `NOSONAR` nuevo sin explicar la razón.
- `TODO` sin ticket; código comentado.
- Modernización solo si la versión de Java lo permite: `switch` con patrones, `record`, `toList()`.
- Lo que ya marcan Sonar, Checkstyle o CodeRabbit no se repite.
