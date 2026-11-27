# Hoja de comandos — de cero a verlo correr en PUB400

Todo se corre desde una sesión 5250 en el servidor público. `MILLIB` es tu biblioteca
personal (la que crea PUB400 con tu perfil); abajo se usa `SANTYVV1` como ejemplo.

> **Nada de esto está compilado todavía.** La primera pasada va a dar errores y se corrigen
> acá mismo: cada uno que aparezca se anota al final del archivo para que el repo quede
> reproducible.

---

## 1. Preparar la biblioteca y los source files

```
CHGCURLIB   SANTYVV1
CRTSRCPF    FILE(QRPGLESRC) RCDLEN(112) TEXT('Fuentes RPGLE')
CRTSRCPF    FILE(QCLSRC)    RCDLEN(112) TEXT('Fuentes CL')
CRTSRCPF    FILE(QCPYSRC)   RCDLEN(112) TEXT('Copias y prototipos')
CRTSRCPF    FILE(QSQLSRC)   RCDLEN(112) TEXT('Scripts SQL')
CRTSRCPF    FILE(QSRVSRC)   RCDLEN(112) TEXT('Binder language')
```

## 2. Subir los fuentes

**Camino corto (ACS):** en *Integrated File System* arrastrás los archivos del repo a
`/home/SANTYVV1/`, y después un `CPYFRMSTMF` por miembro:

```
CPYFRMSTMF  FROMSTMF('/home/SANTYVV1/CONCSRV.rpgle') +
              TOMBR('/QSYS.LIB/SANTYVV1.LIB/QRPGLESRC.FILE/CONCSRV.MBR') +
              MBROPT(*REPLACE) CVTDTA(*AUTO)
```

Igual para `CONCPROTO.rpgle`, `TESTV1.rpgle`, `TESTV2.rpgle` → `QRPGLESRC`;
`CONCSRV.bnd` → `QSRVSRC`; `CONCBATCH.clle` → `QCLSRC`;
`01-esquema.sql` → `QSQLSRC/ESQUEMA`; `02-datos.sql` → `QSQLSRC/DATOS`.

**Alternativa sin ACS:** con un emulador que soporte FTP, subir a `/home/SANTYVV1/` y usar
el mismo `CPYFRMSTMF`. O crear el miembro con `ADDPFM` y pegarlo dentro con SEU.

## 3. Crear las tablas (antes de compilar: el precompilador SQL las necesita)

```
RUNSQLSTM   SRCFILE(QSQLSRC) SRCMBR(ESQUEMA) COMMIT(*NONE)
RUNSQLSTM   SRCFILE(QSQLSRC) SRCMBR(DATOS)   COMMIT(*NONE)
```

## 4. Compilar el service program

```
CRTSQLRPGI  OBJ(SANTYVV1/CONCSRV) SRCFILE(SANTYVV1/QRPGLESRC) +
              SRCMBR(CONCSRV) OBJTYPE(*MODULE) COMMIT(*NONE) DBGVIEW(*LIST)
CRTSRVPGM   SRVPGM(SANTYVV1/CONCSRV) MODULE(SANTYVV1/CONCSRV) +
              EXPORT(*SRCFILE) SRCFILE(SANTYVV1/QSRVSRC) SRCMBR(CONCSRV) +
              TEXT('Motor de conciliacion')
```

Si el compilador no encuentra `QCPYSRC`, revisar la librería: `/copy QCPYSRC,CONCPROTO`
se resuelve por lista de librerías, así que `CHGCURLIB SANTYVV1` (o `ADDLIBLE SANTYVV1`)
tiene que estar hecho.

## 5. Compilar los dos llamadores

```
CRTSQLRPGI  OBJ(SANTYVV1/TESTV1) SRCFILE(SANTYVV1/QRPGLESRC) SRCMBR(TESTV1) +
              OBJTYPE(*MODULE) COMMIT(*NONE) DBGVIEW(*LIST)
CRTPGM      PGM(SANTYVV1/TESTV1) MODULE(SANTYVV1/TESTV1) +
              BNDSRVPGM(SANTYVV1/CONCSRV)

CRTSQLRPGI  OBJ(SANTYVV1/TESTV2) SRCFILE(SANTYVV1/QRPGLESRC) SRCMBR(TESTV2) +
              OBJTYPE(*MODULE) COMMIT(*NONE) DBGVIEW(*LIST)
CRTPGM      PGM(SANTYVV1/TESTV2) MODULE(SANTYVV1/TESTV2) +
              BNDSRVPGM(SANTYVV1/CONCSRV)
```

## 6. Compilar y correr el batch

```
CRTCLMOD    MODULE(SANTYVV1/CONCBATCH) SRCFILE(SANTYVV1/QCLSRC) +
              SRCMBR(CONCBATCH)
CRTPGM      PGM(SANTYVV1/CONCBATCH) MODULE(SANTYVV1/CONCBATCH) +
              BNDSRVPGM(SANTYVV1/CONCSRV)

CALL        PGM(SANTYVV1/TESTV1)
CALL        PGM(SANTYVV1/TESTV2)
CALL        PGM(SANTYVV1/CONCBATCH)
DSPJOBLOG
```

## 7. Ver el resultado

Con `STRSQL` (o *Run SQL Scripts* de ACS):

```sql
SELECT TIPO, COUNT(*) AS CANTIDAD
  FROM CONCILIA
 GROUP BY TIPO
 ORDER BY TIPO;

-- el detalle de lo que no fue exacto, con el motivo
SELECT c.TIPO, c.ID_A, c.ID_B, c.DELTA_DIAS, c.DELTA_MONTO
  FROM CONCILIA c
 WHERE c.TIPO <> 'EXACTO';
```

**Lo que se espera con los datos de prueba** (9 movimientos por lado):

| TIPO | Cantidad |
|---|---|
| EXACTO | 3 |
| TOLERANCIA | 2 |
| DIFUSA | 2 |
| SIN_PAR_A | 2 |
| SIN_PAR_B | 2 |

## 8. La prueba que importa (no recompilar TESTV1)

```
CALL PGM(SANTYVV1/TESTV1)
```

Sigue funcionando **después** de que CONCSRV ganó `CONCILIAR_V2`, porque la firma
`CONC0001` no cambió y `TESTV1` se compiló antes. Eso es lo que se muestra en el video:
el programa viejo corriendo al lado de la función nueva.

Para ver el contraste, en `CONCSRV.bnd` se cambia `SIGNATURE('CONC0001')` por
`SIGNATURE('CONC0002')` y se recrea el service program: ahí `TESTV1` deja de funcionar
(`CPF3CF2` — error de firma). Es el recordatorio de qué es lo que rompe: **cambiar los
parámetros de algo que ya se exportó**, no agregar cosas nuevas.

## 9. Borrar todo al terminar (el servidor es de otro)

```
DLTPGM      PGM(SANTYVV1/CONCBATCH)
DLTPGM      PGM(SANTYVV1/TESTV1)
DLTPGM      PGM(SANTYVV1/TESTV2)
DLTSRVPGM   SRVPGM(SANTYVV1/CONCSRV)
DLTMOD      MODULE(SANTYVV1/CONCSRV)
DLTMOD      MODULE(SANTYVV1/CONCBATCH)
DLTF        FILE(SANTYVV1/TARJ_A)
DLTF        FILE(SANTYVV1/TARJ_B)
DLTF        FILE(SANTYVV1/CONCILIA)
DSPLIB      LIB(SANTYVV1)
```

Los source files con los fuentes pueden quedarse o borrarse: los fuentes viven en GitHub.
La regla del servidor es dejarlo como estaba; el video y el repo son la evidencia, no la
máquina.

---

## Errores encontrados al compilar

_(se anota acá cada uno; todavía vacío)_
