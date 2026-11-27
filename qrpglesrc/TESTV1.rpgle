**free
// ===========================================================================
// TESTV1 - programa compilado contra la version 1 del service program
//
// No sabe que existe CONCILIAR_V2. Deja el resultado en CONCRUN para poder
// verlo con SQL (DSPLY no funciona en un trabajo batch).
// ===========================================================================
ctl-opt option(*nodebugio);

/copy QCPYSRC,CONCPROTO

dcl-s nProcesados int(10);

nProcesados = CONCILIAR(1);

exec sql insert into CONCRUN (VERSION, PROCESADOS)
       values('v1', :nProcesados) ;

*inlr = *on;
return;
