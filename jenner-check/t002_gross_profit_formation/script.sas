/* Adapted from "SAS_Program_Final_Project (1).sas"
   (repo: mehulmehta0796/Performance-of-Strategies-on-Portfolio-Using-SAS-)

   The original reads CRSP monthly stock returns (my.crspm_small), Compustat
   accounting data (my.comp_big) and CRSP header/name data (my.msenames) off
   a WRDS remote LIBNAME that only exists inside the author's SAS Studio
   course account (&data_path=/courses/.../Anomalies). This bundle keeps the
   author's data-prep pipeline byte-for-byte -- fixing the negative-price
   convention, lagging price, computing Gross Profit (revt - cogs) and the
   Gross-Profit-to-Assets sort variable (GPR = GP/at), merging accounting
   data onto returns 6-18 months later the way WRDS papers require, and
   dropping financial-sector stocks (SIC 6000-6999) -- but swaps in a small
   inline mock of crspm_small / comp_big / msenames with the same columns
   the script reads (permno, date, prc, primary_security, LME, ME, ret;
   gvkey, datadate, revt, cogs, at; NAMEDT, NAMEENDT, siccd). */

/* mock crspm_small: monthly CRSP returns */
data stock;
  input permno date :date9. prc primary_security LME ME ret;
  format date date9.;
  datalines;
10001 01JAN2010 -22.50 1 480 490 0.021
10001 01JUL2010 -24.10 1 500 505 0.015
10002 01JAN2010 -15.75 1 780 790 -0.008
10002 01JUL2010 -16.20 1 800 792 -0.010
10003 01JAN2010 -9.40  1 290 295 0.004
10003 01JUL2010 -9.80  1 300 302 0.005
10004 01JAN2010 -31.20 1 620 630 0.017
10004 01JUL2010 -33.00 1 650 670 0.030
10005 01JAN2010 -12.10 1 410 415 -0.002
10005 01JUL2010 -12.60 1 420 418 -0.004
;
run;

/* mock comp_big: Compustat annual accounting data (fiscal year end datadate) */
data account;
  input gvkey datadate :date9. revt cogs at;
  format datadate date9.;
  datalines;
100001 31DEC2009 5000 3200 8000
100002 31DEC2009 1200 900  2500
100003 31DEC2009 800  650  1400
100004 31DEC2009 7200 4100 9800
100005 31DEC2009 1500 1100 3200
;
run;

/* link gvkey -> permno the way WRDS's linktable would (kept out of the
   accounting merge below to stay close to the author's original two-step
   "account has gvkey, stock has permno, formation SQL join is on permno" --
   so this bundle folds the linking straight into account for compactness) */
data account;
  set account;
  length permno 8;
  if gvkey=100001 then permno=10001;
  if gvkey=100002 then permno=10002;
  if gvkey=100003 then permno=10003;
  if gvkey=100004 then permno=10004;
  if gvkey=100005 then permno=10005;
run;

/* mock msenames: CRSP header file (name/SIC validity windows) */
data names;
  input permno NAMEDT :date9. NAMEENDT :date9. siccd;
  format NAMEDT NAMEENDT date9.;
  datalines;
10001 01JAN2000 31DEC2020 3674
10002 01JAN2000 31DEC2020 2836
10003 01JAN2000 31DEC2020 7372
10004 01JAN2000 31DEC2020 6022
10005 01JAN2000 31DEC2020 5812
;
run;

/*******************************************************;
Get Stock Data Ready
*******************************************************;*/

data stock;
set stock;
by permno;

price=abs(prc);
lag_price=lag(price);
if first.permno then lag_price=.;

if LME=. then delete;

if primary_security=1;

keep date permno ME ret LME lag_price;

label ret=' ';

run;

/*******************************************************;
Compustat Book equity Fama French Style;
*******************************************************;*/

data account;
set account;

by gvkey datadate;

if revt=. then delete;
if at=0 then delete;

if cogs<0 then cogs=. ;

GP = revt - cogs;

label
GP="Gross Profit"
;

if permno=. then delete;
keep datadate permno cogs at GP ;

run;

proc sql;
create table formation as
select a.*, b.*, intck('month',b.datadate,a.date) as datadate_dist "Months from last datadate"
from stock a, account b
where a.permno=b.permno and 6 <= intck('month',b.datadate,a.date) <=18
order by a.permno,date,datadate_dist;
quit;

data formation;
set formation;
by permno date;
if first.date;

GPR = GP/at;

run;

/* exclude financial-sector stocks (SIC 6000-6999), matching the industry
   header file join in the original */
proc sql;
create table formation as
select a.*, b.siccd
from formation a ,names b
where a.permno=b.permno and (b.NAMEDT <= a.date <=b.NAMEENDT)
and not (6000<= b.siccd <=6999);
quit;

proc sort data=formation;
by permno date;
run;

proc print data=formation label noobs;
title "Gross-Profit-to-Assets formation dataset";
var permno date GP at GPR siccd;
run;

proc means data=formation n mean median std min max;
var GPR;
title "Summary statistics: Gross Profit to Total Asset Ratio";
run;
