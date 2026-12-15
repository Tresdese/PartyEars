# T-42: prueba de carga (RNF-01 y RNF-02)

`carga.py` mete 20 clientes en una party durante 30 minutos. Mide el p95 de respuesta (meta 2 s)
y de propagación de `cola.actualizada` (meta 1 s) de RNF-02, y la estabilidad de RNF-01: que nadie
se desconecte y que no haya errores.

```bash
pip install -r requirements.txt
python carga.py --ca ../../partyears-frontend/assets/partyears-ca.crt --minutos 30
```

Corre los 20 clientes en un solo equipo, así que mide también la red de ese equipo. Para que cuente
como evidencia, el equipo debe estar en el entorno de referencia del SRS (2.6, Condiciones de
evaluación): red local con RTT de hasta 50 ms en el p95. Compruébalo antes con
`ping -c 100 <servidor>`.

## Resultados

| Informe | Desde | Resultado |
|---|---|---|
| `2026-11-29_2334_wifi.md` | Laptop por WiFi, RTT promedio 305 ms | No vale como evidencia: la red no cumple el entorno de referencia. Hubo 59 sockets cerrados por latidos perdidos (4009) y la party se finalizó sola. |
| `2026-11-30_0009_desde-servidor.md` | El propio servidor, 10 min | Mide solo la capacidad del servidor: p95 de 129 ms y 0 errores. |
| `2026-11-30_0025_desde-servidor-auth8.md` | El propio servidor, 10 min, auth con 8 réplicas | Igual que con 4: el login no mejora (ver abajo). |
| `2026-12-15_0452.md` | El propio servidor, 30 min | 109 errores: 108 × 503 en la cola compartida por la fuga de conexiones a Redis (abajo) y 1 × 410 porque la prueba dejaba de mandar latidos antes de cerrar. |
| `2026-12-15_1149.md` | El propio servidor, 30 min, con la fuga corregida | 0 errores. REST p95 251 ms, propagación p95 128 ms (3382 de 3382), login p95 590 ms. |

Falta la corrida de 30 minutos desde una PC por cable en la LAN. Esa es la evidencia válida.

## Fuga de conexiones a Redis (corregida)

Con Daphne y el servidor gRPC, la caché de Django creaba un cliente de Redis por petición y nunca lo
cerraba. En 22 minutos `party-grpc` llegó al límite de 1024 archivos abiertos y queue respondió 503.
`config/cache.py` deja un cliente por proceso: los clientes de caché en Redis pasaron de 2733 a 15.

## Límite conocido: 20 inicios de sesión simultáneos

`auth.login` tarda unos 2.7 s en p50 cuando los 20 clientes inician sesión en el mismo instante,
incluso desde el propio servidor. Esto rebasa la meta de 2 s de RNF-02 solo en ese caso. Un login
aislado tarda 0.5 s, y el resto de las operaciones queda por debajo de 200 ms en p95.

La causa es el CPU, no el número de procesos. Cada login gasta 0.42 s en el hash de la contraseña
(PBKDF2-SHA256 con 870,000 iteraciones, el valor por defecto de Django 5.1). El servidor tiene 4
núcleos físicos (Intel i5-8250U, 8 hilos), y el hash no aprovecha el hyperthreading:

| Logins simultáneos | Tiempo total |
|---|---|
| 1 | 0.52 s |
| 4 | 0.56 s |
| 8 | 1.17 s |
| 20 | 3.11 s |

Por eso pasar auth de 4 a 8 réplicas no cambió nada, y auth se quedó en 4.

No se corrigió porque las opciones tienen costo:

- Bajar las iteraciones debilita todas las contraseñas. Para quedar por debajo de 2 s habría que
  usar menos de 600,000, que es el mínimo que recomienda OWASP para PBKDF2-SHA256.
- Cambiar a Argon2 gasta menos CPU con la misma seguridad, pero agrega la dependencia `argon2-cffi`.

En uso normal los inicios de sesión no llegan todos en el mismo segundo, así que este caso solo
lo produce la prueba, que hace entrar a los 20 clientes a la vez.
