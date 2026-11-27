# Módulo 2 — Motor de integración parametrizable

> Este documento reemplaza al diseño anterior (que era "cómo consumir REST"). Lo que sigue
> no es un ejemplo de uso: es **la pieza que hace que cada integración nueva sea
> configuración y no código**.

## El problema que resuelve

En cualquier entidad con legacy, la integración número uno se programa con cuidado. La dos
se copia de la uno. A la cuarenta hay cuarenta programas parecidos, cada uno con su forma
de armar el JSON, su manejo de errores y su manera de reintentar. Nadie sabe cuál está
bien, y cambiar el formato del proveedor obliga a tocar cuarenta lugares.

La causa no es la falta de talento: es que **la variación se resolvió escribiendo código**
en vez de declarándola. Cada integración es el mismo problema repetido —a dónde voy, con
qué credencial, qué campos mando, qué campos leo, qué hago si falla— y ese problema se
describe en datos, no en instrucciones.

## La idea en una línea

**Una tabla dice qué llamar y cómo mapear; un solo programa genérico lo ejecuta.**

Dar de alta una integración nueva no toca código: son tres `INSERT` en las tablas de
configuración. Eso es lo que hay que poder demostrar, y es exactamente lo que un banco
necesita cuando tiene que conectar el core con diez servicios.

## Modelo de datos

### `INT_CFG` — la interfaz

| Campo | Para qué |
|---|---|
| `ID_INT` | Identificador (ej. `RED_AUTORIZACIONES`) |
| `DESCRIPCION` | Para que la operación entienda qué es |
| `URL` | Endpoint completo |
| `METODO` | POST / PUT / GET / DELETE |
| `TIPO_AUTH` | NONE / APIKEY / BEARER / BASIC |
| `CRED_REF` | **Referencia** a la credencial, no la credencial |
| `TIMEOUT_SEG` | Corte de la petición |
| `REINTENTOS` | Cuántas veces reintentar |
| `ESPERA_SEG` | Espera entre reintentos |
| `IDEMPOTENTE` | S/N — si se puede repetir sin duplicar del otro lado |
| `ACTIVA` | S/N — apagar una integración sin borrarla |

### `INT_SALIDA` — el mapeo de ida (una fila por campo)

| Campo | Para qué |
|---|---|
| `ID_INT` | A qué interfaz pertenece |
| `ORDEN` | Orden del campo en el mensaje |
| `RUTA` | `$.movimiento.tarjeta` — dónde va |
| `ORIGEN_TIPO` | CAMPO / CONSTANTE / FECHA_HOY / SECUENCIA |
| `ORIGEN` | Nombre del campo de la tabla, o el valor literal |
| `TIPO_DATO` | C / N / D / B (carácter, número, fecha, booleano) |
| `FORMATO` | `YYYY-MM-DD`, `0.00`, etc. |
| `OBLIGATORIO` | S/N — si falta, no se manda el mensaje |

### `INT_ENTRADA` — el mapeo de vuelta

| Campo | Para qué |
|---|---|
| `ID_INT` | A qué interfaz pertenece |
| `RUTA_JSON` | `$.resultado.estado` |
| `DESTINO` | Campo de la tabla donde se guarda |
| `TIPO_DATO` | Para castear antes de guardar |
| `OBLIGATORIO` | S/N |

### `INT_LOG` — la bitácora (esto no es opcional)

Petición enviada, respuesta recibida, código HTTP, intento, duración, resultado.
Sin esto, una integración no se puede operar: cuando el proveedor dice "a mí me llegó
otra cosa", la única respuesta posible es el log. **La tabla de log es la que convierte el
motor en algo que un banco aceptaría.**

## El motor (`INTEGRA`), paso a paso

```
ENVIAR(idInterfaz, clave del registro) -> código de resultado
```

1. **Leer la configuración** de `INT_CFG`. Si no está activa, sale sin hacer nada.
2. **Armar el mensaje** recorriendo `INT_SALIDA` por `ORDEN`: cada fila aporta un valor
   (de la tabla, una constante, la fecha de hoy o una secuencia) y una ruta. El JSON se
   construye en un buffer, respetando el tipo y el formato de cada campo.
3. **Validar los obligatorios antes de salir.** Un mensaje con un campo obligatorio vacío
   no se manda: se rechaza y se registra. Mandarlo y que el proveedor lo rechace cuesta
   una vuelta y ensucia la bitácora de ellos.
4. **Resolver la credencial** por `CRED_REF`. Las credenciales **no viven en `INT_CFG`**:
   viven aparte, con acceso restringido, y en producción van a un keystore o a una
   variable de entorno. La tabla guarda a quién pedírsela, nunca el secreto.
5. **Enviar** con `SYSTOOLS.HTTPPOSTCLOB` / `HTTPPUTCLOB` / `HTTPGETCLOB` según el método,
   con el timeout configurado. Los headers salen del tipo de autenticación más los
   headers fijos.
6. **Reintentar** solo si `IDEMPOTENTE = 'S'` o si el fallo fue de conexión (nunca un
   timeout después de enviar: el otro lado pudo haberlo procesado). El número de intentos
   y la espera salen de la configuración.
7. **Leer la respuesta** recorriendo `INT_ENTRADA`: por cada fila, un `JSON_VALUE` con su
   ruta. No se genera SQL dinámico: se consulta campo por campo con la ruta que dice la
   configuración, que es más simple, más seguro y se lee en el log.
8. **Registrar** en `INT_LOG` y devolver el resultado.

## Las decisiones de diseño que importan (y por qué)

| Decisión | Por qué |
|---|---|
| El mapeo es **datos, no código** | Cambiar un campo del proveedor es un `UPDATE`, no un despliegue |
| Las credenciales se **referencian** | Un `SELECT * FROM INT_CFG` no puede filtrar una clave |
| Reintento condicionado a **idempotencia** | Reintentar un POST no idempotente duplica plata |
| **Validar antes de enviar** | El error barato es el que se detecta de este lado |
| Todo va a **`INT_LOG`** | Sin bitácora no hay conciliación ni discusión posible con el proveedor |
| Un motor, no un framework | Si mañana se necesita cola o transformación compleja, se agrega una tabla, no una capa |

## Cómo se demuestra que funciona

La prueba no es "manda un JSON". La prueba es esta:

1. Se corre la interfaz A (por ejemplo, reportar las diferencias de la conciliación).
2. Se da de alta la interfaz B (otro endpoint, otros campos, otra autenticación)
   **sin tocar una línea de RPG**: tres `INSERT`.
3. Se corre la B y funciona igual.
4. Se cambia el formato de un campo de la A con un `UPDATE` y se reenvía.

Eso es "integrabilidad": dos integraciones distintas con el mismo motor, y la tercera
cuesta media hora. Un ejemplo puntual demuestra que sabés llamar a una API; esto
demuestra que sabés construir el lugar donde se llaman todas.

## Límites, dichos sin adornos

- **No publica servicios.** Montar un servidor HTTP en IBM i necesita `*IOSYSCFG`, que en
  un servidor compartido no se tiene. Exponer se resuelve en el borde.
- **No transforma lógica de negocio.** Mapea, valida formato y reintenta. Si hay que
  calcular algo del negocio, va en el programa que llama, no en la configuración.
  (Un motor que intenta hacer todo termina siendo un lenguaje, y ahí se pierde.)
- **Un solo destino por interfaz.** Multi-destino y fan-out son otra pieza; mencionarlo y
  no fingirlo.

## Alcance de la demo (el recorte)

El diseño completo de arriba es el destino; **la pieza de vitrina es su mínimo que aún
demuestra la tesis**. Si la demo intenta ser el motor entero, no entra en un video de
treinta segundos ni en una ficha.

| Pieza | En la demo | Fuera, por ahora |
|---|---|---|
| `INT_CFG` | Sí — url, método, auth, timeout, reintentos, idempotente, activa | — |
| Mapeo de salida | Sí — campo, origen, tipo, ruta, obligatorio | Constantes y secuencias |
| Mapeo de entrada | **No** — la respuesta se lee con `JSON_VALUE` dentro del llamador | Tabla de mapeo de vuelta |
| Bitácora | Sí — petición, respuesta, código, intento | Duración y métricas |
| Formatos | Solo JSON | XML |
| Reintentos | Sin espera configurable | Backoff |

Total: **3 tablas + 1 service program + 1 programa de prueba**, alrededor de 180 líneas.
Alcanza para grabar la demo que importa —dar de alta la segunda interfaz con `INSERT`— y
deja el resto como "siguiente iteración" en el README, que es honesto y además se ve bien.

Los tres números que van en la ficha: **3 tablas, 1 programa, una integración nueva en
minutos sin recompilar.**

## Orden de implementación

1. Módulo 1 (conciliación) compilando y con los números esperados.
2. Verificar si PUB400 permite salida HTTP (`SYSTOOLS.HTTPGETCLOB` a un eco público).
3. Tablas de configuración + `INTEGRA` con mapeo de salida y log → probar la interfaz A.
4. Alta de la interfaz B **sin código** → esa es la demo que se graba.
5. Mapeo de entrada (`INT_ENTRADA`) y XML como segundo formato del mismo motor.
