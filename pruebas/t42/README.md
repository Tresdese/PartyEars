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

Falta la corrida de 30 minutos desde una PC por cable en la LAN. Esa es la evidencia válida.

`auth.login` tarda 2.7 s en p50 cuando los 20 clientes inician sesión al mismo tiempo, incluso
desde el servidor. Es el costo del hash de contraseñas de Django repartido entre 4 réplicas de
auth. En una demo los inicios de sesión no llegan todos juntos, pero si se exige ese caso, se
pueden subir las réplicas de auth hasta 8, una por núcleo.
