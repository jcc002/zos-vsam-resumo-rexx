# RESUMO VSAM — Relatório Consolidado de Saúde VSAM (z/OS REXX)

Script REXX para z/OS que consulta todos os catálogos VSAM da instalação via **Catalog Search Interface (`IGGCSI00`)**, executa o `IDCAMS LISTCAT ALL` para cada cluster encontrado e gera um relatório tabular consolidado de **80 colunas** (compatível com terminais 3270 padrão) para apoiar decisões de **REORG** e *Capacity Planning*.

## Contexto Histórico
Este projeto é uma reescrita moderna em **REXX** de uma ferramenta originalmente desenvolvida em **EXEC2** (`RESUMO`).

Em ambientes Mainframe clássicos, antes da popularização dos relatórios digitais, a saída completa de um `LISTCAT ALL` gerava cerca de **5 páginas de formulário contínuo** por arquivo VSAM. O objetivo original era condensar pilhas de relatórios impressos em uma visão executiva objetiva para a equipe de Operação identificar rapidamente — através de um marcador `*` na margem esquerda — quais arquivos precisavam passar por janela de **REORG**.

## Informações Coletadas
Para cada Cluster VSAM (`DATA` component), o script extrai e calcula:

* **`R` (Flag de Alerta)**: Marca com `*` os arquivos candidatos a REORG.
* **`CLUSTER NAME`**: Nome do dataset VSAM (truncado em 34 caracteres para exibição em tela 3270).
* **`T` (Tipo)**: Organização do arquivo (`K` = KSDS, `E` = ESDS, `R` = RRDS, `L` = LDS).
* **`EX`**: Quantidade de *extents* alocados no componente de dados.
* **`USE`**: Percentual de espaço utilizado, calculado a partir de `(HI-U-RBA / HI-A-RBA) * 100`.
* **`RECORDS`**: Quantidade total de registros ativos (`REC-TOTAL`).
* **`FR%`**: Percentual de *Freespace* configurado (`%CI/%CA`).
* **`SPCI` / `SCA`**: Quantidade acumulada de *splits* de Control Interval e Control Area.
* **`ALTERED`**: Data da última alteração (`AA/MM/DD`, convertida do `SYSTEM-TIMESTAMP` em formato hexadecimal STCK) ou data de criação (`CREATION`) caso nunca tenha sido alterado.

### Critérios Padrão para Alerta de REORG (`*`)
* `SCA > 0` (ocorrência de split de Control Area)
* `SPCI > 50` (alto índice de split de Control Interval)
* `EX > 15` (fragmentação excessiva de extents)
* `USE >= 85%` (proximidade do limite de espaço alocado — ignora arquivos `LDS` do DB2 que alocam 100% por padrão)
* `REC-DELETED > 20%` do total de registros (alto desperdício de espaço por exclusões)

## Como Executar

### 1. Via TSO / ISPF
Salve o código do membro `RESUMO` em uma biblioteca PDS (`RECFM=FB, LRECL=80`) alocada em `SYSEXEC` ou `SYSPROC`:
```text
TSO %RESUMO            (varre todos os catálogos - padrão ALL)
TSO %RESUMO PROD.**    (filtra por HLQ ou máscara específica)
```

### 2. Via Batch (JCL)
Para catálogos extensos (e para separar mensagens de segurança RACF `ICH408I` do relatório final), execute via `IKJEFT01`:

```jcl
//VSAMRES  JOB (ACCT),'RESUMO VSAM',CLASS=A,MSGCLASS=X
//STEP1    EXEC PGM=IKJEFT01,REGION=0M
//SYSEXEC  DD DSN=SUA.BIBLIOTECA.REXX,DISP=SHR
//SYSTSPRT DD SYSOUT=*
//SYSTSIN  DD *
  %RESUMO
/*
```

## Exemplo de Saída Real (Terminal 3270 — 80 Colunas)

```text
FILTRO APLICADO: **
R CLUSTER NAME                       T EX  USE  RECORDS   FR% SPCI SCA ALTERED
------------------------------------------------------------------------------
  DB2N.BSDS01                        K  1  83%       98 00/20    0   0 24/12/06
  OMVS.CICS1.WRK.CICSWEB.RESOURCE    K  1   0%        0 05/05    0   0 02/07/10
* OMVS.CICS1.WRK.DFHGCD              K  1 100% 94959197 10/10 8529   0 02/07/10
* OMVS.CICS1.WRK.DFHLCD              K  1  25%       50 10/10    0   0 02/07/10
  OMVS.CICS1.WRK.DFHTEMP             E  1   0%        0 00/00    0   0 02/07/10
------------------------------------------------------------------------------
* = REORG (SCA>0, SPCI>50, EX>15, USE>=85%) | T: K=KSDS E=ESDS R=RRDS L=LDS
```

## Licença
Distribuído sob a licença MIT.
