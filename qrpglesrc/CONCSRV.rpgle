**free
// ===========================================================================
// CONCSRV — motor de conciliación (service program)
//
// No incluye los prototipos de sí mismo: acá se DEFINEN las dos versiones.
// Los llamadores usan /copy QCPYSRC,CONCPROTO
//
//   CONCILIAR      (v1) tolerancia fija del 5 % en el monto
//   CONCILIAR_V2   (v2) el porcentaje entra por parámetro
//
// Agregar CONCILIAR_V2 no cambió la firma del service program (CONC0001):
// los programas compilados contra la v1 siguen corriendo sin recompilarse.
// ===========================================================================
ctl-opt main(principal) option(*nodebugio) alwnull(*usrctl);


// --- variables globales del módulo (para el SQL embebido) -------------------
dcl-s gIdA       int(10);
dcl-s gIdB       int(10);
dcl-s gTarjeta   char(16);
dcl-s gFecha     date;
dcl-s gMonto     packed(11:2);
dcl-s gRef       char(12);
dcl-s gFechaB    date;
dcl-s gMontoB    packed(11:2);
dcl-s gDeltaDias int(10);
dcl-s gDeltaMon  packed(11:2);
dcl-s gTipo      char(12);
dcl-s gProc      int(10);
dcl-s gError     char(60);

// --- archivo de entrada, acceso nativo por clave ----------------------------
dcl-f TARJ_A usage(*input) keyed usropn;

dcl-ds dsA likerec(TARJA : *input);

// ===========================================================================
// CONCILIAR — versión 1: 5 % fijo, devuelve cuántos movimientos procesó
// ===========================================================================
dcl-proc CONCILIAR export;
  dcl-pi *n int(10);
    pDias int(10) const;
  end-pi;

  dcl-s lDif int(10);

  return ejecutar(pDias : 5.00 : lDif);
end-proc;

// ===========================================================================
// CONCILIAR_V2 — agrega el porcentaje y devuelve las diferencias
// ===========================================================================
dcl-proc CONCILIAR_V2 export;
  dcl-pi *n int(10);
    pDias   int(10)     const;
    pTolPct packed(5:2) const;
    pDif    int(10);
  end-pi;

  return ejecutar(pDias : pTolPct : pDif);
end-proc;

// ===========================================================================
// ejecutar — el trabajo real (compartido por las dos versiones)
//   pDias    tolerancia en días para el match por fecha
//   pTolPct  diferencia porcentual aceptada en el monto
//   pDif     salida: cuántas filas quedaron en CONCILIA como diferencia
// ===========================================================================
dcl-proc ejecutar;

  dcl-pi *n int(10);
    pDias   int(10)     const;
    pTolPct packed(5:2) const;
    pDif    int(10);
  end-pi;

  gProc = 0;
  pDif  = -1;
  gError = '';

  monitor;
  open TARJ_A;

  // 1. punto de partida limpio
  exec sql delete from CONCILIA ;
  exec sql update TARJ_A set ESTADO = 'P' ;
  exec sql update TARJ_B set ESTADO = 'P' ;

  // 2. recorrido del lado A con I/O nativo (por hora no hace falta cursor)
  read TARJ_A dsA;
  dow not %eof(TARJ_A);

    gIdA     = dsA.ID;
    gTarjeta = dsA.TARJETA;
    gFecha   = dsA.FECHA;
    gMonto   = dsA.MONTO;
    gRef     = dsA.REFERENCIA;

    gIdB      = 0;
    gTipo     = '';
    gDeltaDias = 0;
    gDeltaMon  = 0;

    // 3. match exacto
    exec sql select ID into :gIdB
               from TARJ_B
              where TARJETA = :gTarjeta
                and FECHA   = :gFecha
                and MONTO   = :gMonto
                and ESTADO  = 'P'
              fetch first row only ;
    if gIdB > 0;
      gTipo = 'EXACTO';
    else;
      // 4. match por tolerancia de días (mismo monto)
      gIdB = 0;
      exec sql select ID, FECHA, MONTO into :gIdB, :gFechaB, :gMontoB
                 from TARJ_B
                where TARJETA = :gTarjeta
                  and MONTO   = :gMonto
                  and ESTADO  = 'P'
                  and abs(DAYS(FECHA) - DAYS(:gFecha)) <= :pDias
                fetch first row only ;
      if gIdB > 0;
        gTipo      = 'TOLERANCIA';
        gDeltaDias = %diff(gFechaB : gFecha : *days);
      else;
        // 5. match difuso por porcentaje (comisión, redondeo)
        gIdB = 0;
        exec sql select ID, FECHA, MONTO into :gIdB, :gFechaB, :gMontoB
                   from TARJ_B
                  where TARJETA = :gTarjeta
                    and ESTADO  = 'P'
                    and abs(MONTO - :gMonto) <= (abs(:gMonto) * :pTolPct / 100)
                  fetch first row only ;
        if gIdB > 0;
          gTipo      = 'DIFUSA';
          gDeltaDias = %diff(gFechaB : gFecha : *days);
          gDeltaMon  = gMontoB - gMonto;
        endif;
      endif;
    endif;

    // 6. si hubo pareja, se marca de los dos lados y se registra el match
    if gIdB > 0;
      exec sql update TARJ_A set ESTADO = 'C' where ID = :gIdA ;
      exec sql update TARJ_B set ESTADO = 'C' where ID = :gIdB ;
      exec sql insert into CONCILIA (ID_A, ID_B, TIPO, DELTA_DIAS, DELTA_MONTO)
             values(:gIdA, :gIdB, :gTipo, :gDeltaDias, :gDeltaMon) ;
    endif;

    gProc += 1;
    read TARJ_A dsA;
  enddo;

  // 7. lo que quedó pendiente de cada lado es diferencia
  exec sql update TARJ_A set ESTADO = 'S' where ESTADO = 'P' ;
  exec sql update TARJ_B set ESTADO = 'S' where ESTADO = 'P' ;

  exec sql insert into CONCILIA (ID_A, ID_B, TIPO, DELTA_DIAS, DELTA_MONTO)
         select ID, 0, 'SIN_PAR_A', 0, 0 from TARJ_A where ESTADO = 'S' ;
  exec sql insert into CONCILIA (ID_A, ID_B, TIPO, DELTA_DIAS, DELTA_MONTO)
         select 0, ID, 'SIN_PAR_B', 0, 0 from TARJ_B where ESTADO = 'S' ;

  // 8. cuántas filas no fueron match exacto
  exec sql select count(*) into :pDif
             from CONCILIA
            where TIPO in ('TOLERANCIA', 'DIFUSA', 'SIN_PAR_A', 'SIN_PAR_B') ;

  close TARJ_A;

  on-error;
    gError = 'status ' + %char(%status);
    regitrarError();

  endmon;

  return gProc;
end-proc;

// ===========================================================================
// regitrarError - deja el motivo en CONCERR para poder diagnosticar
// ===========================================================================
dcl-proc regitrarError;
  exec sql insert into CONCERR (STATUS_RPG, SQLCODE_V, DETALLE)
         values(:gError, 0, 'error en ejecutar') ;
end-proc;

// ===========================================================================
// principal — el modulo se enlaza en un service program y esto nunca corre,
// pero el compilador exige un punto de entrada que sepa terminar.
// ===========================================================================
dcl-proc principal;
  *inlr = *on;
  return;
end-proc;
