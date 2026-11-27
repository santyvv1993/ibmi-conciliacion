# Hoja de comandos — cómo se compila y corre de verdad

Esto ya no es teoría: es la secuencia que se ejecutó en PUB400 el 27-nov-2026 y dejó los
números que se esperaban. Cada comando de acá salió de un error real corregido.

## 0. Por qué no se usa FTP ni el terminal

PUB400 tiene el puerto 21 abierto pero **no acepta `QUOTE RCMD`**, así que por FTP no se
pueden ejecutar comandos. Sí están abiertos los servidores nativos de IBM i (8476 comandos,
8475 base de datos, 8471 signon, 8473 archivos). Por eso todo se maneja con **JTOpen
(jt400)**, la librería oficial de IBM en Java: `tools/pub400.py` para FTP y
`tools/Pub400.java` para comandos, SQL e IFS.

## 1. Preparar la biblioteca

```
CRTSRCPF FILE(SANTYVV1/QRPGLESRC) RCDLEN(112)
CRTSRCPF FILE(SANTYVV1/QCLSRC)    RCDLEN(112)
CRTSRCPF FILE(SANTYVV1/QCPYSRC)   RCDLEN(112)
CRTSRCPF FILE(SANTYVV1/QSRVSRC)   RCDLEN(112)
```

## 2. Las tablas (primero: el precompilador SQL las necesita)

```
java -cp "jt400.jar;." Pub400 sqlfile sql/01-esquema.sql
java -cp "jt400.jar;." Pub400 sqlfile sql/02-datos.sql
```

Las tablas creadas por SQL son *null-capable*, y eso obliga a `alwnull(*usrctl)` en el
programa que las lee con I/O nativo.

## 3. El miembro de copia y el binder: por SQL, no por CPYFRMSTMF

`CPYFRMSTMF` **no parte por fin de línea** en este sistema: mete todo en registros de 92
bytes y el fuente llega destrozado (66 registros para un archivo de 215 líneas). Los
miembros de copia y de binder se cargan línea por línea:

```
java -cp "jt400.jar;." Pub400 srcmember qrpglesrc/CONCPROTO.rpgle QCPYSRC CONCPROTO
java -cp "jt400.jar;." Pub400 srcmember qrpglesrc/CONCSRV.bnd     QSRVSRC CONCSRV
```

## 4. Compilar el service program — directo desde el IFS

`SRCSTMF` evita el miembro intermedio. Dos detalles del CCSID: el archivo tiene que estar
etiquetado como UTF-8 (`CHGATR ... ATR(*CCSID) VALUE(1208)`) y el compilador necesita
`CVTCCSID(37)` porque exige un EBCDIC de destino. `DFTRDBCOL` cualifica las tablas del SQL
estático, así el programa funciona sin depender de la lista de librerías.

```
CHGATR OBJ('/home/SANTYVV/CONCSRV.rpgle') ATR(*CCSID) VALUE(1208)
CRTSQLRPGI OBJ(SANTYVV1/CONCSRV) SRCSTMF('/home/SANTYVV/CONCSRV.rpgle') +
             OBJTYPE(*MODULE) COMMIT(*NONE) DBGVIEW(*LIST) +
             CVTCCSID(37) DFTRDBCOL(SANTYVV1)
CRTSRVPGM  SRVPGM(SANTYVV1/CONCSRV) MODULE(SANTYVV1/CONCSRV) +
             EXPORT(*SRCFILE) SRCFILE(SANTYVV1/QSRVSRC) SRCMBR(CONCSRV)
```

En el binder, `LVLCHECK(*NO)` **no se permite en el nivel `*CURRENT`** — solo en `*PRV`.

## 5. Los dos llamadores

```
CRTSQLRPGI OBJ(SANTYVV1/TESTV1) SRCSTMF('/home/SANTYVV/TESTV1.rpgle') OBJTYPE(*MODULE) +
             COMMIT(*NONE) CVTCCSID(37) DFTRDBCOL(SANTYVV1)
CRTPGM     PGM(SANTYVV1/TESTV1) MODULE(SANTYVV1/TESTV1) BNDSRVPGM(SANTYVV1/CONCSRV) ACTGRP(*NEW)
```

Igual para TESTV2. `ACTGRP` va en `CRTPGM`, **no** en el `ctl-opt` del módulo (RNF1324).

## 6. El envoltorio y la ejecución

Los programas que abren archivos por I/O nativo resuelven el archivo por la lista de
librerías **del trabajo**, no al compilar. Por eso se ejecuta a través de `CONCENV`, que
hace `ADDLIBLE` y después llama:

```
CRTBNDCL PGM(SANTYVV1/CONCENV) SRCSTMF('/home/SANTYVV/CONCENV.clle')
CALL     PGM(SANTYVV1/CONCENV) PARM(SANTYVV1 TESTV1)
CALL     PGM(SANTYVV1/CONCENV) PARM(SANTYVV1 TESTV2)
```

`DSPLY` **no funciona en un trabajo batch**: los programas dejan su resultado en `CONCRUN`.

## 7. Ver el resultado

```sql
SELECT VERSION, PROCESADOS, DIFERENCIAS FROM CONCRUN ORDER BY ID;

SELECT TIPO, COUNT(*) AS CANTIDAD FROM CONCILIA GROUP BY TIPO ORDER BY TIPO;

SELECT TIPO, ID_A, ID_B, DELTA_DIAS, DELTA_MONTO
  FROM CONCILIA WHERE TIPO <> 'EXACTO' ORDER BY TIPO;
```

## 8. Resultado real obtenido (27-nov-2026)

| TIPO | Esperado | Obtenido |
|---|---|---|
| EXACTO | 3 | 3 |
| TOLERANCIA | 2 | 2 |
| DIFUSA | 2 | 2 |
| SIN_PAR_A | 2 | 2 |
| SIN_PAR_B | 2 | 2 |

Y las dos versiones conviviendo: `v1` procesó 9, `v2` procesó 9 y reportó 8 diferencias,
con `TESTV1` compilado **antes** de que existiera `CONCILIAR_V2`.

## 9. Borrar todo al terminar

```
DLTPGM PGM(SANTYVV1/CONCENV)
DLTPGM PGM(SANTYVV1/TESTV1)
DLTPGM PGM(SANTYVV1/TESTV2)
DLTSRVPGM SRVPGM(SANTYVV1/CONCSRV)
DLTMOD MODULE(SANTYVV1/CONCSRV)
DLTMOD MODULE(SANTYVV1/TESTV1)
DLTMOD MODULE(SANTYVV1/TESTV2)
DLTF FILE(SANTYVV1/TARJ_A)
DLTF FILE(SANTYVV1/TARJ_B)
DLTF FILE(SANTYVV1/CONCILIA)
DLTF FILE(SANTYVV1/CONCERR)
DLTF FILE(SANTYVV1/CONCRUN)
DLTF FILE(SANTYVV1/LISTING)
```


## Integración HTTP: mandar y leer JSON desde IBM i (verificado)

```
CRTSQLRPGI OBJ(SANTYVV1/RESTSEND) SRCSTMF('/home/SANTYVV/RESTSEND.rpgle') OBJTYPE(*MODULE) +
             COMMIT(*NONE) CVTCCSID(37) DFTRDBCOL(SANTYVV1)
CRTPGM     PGM(SANTYVV1/RESTSEND) MODULE(SANTYVV1/RESTSEND) ACTGRP(*NEW)
CALL       PGM(SANTYVV1/RESTSEND)

SELECT MOVIMIENTOS, EXACTOS, DIFERENCIAS, ECO FROM RESTLOG ORDER BY ID DESC FETCH FIRST 1 ROWS ONLY;
```

Resultado: `11 · 3 · 8 · 11` — mandó 11 movimientos y la respuesta trajo 11 de vuelta. PUB400 **sí**
deja salir a internet; se comprobó con `SYSTOOLS.HTTPGETCLOB` y con `QSYS2.HTTP_POST`.

Tres trampas que costaron la sesión, en orden de aparición:

1. **`SYSTOOLS.HTTPPOSTCLOB` no sirve para JSON.** Esas funciones parsean el cuerpo como XML y con
   un JSON fallan con `SQL4302 ... "Content is not allowed in prolog"`. Para JSON va
   **`QSYS2.HTTP_POST(url, cuerpo, opciones)`**, función escalar (usar `VALUES` o `SELECT ... INTO`),
   donde las opciones son un JSON: `'{"headers":{"Content-Type":"application/json"}}'`.
2. **Host variables como argumentos no llegan.** Con `qsys2.http_post(:url, :json, :opciones)` la
   función recibe vacío y el servicio no parsea nada: no hay error, el eco vuelve nulo. Con literales
   funciona. Solución: armar el JSON **dentro** de la sentencia con `json_object(...)` y dejar como
   host variable solo el `INTO`. Así el `ECO` volvió 11.
3. **`json_value` sobre la respuesta guardada en un host variable CLOB devuelve vacío.** Hay que
   leerlo del resultado de la función, no de una copia.

Para la bitácora, el mensaje enviado se reconstruye con un `json_object` aparte (mismo texto) y se
guarda en `RESTLOG.ENVIADO`.

## Errores encontrados y su causa

| Mensaje | Causa real |
|---|---|
| RNF3551 "No se espera END-XX" | `end-ds` en línea aparte después de `likerec` |
| RNF3315 "Nombre ya definido" | `dcl-s SQLCODE`: lo define el precompilador |
| RNF7595 "DSA no incluye un subcampo" | tabla SQL null-capable → falta `alwnull(*usrctl)` |
| RNF1324 "DFTACTGRP/ACTGRP no permitidas" | son de `CRTPGM`, no del módulo |
| RNF7023 "no puede determinar cómo finalizar" | módulo sin `main()` |
| RNF7016 "longitud superior al máximo" | `DSPLY` admite 52 caracteres |
| SQL0312 "Variable SQLCODE no definible" | dentro de un subprocedimiento hay que usar el SQLCA |
| CPF5D05 "no se ha creado el programa de servicio" | `LVLCHECK` en el nivel `*CURRENT` |
| CPD0043 "LEVLPROMT no válido" | no existe en V7R5 |
| CPD0017 "comentario no terminado" | fuente CL con acentos leído sin conversión |
| CEE9901 en el CALL | `DSPLY` en trabajo batch |
