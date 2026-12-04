/* REXX - RESUMO VSAM: Relatorio Consolidado de Saude VSAM (80 cols) */
/* Uso: EXEC 'SUA.BIBLIOTECA.REXX(RESUMO)' [opcional: 'HLQ.**'|ALL] */

numeric digits 20

arg filtro
filtro = strip(filtro)

/* Se nao informar parametro ou informar ALL, varre todos os catalogos*/
if filtro = '' | filtro = 'ALL' then
   filtro = '**'

/* 1. Inicializa variaveis para o Catalog Search Interface (IGGCSI00)*/
modrsn   = copies(' ', 4)
csifiltk = left(filtro, 44)       /* '**' = Todos os catalogos/HLQs  */
csicatnm = copies(' ', 44)        /* Branco = Master + User Catalogs */
csiresnm = copies(' ', 44)        /* Resume name                     */
csidtyps = left('C', 16)          /* 'C' = Apenas VSAM Clusters      */
csicldi  = 'Y'                    /* Retorna info do cluster         */
csiresum = ' '
csis1cat = ' '
csiresrv = copies(' ', 1)
csinumen = '0000'x

csiopts  = csicldi || csiresum || csis1cat || csiresrv
csifield = csifiltk || csicatnm || csiresnm || csidtyps || ,
           csiopts || csinumen

/* Buffer de trabalho de 64KB para o CSI */
worklen  = 65536
dwork    = d2c(worklen, 4) || copies('00'x, worklen - 4)

/* Cabecalho do relatorio (78 colunas para nao quebrar tela 3270)   */
say 'FILTRO APLICADO:' filtro
say 'R' left('CLUSTER NAME', 34) ,
    'T' ,
    right('EX', 2) ,
    right('USE', 4) ,
    right('RECORDS', 8) ,
    right('FR%', 5) ,
    right('SPCI', 4) ,
    right('SCA', 3) ,
    left('ALTERED', 8)
say copies('-', 78)

/* 2. Loop de leitura do Catalogo via IGGCSI00 */
do until csiresum <> 'Y'
   address LINKPGM 'IGGCSI00 modrsn csifield dwork'
   if rc > 4 then do
      say 'Erro na chamada IGGCSI00. RC='rc 'RSN='c2x(modrsn)
      exit 8
   end

   csiresum = substr(csifield, 150, 1)
   usedlen  = c2d(substr(dwork, 9, 4))
   pos      = 15

   do while pos < usedlen
      etype = substr(dwork, pos + 1, 1)
      ename = strip(substr(dwork, pos + 2, 44))

      if etype = 'C' & ename <> '' then do
         /* Ignora arquivos internos de volume (VVDS e VTOCIX) */
         if left(ename, 10) <> 'SYS1.VVDS.' & ,
            pos('.VTOCIX.', ename) = 0 then do
            call Processa_Listcat ename
         end
      end

      if etype = '0' then pos = pos + 50
      else do
         totlen = c2d(substr(dwork, pos + 46, 2))
         pos = pos + 46 + totlen
      end
   end
end

say copies('-', 78)
say '* = REORG (SCA>0, SPCI>50, EX>15, USE>=85%)' ,
    '| T: K=KSDS E=ESDS R=RRDS L=LDS'

exit 0

/* ----------------------------------------------------------------- */
/* Rotina que executa o IDCAMS LISTCAT e faz o parse das informacoes */
/* ----------------------------------------------------------------- */
Processa_Listcat: procedure
   parse arg dsn
   numeric digits 20
   /* Verifica permissao/existencia sem disparar ICH408I no terminal */
   call msg 'OFF'
   x_dsi = listdsi("'"dsn"'")
   call msg 'ON'
   if sysreason = 9 | sysreason = 25 then return

   x = outtrap('idc.')
   address TSO "LISTCAT ENT('"dsn"') ALL"
   idc_rc = rc
   x = outtrap('OFF')

   if idc_rc <> 0 then return

   /* Inicializa variaveis da coleta */
   vsam_type  = 'E'
   extents    = 0
   hi_a_rba   = 0
   hi_u_rba   = 0
   rec_total  = 0
   rec_del    = 0
   freeci_pct = 0
   freeca_pct = 0
   splits_ci  = 0
   splits_ca  = 0
   alt_date   = 'N/A'
   cre_date   = 'N/A'
   in_data    = 0

   do i = 1 to idc.0
      linha = idc.i

      if pos('DATA -------', linha) > 0 then in_data = 1
      if pos('INDEX ------', linha) > 0 then do
         in_data   = 0
         vsam_type = 'K'          /* Se tem componente INDEX, eh KSDS */
      end

      if in_data then do
         if pos('NUMBERED', linha) > 0 then vsam_type = 'R'
         if pos('LINEAR', linha)   > 0 then vsam_type = 'L'

         /* Captura CREATION (formato AAAA.DDD) como fallback        */
         if pos('CREATION--', linha) > 0 & cre_date = 'N/A' then do
            raw_cre = Extrai_Valor(linha, 'CREATION--')
            if pos('.', raw_cre) > 0 then do
               parse var raw_cre yyyy '.' ddd
               if datatype(yyyy,'N') & datatype(ddd,'N') & ,
                  yyyy > 0 then do
                  jul = right(yyyy, 2) || right(ddd, 3, '0')
                  dt_iso = date('S', jul, 'J')
                  cre_date = substr(dt_iso,3,2)'/' || ,
                             substr(dt_iso,5,2)'/' || ,
                             substr(dt_iso,7,2)
               end
            end
         end

         if pos('EXTENTS--', linha) > 0 then
            extents = Extrai_Valor(linha, 'EXTENTS--')

         if pos('HI-A-RBA-', linha) > 0 then
            hi_a_rba = Extrai_Valor(linha, 'HI-A-RBA-')

         if pos('HI-U-RBA-', linha) > 0 then
            hi_u_rba = Extrai_Valor(linha, 'HI-U-RBA-')

         if pos('REC-TOTAL--', linha) > 0 then
            rec_total = Extrai_Valor(linha, 'REC-TOTAL--')

         if pos('REC-DELETED-', linha) > 0 then
            rec_del = Extrai_Valor(linha, 'REC-DELETED-')

         if pos('FREESPACE-%CI', linha) > 0 then
            freeci_pct = Extrai_Valor(linha, 'FREESPACE-%CI')

         if pos('FREESPACE-%CA', linha) > 0 then
            freeca_pct = Extrai_Valor(linha, 'FREESPACE-%CA')

         if pos('SPLITS-CI--', linha) > 0 then
            splits_ci = Extrai_Valor(linha, 'SPLITS-CI--')

         if pos('SPLITS-CA--', linha) > 0 then
            splits_ca = Extrai_Valor(linha, 'SPLITS-CA--')

         /* Busca SYSTEM-TIMESTAMP (valor X'...' fica na linha abaixo)*/
         if pos('SYSTEM-TIMESTAMP', linha) > 0 then do
            bloco_ts = linha
            if i < idc.0 then do
               prox = i + 1
               bloco_ts = bloco_ts idc.prox
            end
            p_x = pos("X'", bloco_ts)
            if p_x > 0 then do
               parse var bloco_ts . "X'" hex_ts "'" .
               hex_ts = strip(hex_ts)
               if length(hex_ts) >= 13 & datatype(hex_ts, 'X') & ,
                  hex_ts <> '0000000000000000' then
                  call Converte_STCK hex_ts
            end
         end
      end
   end

   /* Se nunca foi alterado apos a criacao, exibe a data de criacao */
   if alt_date = 'N/A' then alt_date = cre_date

   /* Calcula percentual de espaco utilizado (HI-U-RBA / HI-A-RBA) */
   pct_num = 0
   if datatype(hi_a_rba, 'N') & hi_a_rba > 0 then do
      pct_num  = trunc((hi_u_rba / hi_a_rba) * 100 + 0.5)
      pct_used = pct_num'%'
   end
   else
      pct_used = '0%'

   /* Avalia criterios de alerta para marcar '*' (Candidato a REORG)*/
   /* Obs: Arquivos Linear (L - DB2) alocam 100% por padrao         */
   flag_reorg = ' '
   if splits_ca > 0 | splits_ci > 50 | extents > 15 then
      flag_reorg = '*'
   else if vsam_type <> 'L' & pct_num >= 85 then
      flag_reorg = '*'
   else if rec_total > 0 & (rec_del * 100) > (rec_total * 20) then
      flag_reorg = '*'

   /* Formata Freespace compacto (ex: 15/10) */
   free_str = right(freeci_pct, 2, '0')'/'right(freeca_pct, 2, '0')

   /* Imprime linha de 78 colunas (sem quebrar tela 3270) */
   say flag_reorg left(dsn, 34) ,
       vsam_type ,
       right(extents, 2) ,
       right(pct_used, 4) ,
       right(rec_total, 8) ,
       right(free_str, 5) ,
       right(splits_ci, 4) ,
       right(splits_ca, 3) ,
       left(alt_date, 8)
return

/* ----------------------------------------------------------------- */
/* Funcao auxiliar para extrair valores apos os hifens do LISTCAT    */
/* ----------------------------------------------------------------- */
Extrai_Valor: procedure
   parse arg texto, chave
   p = pos(chave, texto)
   if p = 0 then return 0
   resto = substr(texto, p + length(chave))
   resto = strip(resto, 'L', '-')
   parse var resto valor .
   if datatype(valor, 'N') then return valor
return 0

/* ----------------------------------------------------------------- */
/* Converte o STCK (Store Clock) de 8 bytes do VSAM para AA/MM/DD    */
/* ----------------------------------------------------------------- */
Converte_STCK: procedure expose alt_date
   parse arg hex_val
   numeric digits 20
   /* Os primeiros 13 digitos hexa (52 bits) tem unidade de 1.048576s*/
   ticks = x2d(substr(hex_val, 1, 13))
   segundos_1900 = trunc(ticks * 1.048576)
   segundos_unix = segundos_1900 - 2208988800

   if segundos_unix < 0 then do
      alt_date = 'N/A'
      return
   end

   dias_totais = segundos_unix % 86400
   data_base   = 719162 + dias_totais

   /* Garante que a data esteja entre 01/01/0001 e 31/12/9999        */
   if data_base < 1 | data_base > 3652058 then do
      alt_date = 'N/A'
      return
   end

   dt_iso   = date('S', data_base, 'B')
   alt_date = substr(dt_iso,3,2)'/' || ,
              substr(dt_iso,5,2)'/' || ,
              substr(dt_iso,7,2)
return
