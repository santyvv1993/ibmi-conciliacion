# Conciliación — demo de IBM i (RPGLE + SQL + service program versionado)

Pieza de portafolio: **motor de conciliación** entre dos fuentes de movimientos, escrito en
RPGLE free-form con SQL embebido, empaquetado como *service program* con **binder language**
y un arnés que demuestra que se puede cambiar la interfaz **sin romper a los que ya la usan**.

- No usa datos de ningún cliente: todos los movimientos son inventados.
- Corre en IBM i 7.5 (validado en el servidor público PUB400, sesión de laboratorio).
- Se compila desde cero con los comandos de `COMANDOS.md`, en unos diez minutos.

## Qué demuestra

| Pieza | Qué prueba |
|---|---|
| `CONCSRV` (service program) | Separar lógica de interfaz: los llamadores no saben cómo está implementado |
| `CONCSRV.bnd` | Firma fija (`CONC0001`): agregar procedimientos no rompe a nadie |
| `TESTV1` / `TESTV2` | El programa viejo sigue corriendo sin recompilarse cuando aparece la versión nueva |
| Conciliación por 3 niveles | Algoritmo real: exacto → tolerancia de días → porcentaje de diferencia |
| SQL embebido con cursores | Lectura fila a fila con control de `SQLCODE`, no arrays en memoria |

## El algoritmo

Para cada movimiento de A, en este orden:

1. **EXACTO** — misma tarjeta, misma fecha, mismo monto.
2. **TOLERANCIA** — misma tarjeta y monto, fecha a ±N días (día de proceso vs. día de red).
3. **DIFUSA** — misma tarjeta, monto dentro de un porcentaje (comisión, redondeo, propina).
4. Lo que queda sin pareja se reporta como **SIN_PAR_A** / **SIN_PAR_B**.

El resultado va a `CONCILIA` con el tipo de match y los deltas, para poder explicar cada
diferencia en vez de solo contarlas.

## Módulo 2 — motor de integración (diseñado, sin código todavía)

`docs/MOTOR-INTEGRACION.md`: un solo programa genérico ejecuta lo que dicen cuatro tablas
de configuración (a dónde ir, con qué credencial, qué campos manda, qué campos lee). Dar de
alta una integración nueva son tres `INSERT`, no un programa nuevo. La prueba de que sirve
es dar de alta la segunda interfaz sin tocar una línea de RPG.

## Estructura

```
sql/01-esquema.sql        tablas (TARJ_A, TARJ_B, CONCILIA)
sql/02-datos.sql          movimientos inventados, con casos de cada tipo
qrpglesrc/CONCPROTO.rpgle prototipos (se incluye con /copy)
qrpglesrc/CONCSRV.rpgle   el service program
qrpglesrc/CONCSRV.bnd     binder language: la firma congelada
qrpglesrc/TESTV1.rpgle    llamador de la versión 1
qrpglesrc/TESTV2.rpgle    llamador de la versión 2 (parámetro nuevo)
qcllesrc/CONCBATCH.clle   driver batch en CL
COMANDOS.md               hoja de comandos: subir, crear, compilar, correr, borrar
docs/DISENO.md            por qué así, y qué se rompe si se hace al revés
```

## Estado

**Escrito, todavía no compilado.** La primera pasada de compilación es la siguiente sesión de
trabajo: es normal que salgan dos o tres errores de sintaxis en el primer intento, y cada
corrección se anota acá para que el repo quede reproducible.

## Licencia

Código de ejemplo, uso libre. Ningún dato real.
