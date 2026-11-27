# Módulo 2 — Integración: REST, JSON y XML desde IBM i

> **Superado por `MOTOR-INTEGRACION.md`.** Este documento define el terreno técnico
> (qué funciones trae el motor, qué se puede y qué no); el diseño vigente del módulo 2 es
> el motor parametrizable, porque el objetivo no es saber llamar a una API sino que cada
> integración nueva sea configuración. Se conserva por las piezas técnicas y por el
> registro del riesgo de salida HTTP.

Diseño aprobado antes de escribir el código. Se implementa **después** de que el módulo 1
(conciliación) compile, para depurar una cosa por vez y reusar los patrones que ya
funcionen.

## Qué se agrega

El módulo 1 concilia dos tablas dentro del mismo sistema. Esto sigue siendo un ejercicio
de laboratorio. Lo que pasa de verdad en un banco es que **uno de los dos lados está
afuera**: la red, el procesador, el core nuevo en la nube. Este módulo es ese puente.

### Pieza A — Consumir una API REST (JSON de entrada)

`SYSTOOLS.HTTPGETCLOB` / `HTTPPOSTCLOB` vienen en IBM i desde 7.3: son funciones SQL que
hacen la petición HTTP desde el propio sistema operativo. No hace falta Java ni librerías
de terceros, y el código queda limpio:

```sql
SELECT SYSTOOLS.HTTPPOSTCLOB(
         'https://ejemplo/api/movimientos',
         'application/json',
         :payload,
         'x-api-key', :clave )
  INTO :respuesta
  FROM SYSIBM.SYSDUMMY1;
```

Lo que demuestra: que el RPG puede ser el que **empuja** datos a un servicio moderno, no
solo el que espera archivos por SFTP.

### Pieza B — Desarmar y armar JSON sin parsear a mano

Nada de `SCAN`/`%SUBST` buscando comillas: eso es lo que se rompe el día que el proveedor
agrega un campo. Se usa lo que ya trae el motor:

- Leer: `JSON_TABLE` (DB2 for i 7.4+) convierte el JSON en filas y se consulta como
  cualquier tabla.
- Escribir: `JSON_OBJECT` / `JSON_ARRAYAGG` para el payload de salida.

Ganancia concreta: el JSON se valida y se tipa en SQL. Si el campo viene como texto donde
se esperaba número, falla en un lugar y no en cuarenta.

### Pieza C — XML, que la banca todavía exige

`XMLPARSE`, `XMLTABLE` y `XMLELEMENT` son parte del motor. El mismo patrón que el JSON,
aplicado al formato que siguen pidiendo SWIFT, los switch de pagos y media banca central:
leer el mensaje, mapearlo a la tabla, contestar.

Esto es lo que hace que el CV diga algo que no dice ninguna plantilla: *el mismo criterio
sirve para JSON y para XML, porque el punto no está en el formato sino en el mapeo y en
las pruebas*.

### Pieza D — El contrato

El endpoint al que se le habla se define **antes** de programar: un `openapi.yaml` con el
recurso, los campos, los códigos de error y los reintentos. Se escribe a mano en el repo.
Es lo que separa una integración de un `HTTPPOSTCLOB` pegado en medio de un programa.

## Lo que este módulo NO va a hacer, y por qué

**No va a publicar un servicio REST desde el AS/400.** Montar un servidor HTTP en IBM i
necesita una instancia de servidor y autoridad de configuración del sistema (`*IOSYSCFG`),
que en un servidor público compartido no se tiene — y pedirla sería abusar del servidor de
otro. La parte de "exponer" se resuelve en el borde (una capa propia fuera del AS/400), y
eso ya es diseño, no demo.

Es mejor decirlo así en el README que prometer un endpoint que no existe.

## Riesgo a verificar primero

PUB400 puede o no permitir salida HTTP hacia internet. **Primera prueba de la sesión de
compilación:**

```sql
VALUES SYSTOOLS.HTTPGETCLOB('https://httpbin.org/get', '');
```

- Si responde: se implementa la Pieza A contra un endpoint público de eco y la demo es
  completa (ida y vuelta real).
- Si está bloqueada: se cae al plan B, que igual demuestra el 80 % — el JSON y el XML se
  leen de una tabla (`BLOB`/`CLOB`) con el mismo `JSON_TABLE`/`XMLTABLE`, y la parte HTTP
  se documenta como probada en local. **Eso se dice en el README, no se esconde.**

## Orden de implementación

1. (Sesión 1) Compilar el módulo 1. Que dé los números esperados.
2. (Sesión 1) Probar `HTTPGETCLOB` contra un eco público y anotar el resultado.
3. (Sesión 2) `openapi.yaml` + Pieza A + Pieza B, como `INTSRV` (otro service program,
   misma firma congelada: el patrón se repite, no se inventa de nuevo).
4. (Sesión 3) Pieza C con XML y su `TESTINT` correspondiente.

## Por qué esto es novedoso y no adorno

Un perfil IBM i típico sabe RPG de hace veinte años y no tocó una API en su vida; un
perfil moderno sabe REST y nunca vio un `dcl-f`. El cruce —que es el que se paga caro—
es justamente este módulo, y se puede demostrar en veinte líneas de SQL y un programa.
