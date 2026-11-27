# Diseño: por qué está armado así

Esta pieza no es un ejercicio de sintaxis. Cada decisión está puesta para demostrar un
criterio de trabajo, y este documento explica cuál.

## 1. El problema real que representa

En un emisor de tarjetas, el movimiento que el sistema propio registró tiene que cuadrar
con lo que reporta la red. Nunca cuadra perfecto: la red manda el día siguiente, cobra una
comisión, redondea distinto, o simplemente pierde una transacción. Ese trabajo se hace a
mano cada día en muchas entidades, y es exactamente el tipo de proceso que se puede
automatizar con criterio — no con un `IF` de igualdad.

La conciliación tiene tres niveles porque la realidad tiene tres niveles:

1. **EXACTO** — mismo día, mismo monto. Debería ser el 90 % y no lo es.
2. **TOLERANCIA** — el mismo movimiento con un día de diferencia. Si el motor no lo
   entiende, convierte en "faltante" todo lo que la red procesó después del corte.
3. **DIFUSA** — el monto difiere por comisión o redondeo. Sin este nivel, dos pesos de
   diferencia esconden una transacción que sí existe.

Y lo que no empareja no se descarta: se registra como `SIN_PAR_A` / `SIN_PAR_B`. **Contar
diferencias no sirve; hay que poder explicar cada una.**

## 2. Separar la interfaz de la implementación

El motor vive en un *service program* (`CONCSRV`), no dentro de cada programa. Los
llamadores ven solo prototipos (`CONCPROTO`). Consecuencias concretas:

- Cambiar cómo se busca el match no obliga a recompilar a nadie.
- La lógica se prueba una vez y la usan el batch, un programa interactivo, un servicio web.
- El equipo puede trabajar en paralelo sin pisarse.

## 3. La firma congelada (binder language)

`CONCSRV.bnd` declara `SIGNATURE('CONC0001')` y exporta dos símbolos. Esto es lo que hace
que el sistema sea **cambiable sin romperse**:

| Acción | Qué pasa con los programas ya compilados |
|---|---|
| Agregar un procedimiento nuevo (`CONCILIAR_V2`) | Siguen corriendo. La firma no cambió. |
| Cambiar los parámetros de uno existente | **Se rompen** (`CPF3CF2`, error de firma) hasta recompilar y recrear el service program con una firma nueva. |

Por eso la capacidad nueva entra como procedimiento nuevo con parámetros nuevos, y la
versión vieja se queda. Es más código, y es a propósito: **el que ya funciona no se toca
para agregar lo que falta.**

La secuencia que demuestra esto, en orden:

1. `CONCSRV` con `CONCILIAR` solamente → se compila `TESTV1` contra él.
2. Se agrega `CONCILIAR_V2` sin tocar `CONCILIAR` ni la firma → `TESTV1` corre igual,
   `TESTV2` usa la capacidad nueva.
3. (Contraejemplo) se cambia la firma a `CONC0002` → `TESTV1` deja de arrancar. Es el
   error que se evita todos los días en producción cuando alguien "solo agrega un campo".

## 4. Dos mundos en el mismo programa

- **I/O nativo** (`read`, `dcl-f`, `likerec`) para recorrer el archivo de entrada: es lo
  que corre bien y lo que va a existir en cualquier instalación IBM i.
- **SQL embebido** para las búsquedas con criterio variable (tolerancia de días,
  porcentaje de diferencia): escribir eso con cadenas de claves en RPG sería un desastre.

Un senior en IBM i hace exactamente esa mezcla; el que solo sabe uno de los dos lenguajes
no resuelve el problema.

## 5. Datos inventados, cero riesgo

Ningún dato de ninguna entidad. Las tarjetas son `451200000000000N`, las referencias
`AUT0000N` / `RED0000N` y los montos están elegidos para que haya un caso de cada tipo.
Se puede publicar el repo y el video sin pedir permiso a nadie.

## 6. Qué falta (siguiente iteración)

- Detección de **duplicados** (misma transacción cargada dos veces) antes de emparejar.
- Reporte impreso (printer file) en vez de consultar con SQL.
- Un programa interactivo con subfile para revisar diferencias a mano.
- Pruebas automáticas: un programa que corra los datos y compare el resultado esperado,
  para que el arnés deje de ser manual.
