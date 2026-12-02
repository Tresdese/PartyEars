# T-42: prueba de carga (2026-11-30 00:09)

- Servidor: `https://localhost:8443`. Clientes: 20 en una party. Duración: 10.2 min.
- Respuesta REST, p95 de 2636 peticiones: **129 ms** (meta 2000 ms, RNF-02): cumple.
- Propagación de `cola.actualizada`, p95 de 1140 de 1140 esperadas: **130 ms** (meta 1000 ms, RNF-02): cumple.
- Errores: 0.

La propagación se mide desde que el anfitrión manda el cambio hasta que cada cliente recibe el evento, así que incluye el tiempo de la propia petición: es una cota superior. Todos los clientes corren en el mismo proceso y comparten reloj.

| Operación | Peticiones | p50 ms | p95 ms | máx ms | errores |
|---|---|---|---|---|---|
| auth.login | 20 | 2678 | 2919 | 2925 | 0 |
| auth.registro | 20 | 115 | 136 | 138 | 0 |
| auth.renovar | 40 | 302 | 494 | 503 | 0 |
| music.buscar | 582 | 84 | 119 | 503 | 0 |
| party.actual | 20 | 26 | 63 | 66 | 0 |
| party.consultar | 595 | 57 | 75 | 134 | 0 |
| party.crear | 1 | 31 | 31 | 31 | 0 |
| party.finalizar | 1 | 29 | 29 | 29 | 0 |
| party.unirse | 19 | 35 | 36 | 36 | 0 |
| queue.agregar_compartida | 60 | 56 | 124 | 140 | 0 |
| queue.cola_compartida | 645 | 90 | 132 | 158 | 0 |
| queue.mi_cola | 633 | 47 | 62 | 196 | 0 |
