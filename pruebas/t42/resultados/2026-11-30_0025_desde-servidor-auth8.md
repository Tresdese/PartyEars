# T-42: prueba de carga (2026-11-30 00:25)

- Servidor: `https://localhost:8443`. Clientes: 20 en una party. Duración: 10.1 min.
- Respuesta REST, p95 de 2607 peticiones: **127 ms** (meta 2000 ms, RNF-02): cumple.
- Propagación de `cola.actualizada`, p95 de 1140 de 1140 esperadas: **98 ms** (meta 1000 ms, RNF-02): cumple.
- Errores: 0.

La propagación se mide desde que el anfitrión manda el cambio hasta que cada cliente recibe el evento, así que incluye el tiempo de la propia petición: es una cota superior. Todos los clientes corren en el mismo proceso y comparten reloj.

| Operación | Peticiones | p50 ms | p95 ms | máx ms | errores |
|---|---|---|---|---|---|
| auth.login | 20 | 2723 | 2798 | 2810 | 0 |
| auth.registro | 20 | 165 | 207 | 220 | 0 |
| auth.renovar | 40 | 171 | 351 | 362 | 0 |
| music.buscar | 612 | 87 | 113 | 174 | 0 |
| party.actual | 20 | 35 | 71 | 94 | 0 |
| party.consultar | 607 | 59 | 76 | 84 | 0 |
| party.crear | 1 | 32 | 32 | 32 | 0 |
| party.finalizar | 1 | 28 | 28 | 28 | 0 |
| party.unirse | 19 | 43 | 76 | 114 | 0 |
| queue.agregar_compartida | 60 | 55 | 88 | 113 | 0 |
| queue.cola_compartida | 635 | 90 | 130 | 193 | 0 |
| queue.mi_cola | 572 | 47 | 62 | 143 | 0 |

