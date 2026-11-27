**free
// ===========================================================================
// RESTSEND - manda el resumen de la conciliacion a una API y lee la respuesta
//
// El puente que en una entidad falta siempre: el nucleo IBM i empujando datos
// a un servicio moderno, sin archivos intermedios y sin Java.
//
//   JSON para armar   -> JSON_OBJECT (lo trae el motor)
//   HTTP para enviar  -> QSYS2.HTTP_POST  (SYSTOOLS.HTTPPOSTCLOB parsea el
//                        cuerpo como XML: con JSON falla "Content is not
//                        allowed in prolog")
//   JSON para leer    -> JSON_VALUE, leyendo DIRECTO del resultado de la
//                        funcion. Pasar la respuesta a un host variable CLOB
//                        y leer de ahi devuelve NULL (ver COMANDOS.md).
// ===========================================================================
ctl-opt option(*nodebugio) alwnull(*usrctl);

dcl-s gUrl    varchar(200) inz('https://httpbin.org/post');
dcl-s gJson   varchar(8000);
dcl-s gOpc    varchar(200) inz('{"headers":{"Content-Type":"application/json"}}');
dcl-s gEco    varchar(50);
dcl-s gMov    int(10);
dcl-s gExac   int(10);
dcl-s gDif    int(10);

// 1. armar el mensaje con las funciones JSON del motor
exec sql
  select cast(json_object(
           'proceso'      value 'conciliacion',
           'movimientos'  value (select count(*) from CONCILIA),
           'exactos'      value (select count(*) from CONCILIA where TIPO = 'EXACTO'),
           'diferencias'  value (select count(*) from CONCILIA where TIPO <> 'EXACTO'),
           'tarjetas'     value (select count(distinct TARJETA) from TARJ_A)
         ) as varchar(8000))
    into :gJson
    from sysibm.sysdummy1 ;

exec sql select count(*) into :gMov  from CONCILIA ;
exec sql select count(*) into :gExac from CONCILIA where TIPO = 'EXACTO' ;
exec sql select count(*) into :gDif  from CONCILIA where TIPO <> 'EXACTO' ;

// 2 y 3. armar, enviar y leer en UNA sentencia.
// Los argumentos tienen que ser expresiones SQL, no host variables: con un
// host variable como cuerpo, la funcion recibe vacio y el servicio no parsea
// nada (ver COMANDOS.md).
monitor;
  exec sql
    select json_value(
             qsys2.http_post(
               'https://httpbin.org/post',
               json_object(
                 'proceso'     value 'conciliacion',
                 'movimientos' value (select count(*) from CONCILIA),
                 'exactos'     value (select count(*) from CONCILIA where TIPO = 'EXACTO'),
                 'diferencias' value (select count(*) from CONCILIA where TIPO <> 'EXACTO'),
                 'tarjetas'    value (select count(distinct TARJETA) from TARJ_A)
               ),
               '{"headers":{"Content-Type":"application/json"}}'),
             '$.json.movimientos')
      into :gEco
      from sysibm.sysdummy1 ;
on-error;
  exec sql insert into CONCERR (STATUS_RPG, SQLCODE_V, DETALLE)
         values('rest', SQLCODE, 'fallo el POST') ;
endmon;

// el mensaje que se envio, para la bitacora
exec sql
  select cast(json_object(
           'proceso'     value 'conciliacion',
           'movimientos' value (select count(*) from CONCILIA),
           'exactos'     value (select count(*) from CONCILIA where TIPO = 'EXACTO'),
           'diferencias' value (select count(*) from CONCILIA where TIPO <> 'EXACTO'),
           'tarjetas'    value (select count(distinct TARJETA) from TARJ_A)
         ) as varchar(8000))
    into :gJson
    from sysibm.sysdummy1 ;

// 4. dejar constancia de lo enviado y de lo que volvio
exec sql
  insert into RESTLOG (URL, MOVIMIENTOS, EXACTOS, DIFERENCIAS, ECO, ENVIADO)
  values(:gUrl, :gMov, :gExac, :gDif, :gEco,
         substr(:gJson, 1, 300)) ;

*inlr = *on;
return;
