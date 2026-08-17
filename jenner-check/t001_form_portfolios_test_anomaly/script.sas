/* Adapted from "Subroutine_ Form Portfolios and Test Anomaly (2).sas"
   (repo: mehulmehta0796/Performance-of-Strategies-on-Portfolio-Using-SAS-)

   Original author: Jesse Ellis. The subroutine is %include'd by the repo's
   main driver (SAS_Program_Final_Project.sas) after it builds a `formation`
   dataset (one row per stock per formation date, with a SORTVAR to rank on)
   and a `stock` dataset (monthly returns) from CRSP/Compustat via WRDS
   LIBNAME `my`. Both come from a WRDS remote library that only exists inside
   the author's SAS Studio course account, so this bundle supplies small
   inline mock `formation` / `stock` / `factors_monthly` datasets with the
   same columns the subroutine reads (permno, date, SORTVAR, portfolio_weight,
   ret, me, lme, mktrf, smb, hml, rf) and the same macro variables the
   original main program sets (&bins, &rankorder, &holding_period) before
   calling it. The ranking / merge / Sharpe-ratio / CAPM+FF3 regression logic
   below is otherwise untouched from the author's subroutine. */

%let bins = 5;
%let rankorder = descending;
%let holding_period = 12;

proc format;
value bin_format 1="1. High Gross Profit to Asset Total"
5="5. Low Gross Profit to Asset Total"
99="Long_Short: High_Low"
;
run;

/* mock formation: one row per stock at the July formation date, ranked by
   SORTVAR (stand-in for the author's Gross-Profit/Assets ratio) */
data formation;
  input permno date :date9. SORTVAR portfolio_weight;
  format date date9.;
  datalines;
10001 01JUL2010 0.32 500
10002 01JUL2010 0.05 800
10003 01JUL2010 0.18 300
10004 01JUL2010 0.41 650
10005 01JUL2010 0.09 420
10006 01JUL2010 0.27 900
10007 01JUL2010 0.12 250
10008 01JUL2010 0.38 700
10009 01JUL2010 0.02 150
10010 01JUL2010 0.22 550
10001 01JUL2011 0.29 520
10002 01JUL2011 0.07 810
10003 01JUL2011 0.20 310
10004 01JUL2011 0.36 640
10005 01JUL2011 0.11 430
10006 01JUL2011 0.25 880
10007 01JUL2011 0.14 260
10008 01JUL2011 0.33 710
10009 01JUL2011 0.04 160
10010 01JUL2011 0.19 560
;
run;

/* mock stock: monthly returns for the 12 months following each formation date */
data stock;
  input permno date :date9. ret me lme;
  format date date9.;
  datalines;
10001 01AUG2010 0.021 505 500
10002 01AUG2010 -0.010 792 800
10003 01AUG2010 0.005 302 300
10004 01AUG2010 0.030 670 650
10005 01AUG2010 -0.004 418 420
10006 01AUG2010 0.014 913 900
10007 01AUG2010 0.008 252 250
10008 01AUG2010 0.019 713 700
10009 01AUG2010 -0.012 148 150
10010 01AUG2010 0.006 553 550
10001 01SEP2010 0.012 511 505
10002 01SEP2010 0.004 795 792
10003 01SEP2010 -0.006 300 302
10004 01SEP2010 0.021 684 670
10005 01SEP2010 0.009 422 418
10006 01SEP2010 -0.002 911 913
10007 01SEP2010 0.011 255 252
10008 01SEP2010 0.006 717 713
10009 01SEP2010 0.003 148 148
10010 01SEP2010 0.015 561 553
10001 01AUG2011 0.017 528 520
10002 01AUG2011 -0.008 803 810
10003 01AUG2011 0.006 312 310
10004 01AUG2011 0.026 657 640
10005 01AUG2011 -0.003 428 430
10006 01AUG2011 0.011 890 880
10007 01AUG2011 0.007 262 260
10008 01AUG2011 0.016 721 710
10009 01AUG2011 -0.009 159 160
10010 01AUG2011 0.005 563 560
10001 01SEP2011 0.010 533 528
10002 01SEP2011 0.003 806 803
10003 01SEP2011 -0.004 311 312
10004 01SEP2011 0.018 669 657
10005 01SEP2011 0.007 431 428
10006 01SEP2011 -0.001 889 890
10007 01SEP2011 0.009 264 262
10008 01SEP2011 0.005 725 721
10009 01SEP2011 0.002 159 159
10010 01SEP2011 0.013 571 563
;
run;

/* mock factors_monthly: stand-in for WRDS my.factors_monthly (Fama-French) */
data factors_monthly;
  input dateff :date9. mktrf smb hml rf;
  format dateff date9.;
  datalines;
01AUG2010 0.015 0.004 -0.002 0.0002
01SEP2010 0.009 -0.001 0.003 0.0002
01AUG2011 0.011 0.002 0.001 0.0001
01SEP2011 0.007 0.000 0.002 0.0001
;
run;

/*******************************************************
Rank Stocks and Build Portfolios
*******************************************************/

proc sort data=formation;
by date;
run;

proc rank data=formation out=formation  &rankorder ties=low groups=&bins;
 var SORTVAR;
 ranks bin ;
 by date;
run;

data formation (keep=permno portdate bin portfolio_weight SORTVAR);
set formation ;

bin=bin+1;

label
date="Portfolio Formation date"
bin="Portfolio bin at Formation Date"
;

rename
date=portdate
;
format bin bin_format.;
run;

proc sql;
create table holding as
select a.*, b.date, b.ret, b.me, b.lme
from formation as a, stock as b
where a.permno=b.permno and 0 <= intck('month',a.portdate,b.date) <= %eval(&holding_period - 1);
quit;

proc sort data=holding;
by bin date;
run;

proc means data=holding noprint;
by bin date;
var ret SORTVAR;

weight portfolio_weight;

output out=portfolio mean=;
run;

proc sql;
create table longshort as
select long.date, long.ret - short.ret as ret, 99 as bin
from portfolio(where=(bin=1)) as long, portfolio(where=(bin=&bins)) as short
where long.date=short.date;
quit;

data portfolio;
set portfolio longshort;

month=month(date);
year=year(date);

run;

/*******************************************************
Analyze Performance
*******************************************************/

proc sql;
create table portfolio as
select a.*, b.*
from portfolio as a, factors_monthly as b
where a.date=b.dateff
order by bin,a.date;
quit;

data portfolio;
set portfolio;

if bin ne 99 then exret=ret-rf;
else exret=ret;

run;

data portfolio_graph;
set portfolio;
by bin;
if bin=99 then ret=ret+rf;
if first.bin then cumret1=1;
if ret ne . then cumret1=cumret1*(1+ret);
else cumret1=cumret1;
cumret=cumret1-1;
retain cumret1;

format cumret1 dollar15.2 bin bin_format.;
label cumret1="Value of Dollar Invested In Portfolio";

run;

proc print data=portfolio_graph noobs label;
title "Cumulative Portfolio Performance by Bin";
var bin date cumret1;
run;

/*******************************************************
What about risk? Sharpe Ratio
*******************************************************/

proc means data=portfolio noprint;
by bin;
var exret ;
output out=mean_std mean= std= /autoname autolabel;
run;

data sharpe;
set mean_std;

sharpe_ratio=exret_mean/exret_StdDev;
label
exret_mean="Mean Excess Return"
exret_StdDev="Standard Deviation of Excess Returns"
sharpe_ratio="Sharpe Ratio"
;

format exret_mean exret_StdDev percentn10.2 sharpe_ratio 10.2;
drop _type_ _freq_;

run;

proc print data=sharpe noobs label;
title2 "Sharpe Ratio by bin";
run;
