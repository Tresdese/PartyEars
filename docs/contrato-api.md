# PartyEars: contrato de API

Contrato entre los clientes Flutter y los servicios Django (T-04, RNF-09). Se basa en el SRS v1.4 y en la especificación de BD v1.0.

**Estado: borrador.** Lo marcado como `PENDIENTE` todavía no está decidido; el nombre entre paréntesis es quien lo cierra. Un cambio a este documento entra por PR a `staging` y lo revisan los tres.

| Sección | Responsable |
|---|---|
| 1. Convenciones, 7. WebSocket, 4.2 a 4.5 (unirse, permisos, anfitrión, expulsión), 5.2 y 5.3 (cola compartida y reproducción) | Darlington |
| 2. auth, 3. music, 5.1 (cola individual) | Axel |
| 4.1 (crear, salir, finalizar), 4.6 (chat), 6. streaming | Mariana |

---

## 1. Convenciones generales

### 1.1 Servicios y URL base

Cada servicio se despliega por separado. Detrás del proxy inverso (T-22) todos comparten host:

```
https://<host>/api/v1/<servicio>/...      REST
wss://<host>/ws/v1/<servicio>/...         WebSocket
```

En desarrollo, sin proxy, cada servicio se llama directo por su puerto:

| Servicio | Puerto | Ejemplo |
|---|---|---|
| auth | 8001 | `http://192.168.1.75:8001/api/v1/auth/login` |
| music | 8002 | |
| party | 8003 | |
| queue | 8004 | |
| streaming | 8005 | |
| logs | 8006 | Sin API para el cliente |

El cliente guarda la URL base de cada servicio en configuración (T-50), nunca fija en el código.

### 1.2 Formato

- JSON en UTF-8 (`Content-Type: application/json; charset=utf-8`).
- Nombres de campos en `snake_case` y en español, iguales a los de la BD cuando existe la columna.
- Identificadores: UUID en texto (`"3f1c..."`). Excepción: los mensajes de chat usan su ID numérico.
- Fechas: ISO 8601 en UTC con milisegundos y `Z`: `"2026-11-10T18:30:00.123Z"`. Nunca fechas sin zona.
- Duraciones y posiciones de audio: enteros en milisegundos (`duracion_ms`, `posicion_ms`).
- Un campo sin valor va como `null`, no se omite.

### 1.3 Autenticación

- `auth` emite un **token de acceso JWT** (RS256) y un **token de renovación** opaco.
- Toda operación protegida manda `Authorization: Bearer <token_acceso>`.
- Contenido del token de acceso:

```json
{ "sub": "<uuid del usuario>", "nombre_usuario": "darlington", "sid": "<uuid de la sesión>", "iat": 1794363600, "exp": 1794363900 }
```

- Los demás servicios validan la firma con la clave pública de `auth`, sin llamarlo.
- Sin token, con token inválido o vencido: `401 TOKEN_INVALIDO`. El cliente intenta una vez renovar (2.3) y, si falla, vuelve al inicio de sesión.

Decidido (T-04, RF-04): el token de acceso vive **5 minutos**. Al cerrar sesión, `auth` anota el `sid` como revocado en Redis durante 5 minutos, la vida máxima de un token. `music`, `party`, `queue` y `streaming` consultan esa lista en cada petición y en cada `autenticar` del WebSocket, y responden `401 TOKEN_INVALIDO` o cierran con `4001`. `auth` también avisa por el channel layer y los WebSocket abiertos con esa sesión se cierran con `4001` al instante. Redis en lugar de RabbitMQ: cada servicio corre en varias réplicas sin memoria compartida, así que la lista tenía que estar en Redis de todos modos. Si Redis no responde, los servicios aceptan el token: lo peor es que una sesión cerrada siga valiendo hasta su `exp`.

### 1.4 Errores

Toda respuesta de error tiene el mismo cuerpo:

```json
{
  "codigo": "PARTY_LLENA",
  "mensaje": "La party ya tiene 20 personas conectadas.",
  "detalles": null
}
```

- `codigo`: constante en mayúsculas; el cliente decide con él, nunca con el texto.
- `mensaje`: texto en español que se puede mostrar al usuario.
- `detalles`: `null` o un objeto. En errores de validación, un objeto con los campos que fallaron: `{"correo": ["Ya está registrado."]}`.

Códigos HTTP:

| HTTP | Uso | Códigos comunes |
|---|---|---|
| 400 | Datos inválidos | `DATOS_INVALIDOS` |
| 401 | Sin autenticación válida | `TOKEN_INVALIDO`, `CREDENCIALES_INVALIDAS` |
| 403 | Autenticado pero sin permiso | `SIN_PERMISO`, `NO_ES_ANFITRION`, `NO_ES_MIEMBRO`, `USUARIO_EXPULSADO`, `CUENTA_INACTIVA`, `VOZ_BLOQUEADA`, `VOZ_SILENCIADA` |
| 404 | No existe | `NO_ENCONTRADO`, `CODIGO_INVALIDO` |
| 409 | Choca con el estado actual | `VERSION_OBSOLETA`, `PARTY_LLENA`, `YA_EN_OTRA_PARTY`, `IDEMPOTENCIA_CONFLICTO`, `ELEMENTO_NO_ACTUAL`, `ELEMENTO_NO_PENDIENTE`, `REPRODUCCION_EN_CURSO`, `CANCION_EN_CURSO`, `COLA_VACIA`, `PARTICIPANTE_NO_CONECTADO`, `DUPLICADO`, `FUERA_DEL_CANAL` |
| 410 | Ya no está disponible | `PARTY_FINALIZADA`, `CODIGO_EXPIRADO`, `AUDIO_NO_DISPONIBLE` |
| 429 | Demasiadas peticiones desde la misma IP (login: 20 por minuto; registro: 20 por hora), con `Retry-After` en segundos | `DEMASIADOS_INTENTOS` |
| 503 | Un servicio del que depende no responde | `SERVICIO_NO_DISPONIBLE` |

Cada sección lista los códigos propios de sus operaciones.

### 1.5 Paginación

Listas con número de página (catálogo):

```
GET ...?pagina=1          (empieza en 1; 20 elementos por página, RF-03)
```

```json
{ "resultados": [ ... ], "pagina": 1, "total_paginas": 3, "total": 47 }
```

Listas que crecen mientras se leen (chat) usan cursor; ver 4.6.

### 1.6 Idempotencia (RF-23, RNF-06)

Toda operación que **modifica** estado de una party o de una cola lleva:

```
Idempotency-Key: <uuid generado por el cliente>
```

- El cliente genera una clave nueva por cada intención del usuario y **reutiliza la misma** al reintentar esa intención (por ejemplo, tras un corte de red).
- Misma clave y mismo contenido: el servidor devuelve el resultado ya confirmado sin repetir el efecto.
- Misma clave con contenido distinto: `409 IDEMPOTENCIA_CONFLICTO`.
- Falta la cabecera en una operación que la requiere: `400 DATOS_INVALIDOS`.

Corresponde a las tablas `operacion_confirmada` de `party` y `queue`. El registro, el login y el chat no la usan.

### 1.7 Versiones y operaciones obsoletas (RF-12, RF-23)

- La party y cada cola tienen un entero `version` que sube con cada cambio confirmado. Toda respuesta y todo evento que describe una party o una cola incluye su `version`.
- Las operaciones que dependen del estado que el usuario está viendo (reordenar, retirar, cambiar permisos) mandan `version_esperada`. La reproducción (5.3) usa `elemento_id` en su lugar.
- Si no coincide con la actual: `409 VERSION_OBSOLETA` con `"detalles": {"version_actual": 18}`. El cliente recarga el estado y **no reintenta solo** (RF-21).

---

## 2. auth (Axel)

### 2.1 `POST /api/v1/auth/registro` (RF-01)

Sin autenticación.

```json
{ "nombre_usuario": "darlington", "correo": "d@ejemplo.com", "contrasena": "minimo10caracteres", "confirmacion": "minimo10caracteres" }
```

`201`:

```json
{ "id": "uuid", "nombre_usuario": "darlington", "correo": "d@ejemplo.com", "creado_en": "2026-11-10T18:30:00.000Z" }
```

Errores: `400 DATOS_INVALIDOS` (campos vacíos, correo inválido, contraseña de menos de 10 caracteres, confirmación distinta; con `detalles` por campo), `409 DUPLICADO` (`detalles` indica si es `nombre_usuario` o `correo`).

### 2.2 `POST /api/v1/auth/login` (RF-02)

El SRS (CU-02) inicia sesión con correo y contraseña.

```json
{ "correo": "d@ejemplo.com", "contrasena": "..." }
```

`200`:

```json
{
  "token_acceso": "eyJ...",
  "token_renovacion": "opaco",
  "expira_en": "2026-11-10T18:35:00.000Z",
  "usuario": { "id": "uuid", "nombre_usuario": "darlington" }
}
```

Errores: `401 CREDENCIALES_INVALIDAS` (mismo código si el correo no existe o la contraseña es incorrecta, para no revelar qué correos están registrados), `403 CUENTA_INACTIVA`.

### 2.3 `POST /api/v1/auth/renovar`

```json
{ "token_renovacion": "opaco" }
```

`200`: mismo cuerpo que 2.2, con un token de renovación nuevo; el anterior queda revocado. Error: `401 TOKEN_INVALIDO`.

### 2.4 `POST /api/v1/auth/logout` (RF-04)

Autenticado.

```json
{ "token_renovacion": "opaco" }
```

`204`. Revoca la sesión en todos los servicios (1.3). El cliente, antes de llamar, detiene audio y voz y sale de la party (4.1.3).

### 2.5 `GET /api/v1/auth/usuarios?ids=uuid1,uuid2`

Autenticado. Devuelve nombres públicos para mostrar participantes y autores: `{"resultados": [{"id": "uuid", "nombre_usuario": "axel"}]}`. Nunca devuelve correos.

Decidido (T-04): `party` guarda una copia del `nombre_usuario` del token cuando alguien crea la party o se une (`miembro_party.nombre_usuario`). Así los miembros (4) y los autores del chat (4.6) llevan su nombre sin consultar a `auth`. Los nombres de usuario no se pueden cambiar (tampoco en 2.6), así que la copia no se desactualiza. Este endpoint queda para mostrar a quien no está en la party.

### 2.6 `GET` y `PATCH /api/v1/auth/perfil`

Autenticado. `GET` devuelve `{"id", "nombre_usuario", "correo", "creado_en"}` de quien llama.

`PATCH` cambia el correo, la contraseña o ambos. `contrasena_actual` es obligatoria siempre; los demás campos son opcionales. El nombre de usuario no cambia (2.5): si viene, se ignora.

```json
{ "contrasena_actual": "...", "correo": "nuevo@correo.mx",
  "contrasena_nueva": "minimo10car", "confirmacion": "minimo10car" }
```

`200` con el perfil actualizado. Errores: `400 DATOS_INVALIDOS` (mismas reglas que 2.1), `401 CREDENCIALES_INVALIDAS` (contraseña actual incorrecta), `409 DUPLICADO` (correo de otra cuenta), `429 DEMASIADOS_INTENTOS` (20 por hora por cuenta, 1.4).

Cambiar la contraseña cierra todas las demás sesiones de la cuenta (1.3) y conserva la actual.

### 2.7 Amigos e invitaciones a parties

Pedido del profesor (sin RF en el SRS todavía): invitar a una party sin pasar el código a mano. Todo es autenticado. Una amistad es una sola fila por par, sin importar quién la pidió.

| Operación | Respuesta |
|---|---|
| `GET /amigos` | `{"amigos": [...], "recibidas": [...], "enviadas": [...]}`; cada entrada es `{"amistad_id", "usuario": {"id", "nombre_usuario"}}` |
| `POST /amigos` `{"nombre_usuario"}` | 201 `{"amistad_id", "estado": "pendiente", "usuario"}`. Si la otra persona ya me había pedido, la acepta: 200 con `"estado": "aceptada"`. Errores: 404 `NO_ENCONTRADO`, 400 a mí mismo, 409 `SOLICITUD_EXISTENTE` o `YA_SON_AMIGOS` |
| `POST /amigos/{amistad_id}/aceptar` | 200. Solo el destinatario de una solicitud pendiente; si no, 404 |
| `DELETE /amigos/{amistad_id}` | 204. Rechaza, cancela o elimina; cualquiera de los dos |
| `POST /invitaciones` `{"para", "party_id", "codigo", "nombre_party"}` | 201 `{"id"}`. Solo a amigos aceptados (403 `NO_SON_AMIGOS`). Invitar otra vez a la misma party la reemplaza |
| `GET /invitaciones` | `{"resultados": [{"id", "de", "party_id", "codigo", "nombre_party", "creada_en"}]}`, solo las de las últimas 12 h |
| `DELETE /invitaciones/{id}` | 204. Solo quien la recibió |

`auth` no consulta a `party`: el código no se valida al invitar. Quien recibe la invitación entra con `POST /parties/unirse` (4.2), que sí lo valida. Las invitaciones llegan por consulta periódica del cliente cada 15 s, no por WebSocket ni notificaciones push.

---

## 3. music (Axel)

Los clientes consultan 3.1 y 3.2 por gRPC (`Catalogo.BuscarCanciones` y `Catalogo.ConsultarRecurso`, en `partyears-backend/apps/interno/catalogo.proto`), a través del mismo `https://<servidor>:8443`: los mismos datos, con el token en los metadatos `authorization` y el código de error en el trailer `codigo` (401 `UNAUTHENTICATED`, 404 `NOT_FOUND`). Las rutas REST siguen igual. El audio (3.3) se queda en HTTP porque el reproductor pide rangos.

### 3.1 `GET /api/v1/music/canciones?q=texto&pagina=1` (RF-03, RF-25)

Autenticado. Busca por fragmento de título o artista, sin distinguir mayúsculas. `q` vacío lista el catálogo. Sin coincidencias: `200` con `resultados` vacío (no es error).

```json
{
  "resultados": [
    {
      "id": "uuid",
      "titulo": "Canción",
      "duracion_ms": 215000,
      "artistas": [ { "id": "uuid", "nombre": "Artista" } ],
      "variantes": [
        { "recurso_audio_id": "uuid", "tipo": "original", "disponible": true },
        { "recurso_audio_id": "uuid", "tipo": "instrumental", "disponible": true }
      ]
    }
  ],
  "pagina": 1, "total_paginas": 3, "total": 47
}
```

- `artistas` va en el orden de los créditos.
- `variantes` solo trae los tipos que existen; si no hay instrumental, no aparece (RF-25).
- Las colas guardan el `recurso_audio_id`, no el `id` de la canción, para conservar la variante elegida.

### 3.2 `GET /api/v1/music/recursos/{recurso_audio_id}`

Metadatos de un recurso (para mostrar elementos de cola): `{"recurso_audio_id", "tipo", "disponible", "duracion_ms", "cancion": {id, titulo, duracion_ms, artistas}}`. El `duracion_ms` de primer nivel es el del recurso; puede no coincidir con el de la canción si es una variante (instrumental). `queue` lo usa para aceptar el fin de una canción (5.3).

### 3.3 `GET /api/v1/music/recursos/{recurso_audio_id}/audio` (RF-24, RES-05)

Autenticado. Entrega el archivo con soporte de rangos HTTP para adelantar y atrasar:

- Petición con `Range: bytes=0-` y respuesta `206 Partial Content` con `Content-Range`, `Accept-Ranges: bytes` y el `Content-Type` del recurso (`mime_type` en la BD).
- Errores: `404 NO_ENCONTRADO`; `410 AUDIO_NO_DISPONIBLE` si el recurso está marcado como no disponible o el archivo falta en el servidor.

El cliente manda el token en la cabecera `Authorization`. El reproductor elegido (`media_kit`, T-53) lo permite; está probado en Linux con un servidor que exige la cabecera y responde rangos. Nunca va el JWT en la URL, porque quedaría en los logs (RNF-05).

Limitación: el reproductor pide rangos nuevos al adelantar, con el token con el que se abrió la canción. Si el token vence a mitad de una canción, el siguiente salto falla hasta reabrirla con un token nuevo. Si en la prueba con tokens de 5 minutos eso molesta, la alternativa es la URL firmada de corta duración (`GET .../audio-url`).

---

## 4. party

Estado completo de una party, usado en varias respuestas:

```json
{
  "id": "uuid",
  "nombre": "Viernes",
  "codigo": "K7Q2ZP",
  "version": 12,
  "creada_en": "...",
  "finalizada_en": null,
  "anfitrion_id": "uuid",
  "cola_id": "uuid",
  "miembros": [
    {
      "usuario_id": "uuid",
      "nombre_usuario": "axel",
      "puede_aportar": true,
      "puede_modificar_cola": false,
      "estado": "habilitado",
      "conectado": true,
      "orden_ingreso": 3
    }
  ]
}
```

- `estado` del miembro: `habilitado` o `expulsado`.
- `nombre_usuario`: copia guardada al crear o unirse (ver 2.5). Es `null` solo en miembros que entraron antes de que existiera la copia y no han vuelto a entrar.
- `conectado`: tiene una participación abierta y su WebSocket no superó los 15 s sin comunicación.
- `orden_ingreso` define la sucesión (RF-22).
- `codigo` solo se incluye si quien consulta es el anfitrión; los demás reciben `null`.

### 4.1 Crear, salir y finalizar

#### 4.1.1 `POST /api/v1/party/parties` (RF-06, RF-07)

Requiere `Idempotency-Key`.

```json
{ "nombre": "Viernes", "recurso_audio_id_inicial": "uuid o null" }
```

`201`: estado completo de la party. El creador queda como anfitrión con ambos permisos. Si hay canción inicial, `party` publica el evento de creación y `queue` crea la cola compartida con esa solicitud pendiente; no inicia la reproducción.

Errores: `400 DATOS_INVALIDOS`, `409 YA_EN_OTRA_PARTY`.

`PENDIENTE (Mariana)`: vigencia del código (`invitacion_party.expira_en` es obligatoria y el SRS no la define). Propuesta: mientras la party esté activa, con `expira_en` = creación + 24 h y renovación al consultarlo el anfitrión.

#### 4.1.2 `GET /api/v1/party/parties/actual`

La party activa del usuario autenticado, o `204` si no está en ninguna. Lo usa el cliente al abrir la app para retomar.

#### 4.1.3 `POST /api/v1/party/parties/{party_id}/salir` (RF-19, RF-22)

Requiere `Idempotency-Key`. `204`. Cierra la participación del usuario (`motivo_salida` `voluntaria`) y lo avisa como `miembro.salida`. Si sale el anfitrión y hay candidatos, el servidor aplica la sucesión (RF-22): el cargo pasa al primero por `orden_ingreso` entre conectados y habilitados, que recibe ambos permisos, y se publican `anfitrion.cambio` (`sucesion`) y, si sus permisos cambiaron, `miembro.permisos`. Si no queda nadie conectado y habilitado, finaliza la party (RF-20) con `party.finalizada` (`sin_conectados`). Quien vuelve a unirse entra como oyente con un `orden_ingreso` nuevo; el anfitrión anterior no recupera el cargo.

El servidor cierra los WebSocket del usuario que salió con `4003` justo después de enviarle su `miembro.salida`.

#### 4.1.4 `POST /api/v1/party/parties/{party_id}/finalizar` (RF-20)

Requiere `Idempotency-Key`. Solo el anfitrión. `204`. Todos reciben `party.finalizada` (`anfitrion`) y el servidor cierra sus WebSocket con `4010` justo después de enviarlo. Las participaciones abiertas se cierran con `motivo_salida` `fin_party`. A partir de ahí, ingresar, consultar y cambiar la party responden `410 PARTY_FINALIZADA`; el código de invitación no se revoca, `unirse` responde `410` al comprobar la finalización.

Errores comunes de 4.1.3 y 4.1.4: `403 NO_ES_MIEMBRO`, `403 NO_ES_ANFITRION` (solo en finalizar), `404 NO_ENCONTRADO`, `410 PARTY_FINALIZADA`.

### 4.2 `POST /api/v1/party/parties/unirse` (RF-08, RF-36)

Requiere `Idempotency-Key`.

```json
{ "codigo": "K7Q2ZP" }
```

`200`: estado completo de la party. Entra como oyente (sin permisos), salvo reconexión dentro de los 60 s, que conserva los permisos vigentes (RF-21). En ese caso los miembros reciben `miembro.reconectado` en lugar de `miembro.ingreso`.

Errores: `404 CODIGO_INVALIDO`, `410 CODIGO_EXPIRADO`, `410 PARTY_FINALIZADA`, `403 USUARIO_EXPULSADO`, `409 PARTY_LLENA`, `409 YA_EN_OTRA_PARTY`.

### 4.3 `GET /api/v1/party/parties/{party_id}` (RF-09)

Estado completo. Solo miembros: habilitado y con participación abierta, igual que en 7.2. Es la instantánea que el cliente pide al conectar o reconectar el WebSocket (7.5); `queue` también la usa para validar permisos (5.2). Errores: `403 NO_ES_MIEMBRO`, `404 NO_ENCONTRADO`, `410 PARTY_FINALIZADA`.

### 4.4 `PUT /api/v1/party/parties/{party_id}/miembros/{usuario_id}/permisos` (RF-17, RF-18)

Requiere `Idempotency-Key`. Solo el anfitrión.

```json
{ "puede_aportar": true, "puede_modificar_cola": false, "version_esperada": 12 }
```

`200`: `{"miembro": <miembro, formato de 4>, "version": 13}`. Las cuatro combinaciones son válidas. Los miembros conectados reciben `miembro.permisos` (7.6). No se pueden cambiar los permisos del propio anfitrión: `400 DATOS_INVALIDOS`.

El cambio aplica en la siguiente operación aunque el cliente del miembro no se haya actualizado: `queue` consulta los permisos a `party` en cada operación (5.2).

Dar un permiso exige que el participante esté conectado: si no, `409 PARTICIPANTE_NO_CONECTADO` (CU-13, FA-4.1). Quitarlo no lo exige, para que el anfitrión pueda retirar permisos a quien se desconectó (CU-14, FA-5.1).

Errores: `403 NO_ES_ANFITRION`, `404 NO_ENCONTRADO`, `409 VERSION_OBSOLETA`, `409 PARTICIPANTE_NO_CONECTADO`, `410 PARTY_FINALIZADA`.

### 4.5 Anfitrión y expulsión (RF-30, RF-31)

Todas requieren `Idempotency-Key`, solo las ejecuta el anfitrión y devuelven `204`.

| Operación | Endpoint | Cuerpo |
|---|---|---|
| Transferir el cargo | `POST .../parties/{party_id}/anfitrion` | `{"usuario_id": "uuid", "version_esperada": 12}` |
| Expulsar | `POST .../parties/{party_id}/miembros/{usuario_id}/expulsar` | `{"version_esperada": 12}` |
| Rehabilitar | `POST .../parties/{party_id}/miembros/{usuario_id}/rehabilitar` | `{"version_esperada": 12}` |

- Transferir: el destinatario debe estar conectado y habilitado; si no, `409 DESTINATARIO_NO_ELEGIBLE`. Publica `anfitrion.cambio` (`manual`) y, si el nuevo anfitrión no tenía ambos permisos, `miembro.permisos` con los dos en `true`. El anterior conserva sus permisos de aportar y modificar la cola, pero pierde lo exclusivo del cargo: controlar la reproducción, cambiar permisos, expulsar, transferir y finalizar. Errores: `400 DATOS_INVALIDOS` (falta `usuario_id` o `version_esperada`, o se elige a sí mismo), `403 NO_ES_ANFITRION`, `404 NO_ENCONTRADO`, `409 VERSION_OBSOLETA`, `410 PARTY_FINALIZADA`.
- Expulsar cierra su participación y su voz e impide que vuelva a entrar. Rehabilitar le permite entrar otra vez como oyente, sin conectarlo.
- Expulsar publica `miembro.expulsado` y, si estaba conectado, `miembro.salida` (`expulsion`), en ese orden. El servidor cierra el WebSocket del expulsado con `4003` justo después de enviarle su `miembro.expulsado`. Sus permisos quedan en `false`. Si era el último conectado, la party finaliza (`sin_conectados`).
- Rehabilitar publica `miembro.rehabilitado`. Expulsar a quien ya está expulsado, o rehabilitar a quien ya está habilitado, responde `204` sin cambiar la versión.
- Errores de expulsar y rehabilitar: `400 DATOS_INVALIDOS` (falta `version_esperada` o el anfitrión se elige a sí mismo), `403 NO_ES_ANFITRION`, `404 NO_ENCONTRADO`, `409 VERSION_OBSOLETA`, `410 PARTY_FINALIZADA`.

### 4.6 Chat (Mariana, RF-26)

Solo miembros habilitados y conectados. No usa `Idempotency-Key`.

#### `GET /api/v1/party/parties/{party_id}/mensajes?antes_de=<id>&limite=50`

Mensajes del más nuevo al más viejo. Sin `antes_de`, los más recientes. `limite` máximo 100.

```json
{
  "resultados": [ { "id": 812, "autor_id": "uuid", "nombre_usuario": "mariana", "contenido": "hola", "creado_en": "..." } ],
  "hay_mas": true
}
```

#### `POST /api/v1/party/parties/{party_id}/mensajes`

```json
{ "contenido": "hola" }
```

`201`: el mensaje creado. Todos los miembros lo reciben como `chat.mensaje` (7.6). Errores: `400 DATOS_INVALIDOS` (vacío o más de 4096 bytes), `403 NO_ES_MIEMBRO`, `410 PARTY_FINALIZADA`.

---

## 5. queue

Elemento de cola, usado en varias respuestas:

```json
{
  "id": "uuid",
  "recurso_audio_id": "uuid",
  "agregado_por": "uuid",
  "orden": 4,
  "estado": "pendiente",
  "agregado_en": "..."
}
```

`estado`: `pendiente`, `reproduciendo`, `pausada`, `reproducida`, `omitida`, `retirada`. El cliente pide los metadatos del recurso a `music` (3.2).

Estado de una cola:

```json
{
  "id": "uuid",
  "modalidad": "individual",
  "version": 31,
  "actual": { "elemento": "...", "reproduccion": "ver 5.3" },
  "pendientes": [ "elementos en orden" ]
}
```

`modalidad` es `individual` o `compartida` y se deriva del propietario; no se guarda. El historial no se devuelve al cliente.

### 5.1 Cola individual (Axel, RF-05)

La crea el servidor la primera vez que se consulta. Se conserva al cerrar sesión. Las rutas son las mismas que las de 5.2 cambiando `parties/{party_id}/cola` por `mi-cola`:

| Operación | Endpoint |
|---|---|
| Consultar | `GET /api/v1/queue/mi-cola` |
| Agregar | `POST /api/v1/queue/mi-cola/elementos` |
| Reordenar | `PATCH /api/v1/queue/mi-cola/elementos/{elemento_id}` |
| Retirar | `DELETE /api/v1/queue/mi-cola/elementos/{elemento_id}` |
| Reproducción | `POST /api/v1/queue/mi-cola/reproduccion` |
| Fin de canción | `POST /api/v1/queue/mi-cola/elementos/{elemento_id}/terminada` |

Diferencias con la compartida: solo la usa su dueño, no hay permisos, no hay WebSocket (la respuesta de cada operación trae el estado nuevo) y la reproducción la controla el propio usuario.

- La cola se identifica por el `sub` del token: no hay forma de pedir la cola de otro usuario. Un `elemento_id` de otra cola responde `404 NO_ENCONTRADO`.
- `referencia_en` es el instante de la operación, sin el adelanto de 1.5 s de la party: no hay otros clientes que esperar.
- Las operaciones requieren `Idempotency-Key` igual que en 5.2, pero no generan registros en `logs` (RF-34 rastrea operaciones de parties).
- `iniciar` con la cola sin pendientes: `409 COLA_VACIA`. Errores de reordenar y retirar: los mismos de 5.2 salvo `403`.

### 5.2 Cola compartida (Darlington)

Solo miembros. Agregar requiere ser anfitrión o tener `puede_aportar`; reordenar, retirar y saltar requieren ser anfitrión o tener `puede_modificar_cola` (RF-11 a RF-13, RF-15). Todas las operaciones de cambio requieren `Idempotency-Key` y responden con el estado de la cola; los demás miembros reciben `cola.actualizada`.

`queue` conoce miembros, permisos y anfitrión por los eventos que publica `party` (RabbitMQ `party.eventos`); no llama a `party` en cada operación.

`PENDIENTE (Darlington, después del MVP)`: `party` ya publica su outbox en `party.eventos` (`manage.py publicar_eventos`), pero `queue` todavía no tiene el consumidor ni la copia local de miembros y permisos. Mientras no exista, `queue` consulta 4.3 con el token del usuario en cada operación, por gRPC (`Party.ConsultarParty`, ver 8). Mientras tanto, si `party` no responde, la cola compartida responde `503 SERVICIO_NO_DISPONIBLE`, y los errores de 4.3 (`403 NO_ES_MIEMBRO`, `404 NO_ENCONTRADO`, `410 PARTY_FINALIZADA`) llegan tal cual al cliente.

La cola de una party se crea la primera vez que se consulta o se modifica.

#### `GET /api/v1/queue/parties/{party_id}/cola`

Estado de la cola compartida.

#### `POST /api/v1/queue/parties/{party_id}/cola/elementos` (RF-11)

```json
{ "recurso_audio_id": "uuid" }
```

`201` con el estado de la cola. Se agrega al final. No inicia la reproducción aunque la cola esté vacía. La misma canción puede estar varias veces. `queue` comprueba el recurso con `music` (3.2, por gRPC: `Music.ConsultarRecurso`, ver 8): si no existe o está marcado como no disponible, `410 AUDIO_NO_DISPONIBLE`; si `music` no responde, `503 SERVICIO_NO_DISPONIBLE`. Un reintento de un agregado ya confirmado no vuelve a consultar `music`. Errores: `403 SIN_PERMISO`, `410 AUDIO_NO_DISPONIBLE`, `410 PARTY_FINALIZADA`, `503 SERVICIO_NO_DISPONIBLE`.

#### `PATCH /api/v1/queue/parties/{party_id}/cola/elementos/{elemento_id}` (RF-12)

```json
{ "nueva_posicion": 1, "version_esperada": 31 }
```

`nueva_posicion` cuenta desde 1 dentro de los pendientes; fuera de rango da `400 DATOS_INVALIDOS`. Solo se mueven pendientes; mover el actual o el historial da `409 ELEMENTO_NO_PENDIENTE`. Errores: `403 SIN_PERMISO`, `404 NO_ENCONTRADO`, `409 VERSION_OBSOLETA`.

#### `DELETE /api/v1/queue/parties/{party_id}/cola/elementos/{elemento_id}?version_esperada=31` (RF-13)

Pasa el elemento a `retirada`. La confirmación al usuario la hace el cliente antes de llamar. Errores: los mismos de reordenar.

### 5.3 Reproducción compartida (Darlington, RF-14 a RF-16)

#### `POST /api/v1/queue/parties/{party_id}/cola/reproduccion`

Requiere `Idempotency-Key`.

```json
{ "accion": "pausar", "elemento_id": "uuid", "posicion_ms": null }
```

| `accion` | Quién | Efecto |
|---|---|---|
| `iniciar` | Anfitrión | Empieza la primera pendiente desde 0 |
| `pausar` | Anfitrión | Congela la posición |
| `reanudar` | Anfitrión | Continúa desde la posición congelada |
| `buscar` | Anfitrión | Cambia a `posicion_ms` (obligatoria) |
| `saltar` | Anfitrión o `puede_modificar_cola` | Marca la actual como `omitida` y empieza la siguiente; si no hay, se detiene |

- `elemento_id` es el elemento que el usuario ve como actual; obligatorio salvo en `iniciar`. Si ya no es el actual: `409 ELEMENTO_NO_ACTUAL` y no se salta otro (RF-23). No se pide `version_esperada`: con ella, el anfitrión no podría pausar cada vez que alguien agrega una canción, y `elemento_id` ya evita saltar dos veces.
- `iniciar` con una canción sonando da `409 REPRODUCCION_EN_CURSO`; con la cola sin pendientes, `409 COLA_VACIA`.
- `iniciar`, `reanudar`, `buscar` (si está sonando) y el paso a la siguiente ponen `referencia_en` 1.5 s en el futuro: los clientes reciben el estado, se colocan en la posición y arrancan todos en ese instante (T-31).
- `duracion_ms` va en `null` mientras `music` no exista (T-14); el cliente detecta el fin con su propio reproductor.
- Un participante con `puede_modificar_cola` que intenta pausar recibe `403 NO_ES_ANFITRION` (RF-14).
- Respuesta y evento `reproduccion.estado` (7.6):

```json
{
  "cola_id": "uuid",
  "version": 32,
  "elemento_id": "uuid",
  "recurso_audio_id": "uuid",
  "estado": "reproduciendo",
  "posicion_base_ms": 45000,
  "referencia_en": "2026-11-10T18:30:00.000Z",
  "duracion_ms": 215000
}
```

`estado` de la reproducción: `reproduciendo`, `pausada` o `detenida` (sin actual; `elemento_id` y `recurso_audio_id` en `null`).

Posición actual en el cliente:

```
si reproduciendo: posicion = posicion_base_ms + (hora_servidor_ahora - referencia_en)
si pausada:       posicion = posicion_base_ms
```

`hora_servidor_ahora` = hora local + desfase de reloj medido con `reloj.ping` (7.4). El cliente compara la posición de su reproductor con esta cada ~500 ms y, si se aleja **más de 200 ms**, salta a la posición calculada (RF-10, RNF-03). No debe usarse un límite menor: la posición que reporta un reproductor con audio real varía unos ±40 ms entre lecturas, y con 100 ms el cliente saltaba cada ~3 s sin quedar más sincronizado. En la prueba de T-31 (dos equipos en LAN), la diferencia entre equipos fue de 84 ms (p95) con 0–2 saltos en 2 min. Ver `pruebas/t31/README.md`.

#### `POST /api/v1/queue/parties/{party_id}/cola/elementos/{elemento_id}/terminada` (RF-16)

Requiere `Idempotency-Key`. Lo manda el cliente cuando su audio llega al final. Avanza a la siguiente pendiente **una sola vez**: si el elemento ya no es el actual, responde `200` con el estado vigente sin hacer nada más.

Lo aceptan el anfitrión en cualquier momento y cualquier otro miembro conectado cuando la posición según el servidor (fórmula de arriba) ya llegó a `duracion_ms` - 2 s, con `duracion_ms` el del recurso en `music` (3.2). Así la party no se atasca si el anfitrión se desconecta, y un miembro no puede saltar canciones sin permiso. Todos los clientes mandan el aviso; el primero que llega avanza y los demás reciben el estado vigente.

Errores: `409 CANCION_EN_CURSO` (todavía no llega al final), `409 PARTICIPANTE_NO_CONECTADO`, `410 AUDIO_NO_DISPONIBLE` (`music` ya no tiene el recurso) y `503 SERVICIO_NO_DISPONIBLE` (`music` no respondió). Los tres últimos solo para quien no es anfitrión.


### 5.4 Estadísticas de escucha (Darlington, RF-37, CU-29)

#### `GET /api/v1/queue/estadisticas`

Las del dueño del token; no hay forma de pedir las de otro usuario. Solo lectura: no cambia colas, parties ni historial.

```json
{
  "zona_horaria": "America/Mexico_City",
  "hoy": { "canciones": 12, "minutos": 41 },
  "mes": { "canciones": 140, "minutos": 480 },
  "por_dia": [ { "fecha": "2026-11-11", "canciones": 3 } ],
  "top_canciones": [
    { "recurso_audio_id": "uuid", "titulo": "Locos", "artistas": ["León Larregui"], "veces": 9 }
  ],
  "top_artistas": [ { "nombre": "León Larregui", "veces": 14 } ]
}
```

Reglas:

- **Qué cuenta como escuchada.** Un elemento con estado `reproducida`, o `omitida` si la posición al saltarla llegó al menos al 50 % de `duracion_ms` (3.2). Las demás `omitida`, las `retiradas` y la canción que sigue sonando no cuentan.
- **De dónde salen.** La cola individual del usuario y las colas de las parties donde participó. En una party solo cuenta si el usuario era miembro durante al menos la mitad del tiempo que sonó la canción; sus entradas y salidas las da `party` por gRPC (ver 8).
- **Días.** Se agrupan con la hora de México (`America/Mexico_City`) según el momento en que terminó la canción (`fin_en`). `hoy` es el día en curso; `mes`, desde el día 1 del mes en curso.
- **`minutos`**: lo que sonó de cada canción contada (completa si terminó, hasta la posición del salto si se omitió), redondeado hacia abajo.
- **`por_dia`**: los últimos 30 días, de más antiguo a más reciente, incluidos los días en cero.
- **`top_canciones`**: hasta 5 del mes, de más a menos veces; en empate, la escuchada más recientemente primero. **`top_artistas`**: hasta 3 del mes; una canción con dos artistas suma para los dos.
- Una canción que ya no está en el catálogo se cuenta, con `titulo` `null` y `artistas` vacío.

Errores: `503 SERVICIO_NO_DISPONIBLE` si `party` o `music` no responden; no se devuelven cifras parciales.

---

## 6. streaming (Darlington, RF-27 a RF-29)

Solo miembros habilitados y conectados de la party (`streaming` lo pregunta a `party` por gRPC, ver 8). **No usan `Idempotency-Key`**: repetir una operación deja el mismo estado, y `streaming` no guarda recibos (especificación de BD, A.5).

| Operación | Endpoint | Quién | Respuesta |
|---|---|---|---|
| Consultar canal | `GET /api/v1/streaming/parties/{party_id}/voz` | Miembro | `200` canal |
| Entrar al canal de voz | `POST /api/v1/streaming/parties/{party_id}/voz/entrar` | Miembro sin bloqueo | `200` canal |
| Salir del canal | `POST /api/v1/streaming/parties/{party_id}/voz/salir` | Cualquiera | `204` |
| Publicar o dejar de publicar el micrófono | `PUT /api/v1/streaming/parties/{party_id}/voz/publicacion` con `{"publicando": true}` | Miembro en el canal | `204` |
| Aplicar restricción | `POST /api/v1/streaming/parties/{party_id}/voz/restricciones` | Anfitrión | `201` restricción (`200` si ya estaba vigente) |
| Quitar restricción | `DELETE /api/v1/streaming/parties/{party_id}/voz/restricciones/{restriccion_id}` | Anfitrión | `204` |

Canal:

```json
{
  "party_id": "uuid",
  "participantes": [ { "usuario_id": "uuid", "publicando": true } ],
  "restricciones": [ { "id": "uuid", "usuario_id": "uuid", "tipo": "silencio", "motivo": null, "iniciada_en": "..." } ]
}
```

Cuerpo de una restricción: `{"usuario_id": "uuid", "tipo": "silencio", "motivo": null}`. `tipo` es `silencio` (no puede publicar; si publicaba, deja de hacerlo) o `bloqueo` (no puede entrar ni permanecer; si estaba dentro, sale). `motivo`: hasta 250 caracteres o `null`. El anfitrión no puede restringirse a sí mismo.

Errores: `400 DATOS_INVALIDOS`, `403 VOZ_BLOQUEADA`, `403 VOZ_SILENCIADA`, `403 NO_ES_ANFITRION`, `403 NO_ES_MIEMBRO`, `404 NO_ENCONTRADO` (restricción o persona fuera de la party), `409 FUERA_DEL_CANAL` (publicar sin haber entrado), `410 PARTY_FINALIZADA`, `503 SERVICIO_NO_DISPONIBLE` (`party` no responde).

### 6.1 Topología (T-41)

Decidido: **malla entre pares**. Cada cliente abre una `RTCPeerConnection` con cada participante del canal; el audio va directo entre clientes y nunca pasa por el servidor. Con un STUN público (`stun:stun.l.google.com:19302`) y el TURN del servidor (coturn) solo por TCP, en `tresdesevpn.ddns.net:443` (compartido con OpenVPN), `tresdesevpn.ddns.net:3478` y `192.168.1.75:3478`: en la LAN bastan las direcciones locales, entre redes distintas STUN da la dirección pública, y en redes que bloquean UDP (la de la escuela) o con NAT simétrico el audio pasa por el TURN. Las credenciales del TURN van en la app al compilarla (`PARTYEARS_TURN_CLAVE`); `entrar` no devuelve credenciales ICE.

Flujo del cliente:

1. Abrir el WebSocket de `streaming` y mandar `autenticar` (7.2). Responde `{"tipo": "autenticado", "datos": {"version": null}}`: la voz no tiene versión; tras un corte se vuelve a pedir el canal.
2. `POST .../voz/entrar`. Quien entra manda la oferta (`voz.senal` con `sdp`) a cada participante que ya estaba en la respuesta; los que ya estaban solo responden. Así nunca se cruzan dos ofertas.
3. `PUT .../voz/publicacion` con `true` antes de enviar audio, y con `false` al apagar el micrófono.
4. Al recibir `voz.salida` de alguien, cerrar su conexión.
5. Si el WebSocket de voz se cae, el cliente ya salió del canal: al reconectar repite desde el paso 1, incluido `entrar`. Al reiniciarse, `streaming` cierra todas las sesiones que quedaron abiertas.

Como el servidor no transporta el audio, **las restricciones las aplica cada cliente**: al recibir `voz.restriccion` de `silencio` activa, deja de reproducir el audio de esa persona; con `bloqueo`, cierra su conexión. El servidor, por su parte, deja de reenviar la señalización de quien no esté en el canal y cierra el WebSocket del bloqueado (`4003`). Un cliente modificado podría ignorar un silencio; se acepta por ser una LAN de confianza.

El servidor también saca de la voz, avisando `voz.salida`, a quien sale de la party, es expulsado o se desconecta, y a todos cuando la party finaliza (cierra sus WebSocket de voz con `4003` o `4010`). Si se cierra el último WebSocket de voz de una persona, sale del canal.

---

## 7. WebSocket (Darlington)

### 7.1 Conexiones

Cada servicio con eventos tiene su propio WebSocket por party. Si un servicio cae, los demás siguen funcionando (por ejemplo, el chat sigue aunque `queue` no responda).

| Servicio | URL | Eventos |
|---|---|---|
| party | `wss://<host>/ws/v1/party/parties/{party_id}/` | Miembros, permisos, anfitrión, chat, cierre, presencia |
| queue | `wss://<host>/ws/v1/queue/parties/{party_id}/` | Cola compartida y reproducción |
| streaming | `wss://<host>/ws/v1/streaming/parties/{party_id}/` | Canal de voz y señalización |

La cola individual no usa WebSocket.

Para el MVP, `queue` no tiene WebSocket propio: publica `cola.actualizada` y `reproduccion.estado` en el WebSocket de `party`, por el mismo Redis. El cliente abre una sola conexión para party y cola. En esos eventos, `version` es la de la **cola**, no la de la party: el cliente la compara con la instantánea de la cola (7.5). Desventaja: si `party` cae, la cola deja de avisar en vivo, igual que ya deja de validar permisos (5.2).

`PENDIENTE (los tres)`: la alternativa es un único WebSocket en un servicio que reenvíe los eventos de todos. Es más simple para el cliente, pero si ese servicio cae, la party pierde todo el tiempo real. La propuesta es la de la tabla.

### 7.2 Autenticación

El token no va en la URL, porque las URL quedan en los logs del proxy (RNF-05). El primer mensaje del cliente, antes de 5 s, es:

```json
{ "tipo": "autenticar", "datos": { "token": "eyJ..." } }
```

Respuesta: `{"tipo": "autenticado", "datos": {"version": 12}}` con la versión actual de la party o la cola.

Cierres del servidor (código de cierre WebSocket):

| Código | Motivo |
|---|---|
| 4001 | Sin token, token inválido o vencido, o sesión cerrada (1.3) |
| 4003 | No es miembro, fue expulsado o tiene la voz bloqueada |
| 4004 | La party no existe |
| 4010 | La party finalizó |
| 4008 | No se autenticó a tiempo |
| 4009 | El servidor no recibió ningún mensaje válido en 15 s (desconexión detectada) |

Para `party`, "miembro" significa habilitado **y con una participación abierta**: quien salió de la party o fue expulsado recibe 4003 aunque conserve su registro de miembro. Para volver, primero `POST .../unirse` (4.2) y después se conecta el WebSocket.

Antes de que venza el token de acceso (`expira_en` de 2.2), el cliente lo renueva (2.3) y manda otro `autenticar` sin cerrar la conexión. Si el token vence sin renovarse, el servidor cierra con 4001 y el cliente reconecta con un token nuevo. El nuevo token debe ser del mismo usuario; si no, el servidor cierra con 4001. La membresía se vuelve a comprobar en cada `autenticar`.

### 7.3 Sobre común

Todos los mensajes, en ambas direcciones:

```json
{
  "tipo": "cola.actualizada",
  "evento_id": "uuid",
  "enviado_en": "2026-11-10T18:30:00.123Z",
  "version": 32,
  "datos": { }
}
```

- `tipo`: `<recurso>.<suceso>`.
- `evento_id`: UUID único del evento; el cliente ignora un `evento_id` repetido.
- `enviado_en`: hora del servidor.
- `version`: versión de la party o la cola después del cambio (`null` en mensajes que no cambian estado).

### 7.4 Latido, presencia y reloj (RF-21, RNF-07)

Solo en el WebSocket de `party`, que es el que define la presencia:

- El cliente manda `{"tipo": "latido"}` cada **5 s**. El servidor responde `{"tipo": "latido.ok"}`. Va sin el sobre de 7.3: no cambia estado ni se repite. Sin autenticar, cierre `4001`.
- El servidor detecta la desconexión cuando pasan **15 s** sin un mensaje válido suyo, contados desde su último mensaje aunque su socket ya se haya cerrado: si en ese tiempo vuelve a autenticarse por otro socket, no pasa nada (renovar el token o un corte breve no lo sacan). Cierra su participación con motivo `desconexion`, cierra el socket con `4009` si seguía abierto y avisa a los demás con `miembro.desconectado`. Si la persona tiene otro socket abierto en la misma party, no se marca desconectada. Si era el anfitrión, se aplica la sucesión igual que al salir (4.1, RF-22); si no queda nadie conectado y habilitado, la party finaliza.
- El cliente se considera desconectado tras **15 s** sin recibir nada del servidor: lo muestra, deshabilita las modificaciones y reintenta conectar.
- La pertenencia y los permisos se conservan **60 s** desde que el servidor detecta la desconexión. Para volver, el cliente llama a `POST .../unirse` (4.2) y después conecta el WebSocket. Si lo hace dentro de los 60 s conserva sus permisos y los demás reciben `miembro.reconectado`; si no, entra como oyente y reciben `miembro.ingreso`.

Medición del desfase de reloj, en el WebSocket de `party` (sincronización, T-31). Va en `party` porque es el único WebSocket que mantiene la presencia y porque queue todavía no tiene WebSocket; si la decisión de 7.1 cambia, se mueve. Solo para clientes autenticados (si no, cierre `4001`):

```json
cliente →  { "tipo": "reloj.ping", "datos": { "t_cliente": 1794363600123 } }
servidor → { "tipo": "reloj.pong", "datos": { "t_cliente": 1794363600123, "t_servidor": 1794363600210 } }
```

Tiempos en milisegundos desde 1970. Con `t_recibido` = hora local al recibir el `pong`:
`desfase = t_servidor - (t_cliente + t_recibido) / 2`. El cliente repite la medición varias veces al conectar y usa la de menor ida y vuelta.

### 7.5 Conexión y reconexión (RF-10, RF-21)

1. Abrir el WebSocket y mandar `autenticar`.
2. Pedir la instantánea por REST (`GET` de la party, la cola o el canal de voz).
3. Aplicar los eventos con `version` mayor que la de la instantánea; descartar los de versión menor o igual.
4. Si llega un evento con un salto de versión (por ejemplo, de 14 a 16), volver a pedir la instantánea.
5. Al reconectar, repetir desde el paso 1. Las acciones que el usuario intentó durante el corte no se reenvían solas (RF-21).
6. Si el servidor cerró con 4009 o la autenticación responde 4003, la participación ya se cerró: hay que llamar antes a POST .../unirse (4.2).

### 7.6 Eventos

Servidor → cliente, salvo que se indique otra dirección.

**party**

| `tipo` | `datos` | RF |
|---|---|---|
| `miembro.ingreso` | Miembro (formato de 4) | RF-08, RF-32 |
| `miembro.salida` | `{"usuario_id", "motivo"}` (`voluntaria`, `desconexion`, `expulsion`) | RF-19, RF-32 |
| `miembro.desconectado` | `{"usuario_id"}` | RF-21 |
| `miembro.reconectado` | `{"usuario_id"}` | RF-21 |
| `miembro.permisos` | `{"usuario_id", "puede_aportar", "puede_modificar_cola"}` | RF-17, RF-32 |
| `miembro.expulsado` | `{"usuario_id"}` | RF-30 |
| `miembro.rehabilitado` | `{"usuario_id"}` | RF-30 |
| `anfitrion.cambio` | `{"anterior_id", "nuevo_id", "motivo"}` (`manual`, `sucesion`) | RF-22, RF-31, RF-32 |
| `party.finalizada` | `{"finalizada_en", "motivo"}` (`anfitrion`, `sin_conectados`) | RF-20 |
| `chat.mensaje` | Mensaje (formato de 4.6) | RF-26 |
| `reloj.pong` | Ver 7.4 | RNF-03 |

Al recibir `miembro.expulsado` sobre sí mismo o `party.finalizada`, el cliente detiene el audio, sale de la voz y cierra los tres WebSocket. El WebSocket de `party` también lo cierra el servidor tras enviar `party.finalizada` (`4010`) o el `miembro.salida` del propio usuario (`4003`).

**queue**

| `tipo` | `datos` | RF |
|---|---|---|
| `cola.actualizada` | Estado de la cola (formato de 5) | RF-11 a RF-13 |
| `reproduccion.estado` | Estado de reproducción (formato de 5.3) | RF-10, RF-14 a RF-16 |

**streaming**

| `tipo` | Dirección | `datos` | RF |
|---|---|---|---|
| `voz.ingreso` / `voz.salida` | Servidor → cliente | `{"usuario_id"}` | RF-27 |
| `voz.publicando` | Servidor → cliente | `{"usuario_id", "publicando": true}` | RF-28 |
| `voz.restriccion` | Servidor → cliente | `{"restriccion_id", "usuario_id", "tipo", "activa"}` | RF-29 |
| `voz.senal` | Ambas | `{"para": "uuid", "de": "uuid", "sdp": "..."}` o `{"para", "de", "candidato": {...}}` | RF-27, RF-28 |

En `voz.senal` el cliente manda `para`; el servidor agrega `de` y solo lo reenvía si ambos están en el canal (quien está bloqueado no lo está). Si no, lo descarta sin responder. `sdp` es la descripción completa, `{"type": "offer", "sdp": "v=0..."}` o con `"answer"`; `candidato` es el candidato ICE tal como lo da WebRTC. El servidor solo reenvía `sdp` y `candidato`, sin revisarlos. Flujo en 6.1.

---

## 8. Fuera de este contrato

- Eventos entre servicios por RabbitMQ (`party.eventos`, `queue.eventos`): contrato interno del backend; ver `DECISIONES.md` en el servidor.
- Consultas síncronas entre servicios por gRPC (`queue` y `streaming` a `party`, `queue` a `music`; para 5.4, `queue` pide a `party` las participaciones del usuario y a `music` el título y los artistas del recurso): la interfaz es `partyears-backend/apps/interno/partyears.proto`; puertos, autenticación y errores en `DECISIONES.md`. Devuelven los mismos datos y errores que 3.2 y 4.3, así que lo que ve el cliente no cambia.
- `logs` (RF-34): sin API para el cliente.
- Archivo técnico del chat (RF-33): proceso interno de `party`.

## 9. Pendientes

| Tema | Sección | Responsable |
|---|---|---|
| Vigencia del código de party | 4.1.1 | Mariana |
| Quién puede avisar el fin de canción (tras T-14) | 5.3 | Darlington |
| Límite de desfase y corrección | 5.3 | Darlington |
| WebSocket por servicio o único | 7.1 | Los tres |
