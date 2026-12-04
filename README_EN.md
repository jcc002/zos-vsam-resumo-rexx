# RESUMO VSAM — Consolidated VSAM Health Report (z/OS REXX)

A z/OS REXX utility that scans all installation VSAM catalogs via the **Catalog Search Interface (`IGGCSI00`)**, executes `IDCAMS LISTCAT ALL` for each cluster, and outputs a consolidated **80-column** tabular report (3270 terminal friendly) to support **REORG** decisions and Capacity Planning.

## Historical Context
This project is a modern **REXX** rewrite of an operational tool originally written in **EXEC2** (`RESUMO`).

In classic Mainframe environments—long before PDFs and modern web dashboards—a full `IDCAMS LISTCAT ALL` produced roughly **5 pages of continuous fanfold paper** per VSAM dataset. The original EXEC2 script condensed stacks of printed reports into a concise summary table for the Operations team, flagging REORG candidates with an asterisk (`*`) on the left margin.

## Collected Metrics
For each VSAM Cluster (`DATA` component), the script extracts and computes:

* **`R` (Alert Flag)**: Flags REORG candidates with `*`.
* **`CLUSTER NAME`**: VSAM dataset name (formatted to 34 chars to fit standard 80-col 3270 screens).
* **`T` (Type)**: VSAM organization (`K` = KSDS, `E` = ESDS, `R` = RRDS, `L` = LDS).
* **`EX`**: Allocated extents on the DATA component.
* **`USE`**: Space utilization percentage calculated via `(HI-U-RBA / HI-A-RBA) * 100`.
* **`RECORDS`**: Total active records (`REC-TOTAL`).
* **`FR%`**: Configured Freespace percentage (`%CI/%CA`).
* **`SPCI` / `SCA`**: Cumulative Control Interval and Control Area splits.
* **`ALTERED`**: Last altered date (`YY/MM/DD`, converted from hexadecimal STCK `SYSTEM-TIMESTAMP`) or `CREATION` date fallback.

## Usage

### TSO / ISPF
```text
TSO %RESUMO            (scans all connected catalogs - default ALL)
TSO %RESUMO PROD.**    (filters by a specific HLQ or mask)
```

### Batch JCL (`IKJEFT01`)
```jcl
//VSAMRES  JOB (ACCT),'RESUMO VSAM',CLASS=A,MSGCLASS=X
//STEP1    EXEC PGM=IKJEFT01,REGION=0M
//SYSEXEC  DD DSN=YOUR.REXX.LIBRARY,DISP=SHR
//SYSTSPRT DD SYSOUT=*
//SYSTSIN  DD *
  %RESUMO
/*
```

## Sample Output (80-Column 3270 Screen)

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
